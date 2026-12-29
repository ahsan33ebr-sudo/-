import 'dart:io';

import 'package:microblock_engine/microblock_engine.dart';
import 'package:test/test.dart';

// Numeric dry run of the first Python batch against a fake RPi.GPIO module.
// Not hardware. The expected values are worked out by hand from the block rules.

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
def input(pin): return 0
def cleanup(): calls.append(("cleanup",))
''';

void main() {
  final reg = BlockRegistry.fromDirectory(Directory('blocks'));
  final rpi = BoardDef.fromJson(decodeObject(File('sbc_staging/rpi4.json').readAsStringSync()));

  // c1=-3 -> abs=3 -> gain x2=6 -> map 0..10 to 0..100 = 60 -> deadband(50,5): |60-50|>5 so 60
  //   -> minmax min with 30 = 30 -> interp 0..10 to 0..100, clamp: 30 is above 10 so 100.
  final project = Project.fromJson({
    'board': 'rpi4',
    'lang': 'python',
    'nodes': [
      nodeJ('c1', 'constant', {'value': -3}),
      nodeJ('ab1', 'abs'),
      nodeJ('g1', 'gain', {'k': 2}),
      nodeJ('mp1', 'map', {'in_min': 0, 'in_max': 10, 'out_min': 0, 'out_max': 100}),
      nodeJ('db1', 'deadband', {'center': 50, 'band': 5}),
      nodeJ('mm1', 'minmax', {'op': 'min', 'b_default': 30}),
      nodeJ('ip1', 'interp', {'x0': 0, 'y0': 0, 'x1': 10, 'y1': 100, 'range': 'clamp'}),
      nodeJ('rl1', 'relay', {'pin': 22, 'active': 'high'}),
    ],
    'wires': [
      wireJ('c1', 'value', 'ab1', 'in'),
      wireJ('ab1', 'out', 'g1', 'in'),
      wireJ('g1', 'out', 'mp1', 'x'),
      wireJ('mp1', 'out', 'db1', 'in'),
      wireJ('db1', 'out', 'mm1', 'a'),
      wireJ('mm1', 'out', 'ip1', 'in'),
    ],
  });

  test('batch-1 project validates for Python', () {
    final r = validate(project, reg, rpi);
    expect(r.errors, isEmpty, reason: r.diagnostics.join('\n'));
  });

  test('generated code has no unresolved placeholders and compiles', () async {
    final code = generatePython(buildIR(project, reg, rpi));
    expect(code, isNot(contains('{{')));
    expect(code, isNot(contains('{a}')));
    final dir = await Directory.systemTemp.createTemp('mb_py_b1_');
    try {
      final f = File('${dir.path}/program.py')..writeAsStringSync(code);
      final r = await Process.run('python3', ['-m', 'py_compile', f.path]);
      expect(r.exitCode, 0, reason: '${r.stdout}\n${r.stderr}');
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test('numeric dry run gives the hand-worked values (not hardware)', () async {
    final code = generatePython(buildIR(project, reg, rpi));
    final dir = await Directory.systemTemp.createTemp('mb_py_b1run_');
    try {
      File('${dir.path}/program.py').writeAsStringSync(code);
      Directory('${dir.path}/RPi').createSync();
      File('${dir.path}/RPi/__init__.py').writeAsStringSync('');
      File('${dir.path}/RPi/GPIO.py').writeAsStringSync(fakeGpio);
      File('${dir.path}/driver.py').writeAsStringSync('''
import program
program.setup()
program.loop()
print("AB1", program.ab1_out)
print("G1", program.g1_out)
print("MP1", program.mp1_out)
print("DB1", program.db1_out)
print("MM1", program.mm1_out)
print("IP1", program.ip1_out)
from RPi import GPIO
print("RL", [c for c in GPIO.calls if c[0] == "output"])
''');
      final r = await Process.run('python3', ['driver.py'], workingDirectory: dir.path);
      expect(r.exitCode, 0, reason: '${r.stdout}\n${r.stderr}');
      final out = r.stdout as String;
      expect(out, contains('AB1 3.0'));
      expect(out, contains('G1 6.0'));
      expect(out, contains('MP1 60.0'));
      expect(out, contains('DB1 60.0'));
      expect(out, contains('MM1 30.0'));
      expect(out, contains('IP1 100.0'));
      // relay on input is unwired, so it takes its default (False): active high -> LOW.
      expect(out, contains('RL [(\'output\', 22, 0)]'));
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
