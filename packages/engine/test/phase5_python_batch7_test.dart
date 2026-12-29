import 'dart:io';

import 'package:microblock_engine/microblock_engine.dart';
import 'package:test/test.dart';

// Batch 7 of the Python target (Raspberry Pi, RPi.GPIO): FIR, IIR, Kalman 1D, linear regression,
// Goertzel, window statistics, preset filter, continuous transfer function, PWM, buzzer, DC motor,
// servo (software PWM) and ultrasonic. Numeric values are hand-worked. Dry run against a fake
// RPi.GPIO module. Not hardware.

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
inputs = {7: 0, 24: 0}
def input(pin): return inputs.get(pin, 0)
def cleanup(): calls.append(("cleanup",))
class PWM:
    def __init__(self, pin, freq):
        self.pin = pin
        calls.append(("pwm_new", pin, freq))
    def start(self, d): calls.append(("start", self.pin, d))
    def ChangeDutyCycle(self, d): calls.append(("duty", self.pin, d))
    def stop(self): calls.append(("stop", self.pin))
''';

const String driverPy = '''
import time
import program
from RPi import GPIO
program.setup()

N = 150
seq = {
    'k_fir': [1, 0, 0, 0, 0],
    'k_iir': [1, 0, 0, 0, 0],
    'k_kal': [0, 1],
    'k_lin': [1, 2, 3, 4, 5],
    'k_gz': [0],
    'k_ws': [1, 2, 3, 4, 5],
    'k_flt': [1],
    'k_tf': [1],
    'k_pwm': [40],
    'k_dc': [60],
    'k_sv': [90],
}
din7 = [0, 1, 0]
names = ["fir1_out", "iir1_out", "kal1_out", "lin1_out", "lin2_out", "gz1_out", "ws1_out", "flt1_out", "tf1_out"]
hist = {nm: [] for nm in names}
for i in range(N):
    for k, s in seq.items():
        setattr(program, k + '_value', s[min(i, len(s) - 1)])
    GPIO.inputs[7] = din7[min(i, len(din7) - 1)]
    program.loop()
    for nm in names:
        hist[nm].append(getattr(program, nm))
    time.sleep(0.011)

def h(nm, a, b):
    return [round(v, 4) for v in hist[nm][a:b]]

print("FIR", h("fir1_out", 0, 5))
print("IIR", h("iir1_out", 0, 5))
print("KAL", h("kal1_out", 0, 2))
print("LIN", h("lin1_out", 2, 5))
print("PRED", h("lin2_out", 2, 5))
print("GZ", [round(abs(v), 6) for v in hist["gz1_out"]][-1:])
print("WS", h("ws1_out", 2, 5))
print("FLT", round(hist["flt1_out"][-1], 3))
print("TF", round(hist["tf1_out"][-1], 3))
print("PWM", [c for c in GPIO.calls if c[0] == "duty" and c[1] == 18][-1])
print("DIR", [c for c in GPIO.calls if c[0] == "output" and c[1] == 27][-1])
print("DCD", [c for c in GPIO.calls if c[0] == "duty" and c[1] == 13][-1])
print("SV", [c for c in GPIO.calls if c[0] == "duty" and c[1] == 22][-1])
print("BZ", [c for c in GPIO.calls if c[1] == 17 and c[0] in ("start", "stop")])
print("US", program.us1_distance)
''';

void main() {
  final reg = BlockRegistry.fromDirectory(Directory('blocks'));
  final rpi = BoardDef.fromJson(decodeObject(File('sbc_staging/rpi4.json').readAsStringSync()));

  final project = Project.fromJson({
    'board': 'rpi4',
    'lang': 'python',
    'nodes': [
      nodeJ('k_fir', 'constant', {'value': 0}),
      nodeJ('fir1', 'fir', {'b0': 0.5, 'b1': 0.25, 'b2': 0.125, 'b3': 0.125}),
      nodeJ('k_iir', 'constant', {'value': 0}),
      nodeJ('iir1', 'iir', {'b0': 1, 'b1': 0, 'b2': 0, 'a1': -0.5, 'a2': 0}),
      nodeJ('k_kal', 'constant', {'value': 0}),
      nodeJ('kal1', 'kalman1d', {'q': 0.01, 'r': 0.1}),
      nodeJ('k_lin', 'constant', {'value': 0}),
      nodeJ('lin1', 'linreg', {'mode': 'slope', 'window': 3}),
      nodeJ('lin2', 'linreg', {'mode': 'predict', 'window': 3}),
      nodeJ('k_gz', 'constant', {'value': 0}),
      nodeJ('gz1', 'goertzel', {'freq': 20, 'n': 8}),
      nodeJ('k_ws', 'constant', {'value': 0}),
      nodeJ('ws1', 'window_stats', {'mode': 'mean', 'window': 3}),
      nodeJ('k_flt', 'constant', {'value': 1}),
      nodeJ('flt1', 'filter_preset', {'ftype': 'lowpass', 'cutoff': 5, 'q': 0.707}),
      nodeJ('k_tf', 'constant', {'value': 1}),
      nodeJ('tf1', 'tf_continuous', {'n2': 0, 'n1': 0, 'n0': 1, 'd2': 0, 'd1': 0.1, 'd0': 1}),
      nodeJ('k_pwm', 'constant', {'value': 40}),
      nodeJ('pwm1', 'pwm', {'pin': 18}),
      nodeJ('din7', 'digital_in', {'pin': 7}),
      nodeJ('bz1', 'buzzer', {'pin': 17, 'frequency': 1000}),
      nodeJ('k_dc', 'constant', {'value': 60}),
      nodeJ('dc1', 'dc_motor', {'pwm_pin': 13, 'dir_pin': 27}),
      nodeJ('k_sv', 'constant', {'value': 90}),
      nodeJ('sv1', 'servo', {'pin': 22}),
      nodeJ('us1', 'ultrasonic', {'trig_pin': 23, 'echo_pin': 24, 'timeout_us': 25000}),
    ],
    'wires': [
      wireJ('k_fir', 'value', 'fir1', 'in'),
      wireJ('k_iir', 'value', 'iir1', 'in'),
      wireJ('k_kal', 'value', 'kal1', 'in'),
      wireJ('k_lin', 'value', 'lin1', 'in'),
      wireJ('k_lin', 'value', 'lin2', 'in'),
      wireJ('k_gz', 'value', 'gz1', 'in'),
      wireJ('k_ws', 'value', 'ws1', 'in'),
      wireJ('k_flt', 'value', 'flt1', 'in'),
      wireJ('k_tf', 'value', 'tf1', 'in'),
      wireJ('k_pwm', 'value', 'pwm1', 'duty'),
      wireJ('din7', 'value', 'bz1', 'on'),
      wireJ('k_dc', 'value', 'dc1', 'speed'),
      wireJ('k_sv', 'value', 'sv1', 'angle'),
    ],
  });

  test('batch-7 project validates for Python', () {
    final r = validate(project, reg, rpi);
    expect(r.errors, isEmpty, reason: r.diagnostics.join('\n'));
  });

  test('generated code compiles and has no unresolved placeholders', () async {
    final code = generatePython(buildIR(project, reg, rpi));
    expect(code, isNot(contains('{{')));
    final dir = await Directory.systemTemp.createTemp('mb_py_b7_');
    try {
      final f = File('${dir.path}/program.py')..writeAsStringSync(code);
      final r = await Process.run('python3', ['-m', 'py_compile', f.path]);
      expect(r.exitCode, 0, reason: '${r.stdout}\n${r.stderr}');
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test('numeric and GPIO dry run of batch 7 (not hardware)', () async {
    final code = generatePython(buildIR(project, reg, rpi));
    final dir = await Directory.systemTemp.createTemp('mb_py_b7run_');
    try {
      File('${dir.path}/program.py').writeAsStringSync(code);
      Directory('${dir.path}/RPi').createSync();
      File('${dir.path}/RPi/__init__.py').writeAsStringSync('');
      File('${dir.path}/RPi/GPIO.py').writeAsStringSync(fakeGpio);
      File('${dir.path}/driver.py').writeAsStringSync(driverPy);
      final r = await Process.run('python3', ['driver.py'], workingDirectory: dir.path);
      expect(r.exitCode, 0, reason: '${r.stdout}\n${r.stderr}');
      final out = r.stdout as String;
      expect(out, contains('FIR [0.5, 0.25, 0.125, 0.125, 0.0]'));
      expect(out, contains('IIR [1.0, 0.5, 0.25, 0.125, 0.0625]'));
      expect(out, contains('KAL [0, 0.9099]'));
      expect(out, contains('LIN [1.0, 1.0, 1.0]'));
      expect(out, contains('PRED [4.0, 5.0, 6.0]'));
      expect(out, contains('GZ [0.0]'));
      expect(out, contains('WS [2.0, 3.0, 4.0]'));
      expect(out, contains('FLT 1.0'));
      expect(out, contains('TF 1.0'));
      expect(out, contains("PWM ('duty', 18, 40)"));
      expect(out, contains("DIR ('output', 27, 1)"));
      expect(out, contains("DCD ('duty', 13, 60.0)"));
      expect(out, contains("SV ('duty', 22, 7.5)"));
      expect(out, contains("BZ [('start', 17, 50), ('stop', 17)]"));
      expect(out, contains('US -1.0'));
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
