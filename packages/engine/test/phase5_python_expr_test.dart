import 'dart:convert';
import 'dart:io';

import 'package:microblock_engine/microblock_engine.dart';
import 'package:test/test.dart';

// Python target: expression translation (checked against the Dart evaluator) and
// three simple blocks (lookup_table, state_space2, lqr2) with hand-worked values.
// Dry run against fake RPi.GPIO. Not hardware.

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
  test('expression translation matches the Dart evaluator (Python run)', () async {
    const exprs = [
      'x0 + 2.0 * u',
      '(-x1) ^ 2.0',
      'sin(x0) * p0',
      'sqrt(abs(x1 - u)) / (p1 + 1.0)',
      'exp(-x0) + cos(u)',
      '2.0 ^ 3.0',
      '(x0 - p0) * (x1 + 0.5) / 4.0',
    ];
    const x = [0.4, 1.2];
    const u = 0.7;
    const pv = [1.5, 3.0];
    final dart = [
      for (final s in exprs) evalExpr(parseExpr(s, nx: 2, np: 2), x, u, pv),
    ];
    // The expressions are parsed by the same parser the blocks use; the translation is
    // then evaluated by Python. Both sides must agree to 1e-9.
    final pyExprs = [for (final s in exprs) exprToPy(parseExpr(s, nx: 2, np: 2), pv)];
    final dir = await Directory.systemTemp.createTemp('mb_py_expr_');
    try {
      File('${dir.path}/eval.py').writeAsStringSync('''
import math, json
x = [0.4, 1.2]
u = 0.7
exprs = ${jsonEncode(pyExprs)}
print(json.dumps([eval(e) for e in exprs]))
''');
      final r = await Process.run('python3', ['eval.py'], workingDirectory: dir.path);
      expect(r.exitCode, 0, reason: '${r.stdout}\n${r.stderr}');
      final py = (jsonDecode(r.stdout as String) as List).map((e) => (e as num).toDouble()).toList();
      for (var i = 0; i < exprs.length; i++) {
        expect((py[i] - dart[i]).abs(), lessThan(1e-9), reason: '${exprs[i]}: python ${py[i]} vs dart ${dart[i]}');
      }
    } finally {
      await dir.delete(recursive: true);
    }
  });

  final reg = BlockRegistry.fromDirectory(Directory('blocks'));
  final rpi = BoardDef.fromJson(decodeObject(File('sbc_staging/rpi4.json').readAsStringSync()));

  final project = Project.fromJson({
    'board': 'rpi4',
    'lang': 'python',
    'nodes': [
      nodeJ('cvl', 'constant', {'value': 0}),
      nodeJ('lk1', 'lookup_table', {'xs': '0, 512, 1023', 'ys': '0, 25, 100'}),
      nodeJ('cvu', 'constant', {'value': 1}),
      nodeJ('ss1', 'state_space2', {'a11': 0.5, 'a12': 0, 'a21': 0, 'a22': 0.5, 'b1': 1, 'b2': 0, 'c1': 1, 'c2': 0, 'd': 0}),
      nodeJ('cvx1', 'constant', {'value': 2}),
      nodeJ('cvx2', 'constant', {'value': 4}),
      nodeJ('cvr', 'constant', {'value': 10}),
      nodeJ('lq1', 'lqr2', {'k1': 1, 'k2': 0.5, 'kr': 1, 'umin': -255, 'umax': 255}),
    ],
    'wires': [
      wireJ('cvl', 'value', 'lk1', 'in'),
      wireJ('cvu', 'value', 'ss1', 'in'),
      wireJ('cvx1', 'value', 'lq1', 'x1'),
      wireJ('cvx2', 'value', 'lq1', 'x2'),
      wireJ('cvr', 'value', 'lq1', 'r'),
    ],
  });

  test('batch-6 project validates for Python', () {
    final r = validate(project, reg, rpi);
    expect(r.errors, isEmpty, reason: r.diagnostics.join('\n'));
  });

  test('numeric dry run: lookup table, state space and LQR (not hardware)', () async {
    final code = generatePython(buildIR(project, reg, rpi));
    expect(code, isNot(contains('{{')));
    final dir = await Directory.systemTemp.createTemp('mb_py_b6run_');
    try {
      File('${dir.path}/program.py').writeAsStringSync(code);
      Directory('${dir.path}/RPi').createSync();
      File('${dir.path}/RPi/__init__.py').writeAsStringSync('');
      File('${dir.path}/RPi/GPIO.py').writeAsStringSync(fakeGpio);
      File('${dir.path}/driver.py').writeAsStringSync('''
import time
import program
program.setup()

# Every block runs on each loop() call, so inputs are set per step and all outputs recorded per step.
cvl = [0.0, 256.0, 768.0, 2000.0]
cvu = [1.0, 0.0, 0.0, 0.0]
cvr = [10.0, 1000.0, 10.0, 10.0]
lk, ss, lq = [], [], []
for i in range(4):
    program.cvl_value = cvl[i]
    program.cvu_value = cvu[i]
    program.cvr_value = cvr[i]
    program.loop()
    time.sleep(0.02)
    lk.append(round(program.lk1_out, 2))
    ss.append(round(program.ss1_out, 3))
    lq.append(round(program.lq1_out, 2))
print("LK", lk)
print("SS", ss)
print("LQ", lq)
''');
      final r = await Process.run('python3', ['driver.py'], workingDirectory: dir.path);
      expect(r.exitCode, 0, reason: '${r.stdout}\n${r.stderr}');
      final out = r.stdout as String;
      expect(out, contains('LK [0.0, 12.5, 62.57, 100.0]'));
      expect(out, contains('SS [0.0, 1.0, 0.5, 0.25]'));
      expect(out, contains('LQ [6.0, 255.0, 6.0, 6.0]'));
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
