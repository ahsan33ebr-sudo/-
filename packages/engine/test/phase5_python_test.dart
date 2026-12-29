import 'dart:convert';
import 'dart:io';

import 'package:microblock_engine/microblock_engine.dart';
import 'package:test/test.dart';

// Python (Raspberry Pi) target. Static checks only: py_compile, plus a dry run
// against a fake RPi.GPIO module. No hardware is involved.

Map<String, dynamic> nodeJ(String id, String block, [Map<String, dynamic>? params]) =>
    {'id': id, 'block': block, if (params != null) 'params': params};

Map<String, dynamic> wireJ(String fn, String fp, String tn, String tp) =>
    {'from': [fn, fp], 'to': [tn, tp]};

BoardDef loadRpi4() => BoardDef.fromJson(decodeObject(File('sbc_staging/rpi4.json').readAsStringSync()));

Project sampleProject() => Project.fromJson({
      'board': 'rpi4',
      'lang': 'python',
      'nodes': [
        nodeJ('din1', 'digital_in', {'pin': 4, 'pull': 'up'}),
        nodeJ('dout1', 'digital_out', {'pin': 27}),
        nodeJ('blink1', 'blink', {'pin': 17, 'frequency': 2, 'duty': 50}),
        nodeJ('c1', 'constant', {'value': 5}),
        nodeJ('m1', 'math', {'op': 'add'}),
      ],
      'wires': [
        wireJ('din1', 'value', 'dout1', 'value'),
        wireJ('c1', 'value', 'm1', 'a'),
      ],
    });

void main() {
  final reg = BlockRegistry.fromDirectory(Directory('blocks'));

  test('the RPi board package loads with a 40-pin header map and no compile FQBN', () {
    final b = loadRpi4();
    expect(b.findPin(PinKind.digital, 17), isNotNull);
    expect(b.findPin(PinKind.digital, 2), isNotNull);
    expect(b.findPin(PinKind.digital, 0), isNull, reason: 'ID_SD is not a GPIO');
    expect(b.findPin(PinKind.pwm, 18), isNotNull);
    expect(b.phoneUploadable, isFalse);
  });

  test('sample project validates for the Python target', () {
    final b = loadRpi4();
    final r = validate(sampleProject(), reg, b);
    expect(r.errors, isEmpty, reason: r.diagnostics.join('\n'));
  });

  test('generated Python has setup, loop, a GPIO setup and a main entry point', () {
    final b = loadRpi4();
    final p = sampleProject();
    expect(validate(p, reg, b).errors, isEmpty);
    final code = generatePython(buildIR(p, reg, b));
    expect(code, contains('import RPi.GPIO as GPIO'));
    expect(code, contains('def setup():'));
    expect(code, contains('def loop():'));
    expect(code, contains('GPIO.setmode(GPIO.BCM)'));
    expect(code, contains('GPIO.setup(4, GPIO.IN, pull_up_down=GPIO.PUD_UP)'));
    expect(code, contains('GPIO.output(27, GPIO.HIGH if (din1_value) else GPIO.LOW)'));
    expect(code, contains("if __name__ == '__main__':"));
    expect(code, isNot(contains('{{')), reason: 'unresolved placeholder');
    expect(code, isNot(contains('millis()')), reason: 'C++ leaked into Python');
  });

  test('generated Python passes py_compile (static check)', () async {
    final b = loadRpi4();
    final p = sampleProject();
    final code = generatePython(buildIR(p, reg, b));
    final dir = await Directory.systemTemp.createTemp('mb_py_');
    try {
      final f = File('${dir.path}/program.py')..writeAsStringSync(code);
      final r = await Process.run('python3', ['-m', 'py_compile', f.path]);
      expect(r.exitCode, 0, reason: '${r.stdout}\n${r.stderr}');
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test('dry run with a fake RPi.GPIO module: loop runs and drives the pins (not hardware)', () async {
    final b = loadRpi4();
    final p = sampleProject();
    final code = generatePython(buildIR(p, reg, b));
    final dir = await Directory.systemTemp.createTemp('mb_py_run_');
    try {
      File('${dir.path}/program.py').writeAsStringSync(code);
      Directory('${dir.path}/RPi').createSync();
      File('${dir.path}/RPi/__init__.py').writeAsStringSync('');
      File('${dir.path}/RPi/GPIO.py').writeAsStringSync('''
BCM = 11; OUT = 0; IN = 1; HIGH = 1; LOW = 0
PUD_OFF = 20; PUD_UP = 22; PUD_DOWN = 21
calls = []
def setmode(m): calls.append(("setmode", m))
def setup(pin, d, pull_up_down=None): calls.append(("setup", pin, d, pull_up_down))
def output(pin, v): calls.append(("output", pin, v))
def input(pin): return 1
def cleanup(): calls.append(("cleanup",))
''');
      File('${dir.path}/driver.py').writeAsStringSync('''
import sys, time
sys.path.insert(0, ".")
import program
from RPi import GPIO
program.setup()
for _ in range(60):
    program.loop()
    time.sleep(0.01)
kinds = sorted({c[0] for c in GPIO.calls})
print("CALLS", len(GPIO.calls), kinds)
print("HAS_OUTPUT", any(c[0] == "output" and c[1] == 27 for c in GPIO.calls))
print("HAS_BLINK", any(c[0] == "output" and c[1] == 17 for c in GPIO.calls))
''');
      final r = await Process.run('python3', ['driver.py'], workingDirectory: dir.path);
      expect(r.exitCode, 0, reason: '${r.stdout}\n${r.stderr}');
      expect(r.stdout, contains('HAS_OUTPUT True'));
      expect(r.stdout, contains('HAS_BLINK True'));
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test('a block without a Python template is refused for Python', () async {
    final b = loadRpi4();
    final src = decodeObject(File('blocks/imu_mpu6050.json').readAsStringSync());
    (src['code'] as Map).remove('python');
    final tmp = await Directory.systemTemp.createTemp('mb_nopy_');
    try {
      File('${tmp.path}/imu_mpu6050.json').writeAsStringSync(jsonEncode(src));
      final reg2 = BlockRegistry.fromDirectory(tmp);
      final p = Project.fromJson({
        'board': 'rpi4',
        'lang': 'python',
        'nodes': [nodeJ('imu', 'imu_mpu6050')],
        'wires': <Map<String, dynamic>>[],
      });
      expect(() => buildIR(p, reg2, b), throwsA(anything));
    } finally {
      await tmp.delete(recursive: true);
    }
  });

  test('an expression parameter is rendered as Python, not C, for Python', () {
    final b = loadRpi4();
    final reg2 = BlockRegistry.fromDirectory(Directory('blocks'));
    final p = Project.fromJson({
      'board': 'rpi4',
      'lang': 'python',
      'nodes': [nodeJ('ek', 'ekf_n')],
      'wires': <Map<String, dynamic>>[],
    });
    final code = generatePython(buildIR(p, reg2, b));
    expect(code, contains('def ek_fp(i, x, u):'));
    expect(code, isNot(contains('float ')));
    expect(code, isNot(contains(';')));
  });
}
