import 'dart:io';

import 'package:microblock_engine/microblock_engine.dart';
import 'package:test/test.dart';

// Batch 5 of the Python target: press_type, random_num and timer (with a real delay).
// The fake GPIO input levels are set per step. Each step sleeps 0.12 s, so time-based logic
// (long press 400 ms, double-click gap 300 ms, timer 200 ms) follows the step count.
// Expected step numbers are hand-worked. Dry run against fake RPi.GPIO. Not hardware.

Map<String, dynamic> nodeJ(String id, String block, [Map<String, dynamic>? params]) =>
    {'id': id, 'block': block, if (params != null) 'params': params};

Map<String, dynamic> wireJ(String fn, String fp, String tn, String tp) =>
    {'from': [fn, fp], 'to': [tn, tp]};

const String fakeGpio = '''
BCM = 11; OUT = 0; IN = 1; HIGH = 1; LOW = 0
PUD_OFF = 20; PUD_UP = 22; PUD_DOWN = 21
calls = []
def setmode(m): calls.append(("setmode", m))
def setup(pin, d, pull_up_down=None): calls.append(("setup", pin, d))
def output(pin, v): calls.append(("output", pin, v))
inputs = {7: 0, 8: 0}
def input(pin): return inputs.get(pin, 0)
def cleanup(): calls.append(("cleanup",))
''';

void main() {
  final reg = BlockRegistry.fromDirectory(Directory('blocks'));
  final rpi = BoardDef.fromJson(decodeObject(File('sbc_staging/rpi4.json').readAsStringSync()));

  final project = Project.fromJson({
    'board': 'rpi4',
    'lang': 'python',
    'nodes': [
      nodeJ('din_b', 'digital_in', {'pin': 7}),
      nodeJ('pt1', 'press_type', {'long_ms': 400, 'gap_ms': 300}),
      nodeJ('din_t', 'digital_in', {'pin': 8}),
      nodeJ('tm1', 'timer', {'delay': 0.2}),
      nodeJ('rn1', 'random_num', {'lo': 2, 'hi': 5}),
    ],
    'wires': [
      wireJ('din_b', 'value', 'pt1', 'in'),
      wireJ('din_t', 'value', 'tm1', 'in'),
    ],
  });

  test('batch-5 project validates for Python', () {
    final r = validate(project, reg, rpi);
    expect(r.errors, isEmpty, reason: r.diagnostics.join('\n'));
  });

  test('generated code compiles and has no unresolved placeholders', () async {
    final code = generatePython(buildIR(project, reg, rpi));
    expect(code, isNot(contains('{{')));
    final dir = await Directory.systemTemp.createTemp('mb_py_b5_');
    try {
      final f = File('${dir.path}/program.py')..writeAsStringSync(code);
      final r = await Process.run('python3', ['-m', 'py_compile', f.path]);
      expect(r.exitCode, 0, reason: '${r.stdout}\n${r.stderr}');
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test('numeric dry run: press types, timer and random range (not hardware)', () async {
    final code = generatePython(buildIR(project, reg, rpi));
    final dir = await Directory.systemTemp.createTemp('mb_py_b5run_');
    try {
      File('${dir.path}/program.py').writeAsStringSync(code);
      Directory('${dir.path}/RPi').createSync();
      File('${dir.path}/RPi/__init__.py').writeAsStringSync('');
      File('${dir.path}/RPi/GPIO.py').writeAsStringSync(fakeGpio);
      File('${dir.path}/driver.py').writeAsStringSync('''
import time
import program
from RPi import GPIO
program.setup()

# Button levels per step (1-based step numbers in the comments below).
button = [1, 0, 0, 0, 0, 0,   # 1-6: single click, released 0.12 s after the press, click fires at step 5
          1, 0, 1, 0, 0, 0,   # 7-12: double click, second release at step 10
          1, 1, 1, 1, 1, 0]   # 13-18: long press, released after 0.6 s, long fires at step 18
timer_in = [1, 1, 1, 1, 0]    # timer: input high for 4 steps, timer fires at step 3 (0.24 s)

clicks, doubles, longs, timer_q, rand_ok = [], [], [], [], True
for i, b in enumerate(button):
    GPIO.inputs[7] = b
    GPIO.inputs[8] = timer_in[i] if i < len(timer_in) else 0
    program.loop()
    time.sleep(0.12)
    if i + 1 <= len(timer_in):
        timer_q.append(program.tm1_q)
    if program.pt1_click: clicks.append(i + 1)
    if program.pt1_double_click: doubles.append(i + 1)
    if program.pt1_long_press: longs.append(i + 1)
    rand_ok = rand_ok and (2 <= program.rn1_out <= 5)
print("CLICK", clicks)
print("DOUBLE", doubles)
print("LONG", longs)
print("TIMER", timer_q)
print("RAND_OK", rand_ok)
''');
      final r = await Process.run('python3', ['driver.py'], workingDirectory: dir.path);
      expect(r.exitCode, 0, reason: '${r.stdout}\n${r.stderr}');
      final out = r.stdout as String;
      expect(out, contains('CLICK [5]'));
      expect(out, contains('DOUBLE [10]'));
      expect(out, contains('LONG [18]'));
      expect(out, contains('TIMER [False, False, True, True, False]'));
      expect(out, contains('RAND_OK True'));
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
