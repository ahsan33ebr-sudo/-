import 'dart:io';

import 'package:microblock_engine/microblock_engine.dart';
import 'package:test/test.dart';

// Batch 3 of the Python target: stateful blocks with one input.
// The driver changes the constant nodes between loop() calls, which acts as a simulated input.
// Each step sleeps 0.12 s so every sampled block (10 to 100 ms) runs on each step.
// Expected values are hand-worked. Static checks plus a dry run against fake RPi.GPIO. Not hardware.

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
inputs = {5: 0, 6: 0}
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
      nodeJ('cvh', 'constant', {'value': 20}),
      nodeJ('hy1', 'hysteresis', {'setpoint': 25, 'band': 2, 'mode': 'heat'}),
      nodeJ('din_e', 'digital_in', {'pin': 5}),
      nodeJ('ed1', 'edge_detector', {'mode': 'rising'}),
      nodeJ('cvr', 'constant', {'value': 0}),
      nodeJ('rl1', 'rate_limit', {'max_rate': 10}),
      nodeJ('cvp', 'constant', {'value': 0}),
      nodeJ('pk1', 'peak_hold', {'decay': 0.5}),
      nodeJ('din_d', 'digital_in', {'pin': 6}),
      nodeJ('db1', 'debounce', {'time_ms': 50}),
      nodeJ('tm1', 'timer', {'delay': 1}),
      nodeJ('cvu', 'constant', {'value': 7}),
      nodeJ('ud1', 'unit_delay'),
    ],
    'wires': [
      wireJ('cvh', 'value', 'hy1', 'value'),
      wireJ('din_e', 'value', 'ed1', 'in'),
      wireJ('cvr', 'value', 'rl1', 'in'),
      wireJ('cvp', 'value', 'pk1', 'in'),
      wireJ('din_d', 'value', 'db1', 'in'),
      wireJ('din_d', 'value', 'tm1', 'in'),
      wireJ('cvu', 'value', 'ud1', 'in'),
    ],
  });

  test('batch-3 project validates for Python', () {
    final r = validate(project, reg, rpi);
    expect(r.errors, isEmpty, reason: r.diagnostics.join('\n'));
  });

  test('generated code compiles and has no unresolved placeholders', () async {
    final code = generatePython(buildIR(project, reg, rpi));
    expect(code, isNot(contains('{{')));
    final dir = await Directory.systemTemp.createTemp('mb_py_b3_');
    try {
      final f = File('${dir.path}/program.py')..writeAsStringSync(code);
      final r = await Process.run('python3', ['-m', 'py_compile', f.path]);
      expect(r.exitCode, 0, reason: '${r.stdout}\n${r.stderr}');
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test('numeric dry run of the stateful blocks (not hardware)', () async {
    final code = generatePython(buildIR(project, reg, rpi));
    final dir = await Directory.systemTemp.createTemp('mb_py_b3run_');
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

def step():
    program.loop()
    time.sleep(0.12)

# unit_delay: out is the previous input. Input is 7.
step(); print("UD", program.ud1_out)
step(); print("UD", program.ud1_out)

# hysteresis, heat, setpoint 25 band 2: on below 24, off above 26, otherwise unchanged.
for v in [20.0, 25.0, 27.0, 25.0]:
    program.cvh_value = v
    step(); print("HY", v, program.hy1_out)

# edge detector, rising: True only on a 0->1 step.
for v in [0.0, 1.0, 1.0, 0.0, 1.0]:
    GPIO.inputs[5] = int(v)
    step(); print("ED", v, program.ed1_out)

# rate limit, max 10 per s, sampled every 10 ms: at most 0.1 per step.
program.cvr_value = 0.0
step(); print("RL", round(program.rl1_out, 3))
program.cvr_value = 1.0
step(); print("RL", round(program.rl1_out, 3))

# peak hold, decay 0.5 per s, sampled every 50 ms: falls by 0.025 per step.
program.cvp_value = 1.0
step(); print("PK", round(program.pk1_out, 3))
program.cvp_value = 0.0
step(); print("PK", round(program.pk1_out, 3))

# debounce 50 ms: the first step only starts the timer; the second step passes 50 ms.
GPIO.inputs[6] = 1
step(); print("DB", program.db1_out)
step(); print("DB", program.db1_out)
''');
      final r = await Process.run('python3', ['driver.py'], workingDirectory: dir.path);
      expect(r.exitCode, 0, reason: '${r.stdout}\n${r.stderr}');
      final out = r.stdout as String;
      expect(out, contains('UD 0.0'));
      expect(out, contains('UD 7.0'));
      expect(out, contains('HY 20.0 True'));
      expect(out, contains('HY 25.0 True'));
      expect(out, contains('HY 27.0 False'));
      expect(out, contains('HY 25.0 False'));
      expect(out, contains('ED 0.0 False'));
      expect(out, contains('ED 1.0 True'));
      expect(out, contains('ED 0.0 False'));
      expect(out, contains('RL 0.0'));
      expect(out, contains('RL 0.1'));
      expect(out, contains('PK 1.0'));
      expect(out, contains('PK 0.975'));
      expect(out, contains('DB False'));
      expect(out, contains('DB True'));
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
