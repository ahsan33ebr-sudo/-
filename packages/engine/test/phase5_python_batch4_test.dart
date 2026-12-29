import 'dart:io';

import 'package:microblock_engine/microblock_engine.dart';
import 'package:test/test.dart';

// Batch 4 of the Python target: filters and controllers with numeric inputs.
// The driver sets the constant nodes between loop() calls (simulated inputs).
// Each step sleeps 0.12 s so the sampled blocks (10 to 100 ms) run on every step.
// Expected values are hand-worked. Dry run against fake RPi.GPIO. Not hardware.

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

  final project = Project.fromJson({
    'board': 'rpi4',
    'lang': 'python',
    'nodes': [
      nodeJ('cvi', 'constant', {'value': 1}),
      nodeJ('ig1', 'integrator', {'init': 0, 'out_min': -100, 'out_max': 100}),
      nodeJ('cvl', 'constant', {'value': 10}),
      nodeJ('lp1', 'low_pass', {'alpha': 0.2}),
      nodeJ('cva', 'constant', {'value': 4}),
      nodeJ('ma1', 'moving_average', {'window': 4}),
      nodeJ('cvm', 'constant', {'value': 5}),
      nodeJ('md1', 'median', {'window': 3}),
      nodeJ('cvd', 'constant', {'value': 0}),
      nodeJ('df1', 'derivative', {'tau': 0.05, 'gain': 1}),
      nodeJ('cvsp', 'constant', {'value': 30}),
      nodeJ('cvpv', 'constant', {'value': 20}),
      nodeJ('pi1', 'pi', {'kp': 1, 'ki': 0.1, 'out_min': 0, 'out_max': 255}),
      nodeJ('pd1', 'pid', {'kp': 1, 'ki': 0.1, 'kd': 0, 'out_min': 0, 'out_max': 255}),
      nodeJ('cvz', 'constant', {'value': -1}),
      nodeJ('zc1', 'zero_cross', {'threshold': 0, 'mode': 'rising'}),
      nodeJ('cvr', 'constant', {'value': 3}),
      nodeJ('rm1', 'rms', {'window': 2}),
    ],
    'wires': [
      wireJ('cvi', 'value', 'ig1', 'in'),
      wireJ('cvl', 'value', 'lp1', 'in'),
      wireJ('cva', 'value', 'ma1', 'in'),
      wireJ('cvm', 'value', 'md1', 'in'),
      wireJ('cvd', 'value', 'df1', 'in'),
      wireJ('cvpv', 'value', 'pi1', 'pv'),
      wireJ('cvsp', 'value', 'pi1', 'sp'),
      wireJ('cvpv', 'value', 'pd1', 'pv'),
      wireJ('cvsp', 'value', 'pd1', 'sp'),
      wireJ('cvz', 'value', 'zc1', 'in'),
      wireJ('cvr', 'value', 'rm1', 'in'),
    ],
  });

  test('batch-4 project validates for Python', () {
    final r = validate(project, reg, rpi);
    expect(r.errors, isEmpty, reason: r.diagnostics.join('\n'));
  });

  test('generated code compiles and has no unresolved placeholders', () async {
    final code = generatePython(buildIR(project, reg, rpi));
    expect(code, isNot(contains('{{')));
    final dir = await Directory.systemTemp.createTemp('mb_py_b4_');
    try {
      final f = File('${dir.path}/program.py')..writeAsStringSync(code);
      final r = await Process.run('python3', ['-m', 'py_compile', f.path]);
      expect(r.exitCode, 0, reason: '${r.stdout}\n${r.stderr}');
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test('numeric dry run of batch 4 (not hardware)', () async {
    final code = generatePython(buildIR(project, reg, rpi));
    final dir = await Directory.systemTemp.createTemp('mb_py_b4run_');
    try {
      File('${dir.path}/program.py').writeAsStringSync(code);
      Directory('${dir.path}/RPi').createSync();
      File('${dir.path}/RPi/__init__.py').writeAsStringSync('');
      File('${dir.path}/RPi/GPIO.py').writeAsStringSync(fakeGpio);
      File('${dir.path}/driver.py').writeAsStringSync('''
import time
import program
program.setup()

# Each loop() call runs every block once. Inputs are set per step, then all outputs are recorded.
seq = {
    'cvi': [1, 1, 1, 1, 1, 1],
    'cvl': [10, 0, 0, 0, 0, 0],
    'cva': [4, 8, 8, 8, 8, 8],
    'cvm': [5, 1, 9, 9, 9, 9],
    'cvd': [0, 1, 1, 1, 1, 1],
    'cvz': [-1, 1, 1, -1, 1, 1],
    'cvr': [3, 4, 4, 4, 4, 4],
}
rec = {k: [] for k in ['IG', 'LP', 'MA', 'MD', 'DF', 'PI', 'PD', 'ZC', 'RMS']}
for i in range(6):
    program.cvi_value = float(seq['cvi'][i])
    program.cvl_value = float(seq['cvl'][i])
    program.cva_value = float(seq['cva'][i])
    program.cvm_value = float(seq['cvm'][i])
    program.cvd_value = float(seq['cvd'][i])
    program.cvz_value = float(seq['cvz'][i])
    program.cvr_value = float(seq['cvr'][i])
    program.loop()
    time.sleep(0.12)
    rec['IG'].append(round(program.ig1_out, 2))
    rec['LP'].append(round(program.lp1_out, 2))
    rec['MA'].append(round(program.ma1_out, 2))
    rec['MD'].append(round(program.md1_out, 2))
    rec['DF'].append(round(program.df1_out, 1))
    rec['PI'].append(round(program.pi1_out, 1))
    rec['PD'].append(round(program.pd1_out, 1))
    rec['ZC'].append(program.zc1_out)
    rec['RMS'].append(round(program.rm1_out, 2))
for k, v in rec.items():
    print(k, v)
''');
      final r = await Process.run('python3', ['driver.py'], workingDirectory: dir.path);
      expect(r.exitCode, 0, reason: '${r.stdout}\n${r.stderr}');
      final out = r.stdout as String;
      expect(out, contains('IG [0.0, 0.01, 0.02, 0.03, 0.04, 0.05]'));
      expect(out, contains('LP [10.0, 8.0, 6.4, 5.12, 4.1, 3.28]'));
      expect(out, contains('MA [1.0, 3.0, 5.0, 7.0, 8.0, 8.0]'));
      expect(out, contains('MD [0.0, 1.0, 5.0, 9.0, 9.0, 9.0]'));
      expect(out, contains('DF [0.0, 16.7, 13.9, 11.6, 9.6, 8.0]'));
      expect(out, contains('PI [10.0, 10.1, 10.2, 10.3, 10.4, 10.5]'));
      expect(out, contains('PD [10.0, 10.1, 10.2, 10.3, 10.4, 10.5]'));
      expect(out, contains('ZC [False, True, False, False, True, False]'));
      expect(out, contains('RMS [2.12, 3.54, 4.0, 4.0, 4.0, 4.0]'));
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
