import 'dart:io';

import 'package:microblock_engine/microblock_engine.dart';
import 'package:test/test.dart';

// Batch 8 of the Python target (Raspberry Pi): state-space, observer, Kalman (N states), LQG,
// EKF, Gaussian and triangular fuzzy inference, FFT peak, Madgwick and Mahony AHRS filters.
// Expected numbers are hand-worked or from an independent plain-Python reference (see the
// comments). Dry run against a fake RPi.GPIO module (the blocks use no GPIO). Not hardware.

Map<String, dynamic> nodeJ(String id, String block, [Map<String, dynamic>? params]) =>
    {'id': id, 'block': block, if (params != null) 'params': params};

Map<String, dynamic> wireJ(String fn, String fp, String tn, String tp) =>
    {'from': [fn, fp], 'to': [tn, tp]};

const String driverPy = '''
import time
import program
program.setup()

N = 150
seq = {
    'k_u0': [0],
    'k_y1': [1],
    'k_y0': [0],
    'k_r10': [10],
    'k_ss': [1, 0, 0, 0],
    'k_u1': [1],
    'k_yek': [1, 2, 0, 1, 3, 0.5, 1, 2, 0, 1],
    'k_e': [0.5, 1.0],
    'k_de': [0, 1.0],
    'k_fft': [1, 0, -1, 0, 1, 0, -1, 0],
    'k_ax': [0],
    'k_ay': [0],
    'k_az': [0],
    'k_gx': [90] * 50 + [0],
    'k_gy': [0],
    'k_gz': [0],
}
names = ["ss1_out", "obs1_out", "kn1_out", "lq1_out", "ek1_out", "kn2_out",
         "fz1_out", "fg1_out", "fft1_freq", "fft1_amp", "mad1_roll", "mah1_roll"]
hist = {nm: [] for nm in names}
for i in range(N):
    for k, s in seq.items():
        setattr(program, k + '_value', s[min(i, len(s) - 1)])
    program.loop()
    for nm in names:
        hist[nm].append(getattr(program, nm))
    time.sleep(0.011)

def h(nm, a, b):
    return [round(v, 4) for v in hist[nm][a:b]]

print("SS", h("ss1_out", 0, 4))
print("OBS", h("obs1_out", 0, 3))
print("KN", h("kn1_out", 0, 2))
print("LQ", h("lq1_out", 0, 3))
print("EQ_OK", max(abs(a - b) for a, b in zip(hist["ek1_out"], hist["kn2_out"])) < 1e-9)
print("FZ", h("fz1_out", 0, 2))
print("FG", h("fg1_out", 0, 2))
print("FFT", round(hist["fft1_freq"][7], 4), round(hist["fft1_amp"][7], 4))
print("MAD", round(hist["mad1_roll"][49], 2), round(hist["mad1_roll"][149], 2))
print("MAH", round(hist["mah1_roll"][49], 2), round(hist["mah1_roll"][149], 2))
print("FINITE", all(v == v for nm in names for v in hist[nm]))
''';

void main() {
  final reg = BlockRegistry.fromDirectory(Directory('blocks'));
  final rpi = BoardDef.fromJson(decodeObject(File('sbc_staging/rpi4.json').readAsStringSync()));

  final project = Project.fromJson({
    'board': 'rpi4',
    'lang': 'python',
    'nodes': [
      nodeJ('k_u0', 'constant', {'value': 0}),
      nodeJ('k_y1', 'constant', {'value': 1}),
      nodeJ('k_y0', 'constant', {'value': 0}),
      nodeJ('k_r10', 'constant', {'value': 10}),
      nodeJ('k_ss', 'constant', {'value': 0}),
      nodeJ('k_u1', 'constant', {'value': 1}),
      nodeJ('k_yek', 'constant', {'value': 0}),
      nodeJ('k_e', 'constant', {'value': 0}),
      nodeJ('k_de', 'constant', {'value': 0}),
      nodeJ('k_fft', 'constant', {'value': 0}),
      nodeJ('k_ax', 'constant', {'value': 0}),
      nodeJ('k_ay', 'constant', {'value': 0}),
      nodeJ('k_az', 'constant', {'value': 0}),
      nodeJ('k_gx', 'constant', {'value': 0}),
      nodeJ('k_gy', 'constant', {'value': 0}),
      nodeJ('k_gz', 'constant', {'value': 0}),
      // State-space (3 states, default matrices): impulse response of the first state.
      nodeJ('ss1', 'state_space_n'),
      // Observer, one state: a=0.5, b=0, c=1, l=0.5, d=0.
      nodeJ('obs1', 'observer_n', {'a': '0.5', 'b': '0', 'c': '1', 'l': '0.5', 'd': 0}),
      // Kalman, one state: a=1, b=0, c=1, q=0.01, r=1, p0=1.
      nodeJ('kn1', 'kalman_n', {'a': '1', 'b': '0', 'c': '1', 'q': '0.01', 'r': 1, 'p0': '1'}),
      // LQG, one state: a=0.9, b=1, c=1, l=0.5, k=0.5, limits default.
      nodeJ('lq1', 'lqg_n', {'a': '0.9', 'b': '1', 'c': '1', 'l': '0.5', 'k': '0.5'}),
      // EKF with a linear model f = 0.9 x + u, compared with kalman_n (a=0.9, b=1) below.
      nodeJ('ek1', 'ekf_n', {'f': '0.9 * x0 + u', 'h': 'x0', 'q': '0.01', 'r': 0.5, 'xinit': '0', 'pinit': '1'}),
      nodeJ('kn2', 'kalman_n', {'a': '0.9', 'b': '1', 'c': '1', 'q': '0.01', 'r': 0.5, 'p0': '1'}),
      nodeJ('fz1', 'fuzzy2'),
      nodeJ('fg1', 'fuzzy2_gauss'),
      nodeJ('fft1', 'fft_peak', {'n': 8}),
      nodeJ('mad1', 'madgwick'),
      nodeJ('mah1', 'mahony'),
    ],
    'wires': [
      wireJ('k_ss', 'value', 'ss1', 'in'),
      wireJ('k_u0', 'value', 'obs1', 'u'),
      wireJ('k_y1', 'value', 'obs1', 'y'),
      wireJ('k_u0', 'value', 'kn1', 'u'),
      wireJ('k_y1', 'value', 'kn1', 'y'),
      wireJ('k_y0', 'value', 'lq1', 'y'),
      wireJ('k_r10', 'value', 'lq1', 'r'),
      wireJ('k_u1', 'value', 'ek1', 'u'),
      wireJ('k_yek', 'value', 'ek1', 'y'),
      wireJ('k_u1', 'value', 'kn2', 'u'),
      wireJ('k_yek', 'value', 'kn2', 'y'),
      wireJ('k_e', 'value', 'fz1', 'e'),
      wireJ('k_de', 'value', 'fz1', 'de'),
      wireJ('k_e', 'value', 'fg1', 'e'),
      wireJ('k_de', 'value', 'fg1', 'de'),
      wireJ('k_fft', 'value', 'fft1', 'in'),
      wireJ('k_ax', 'value', 'mad1', 'ax'),
      wireJ('k_ay', 'value', 'mad1', 'ay'),
      wireJ('k_az', 'value', 'mad1', 'az'),
      wireJ('k_gx', 'value', 'mad1', 'gx'),
      wireJ('k_gy', 'value', 'mad1', 'gy'),
      wireJ('k_gz', 'value', 'mad1', 'gz'),
      wireJ('k_ax', 'value', 'mah1', 'ax'),
      wireJ('k_ay', 'value', 'mah1', 'ay'),
      wireJ('k_az', 'value', 'mah1', 'az'),
      wireJ('k_gx', 'value', 'mah1', 'gx'),
      wireJ('k_gy', 'value', 'mah1', 'gy'),
      wireJ('k_gz', 'value', 'mah1', 'gz'),
    ],
  });

  test('batch-8 project validates for Python', () {
    final r = validate(project, reg, rpi);
    expect(r.errors, isEmpty, reason: r.diagnostics.join('\n'));
  });

  test('generated code compiles and has no unresolved placeholders', () async {
    final code = generatePython(buildIR(project, reg, rpi));
    expect(code, isNot(contains('{{')));
    final dir = await Directory.systemTemp.createTemp('mb_py_b8_');
    try {
      final f = File('${dir.path}/program.py')..writeAsStringSync(code);
      final r = await Process.run('python3', ['-m', 'py_compile', f.path]);
      expect(r.exitCode, 0, reason: '${r.stdout}\n${r.stderr}');
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test('numeric dry run of batch 8 (not hardware)', () async {
    final code = generatePython(buildIR(project, reg, rpi));
    final dir = await Directory.systemTemp.createTemp('mb_py_b8run_');
    try {
      File('${dir.path}/program.py').writeAsStringSync(code);
      File('${dir.path}/driver.py').writeAsStringSync(driverPy);
      final r = await Process.run('python3', ['driver.py'], workingDirectory: dir.path);
      expect(r.exitCode, 0, reason: '${r.stdout}\n${r.stderr}');
      final out = r.stdout as String;
      expect(out, contains('SS [0.0, 1.0, 0.5, 0.25]'));
      expect(out, contains('OBS [0.0, 0.5, 0.5]'));
      expect(out, contains('KN [0.5025, 0.6711]'));
      expect(out, contains('LQ [10.0, 7.5, 7.0]'));
      expect(out, contains('EQ_OK True'));
      expect(out, contains('FZ [0.25, 1.0]'));
      expect(out, contains('FG [0.1335, 0.4964]'));
      expect(out, contains('FFT 25.0 1.0'));
      expect(out, contains('MAD 45.0 45.0'));
      expect(out, contains('MAH 45.0 45.0'));
      expect(out, contains('FINITE True'));
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
