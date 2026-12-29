import 'dart:io';

import 'package:microblock_engine/microblock_engine.dart';
import 'package:test/test.dart';

// Batch 9 of the Python target (Raspberry Pi, RPi.GPIO): stepper (8-phase), solenoid PWM, wave
// generator, seven-segment, RGB LED, melody buzzer, HD44780 LCD (4-bit) and ESC servo.
// Values are checked against a fake RPi.GPIO module (outputs, PWM duty, note frequencies and
// LCD characters). Timing margins are at least 60 ms per check. Not hardware.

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
inputs = {7: 0}
def input(pin): return inputs.get(pin, 0)
def cleanup(): calls.append(("cleanup",))
class PWM:
    def __init__(self, pin, freq):
        self.pin = pin
        calls.append(("pwm_new", pin, freq))
    def start(self, d): calls.append(("start", self.pin, d))
    def ChangeDutyCycle(self, d): calls.append(("duty", self.pin, d))
    def ChangeFrequency(self, f): calls.append(("freq", self.pin, f))
    def stop(self): calls.append(("stop", self.pin))
''';

const String driverPy = '''
import time
import program
from RPi import GPIO

program.setup()

# Record every character the LCD writes as data (the LCD driver calls lcd1_cmd for each one).
lcd_chars = []
_orig_cmd = program.lcd1_cmd
def _rec_cmd(c, data):
    if data:
        lcd_chars.append(chr(c))
program.lcd1_cmd = _rec_cmd

N = 150
seq = {
    'k_tg': [3],
    'k_sev': [7],
    'k_r': [255],
    'k_g': [0],
    'k_b': [100],
    'k_lcd': [3.14159],
    'k_th': [0.5],
    'k_wave': [0],
}
din7 = [1] * 31 + [0] * 119
names = ["st1_pos", "sol1_duty", "sol1_tripped", "wv1_out", "wv2_out", "bz1_playing", "esc1_pulse_us", "esc1_armed"]
hist = {nm: [] for nm in names}
for i in range(N):
    for k, s in seq.items():
        setattr(program, k + '_value', s[min(i, len(s) - 1)])
    GPIO.inputs[7] = din7[min(i, len(din7) - 1)]
    program.loop()
    for nm in names:
        hist[nm].append(getattr(program, nm))
    time.sleep(0.011)

def last_out(pin):
    return [c for c in GPIO.calls if c[0] == "output" and c[1] == pin][-1]

def last_duty(pin):
    return [c for c in GPIO.calls if c[0] == "duty" and c[1] == pin][-1]

print("STEP", [hist["st1_pos"][i] for i in (0, 1, 2, 3, 4)])
print("PHASE", [last_out(p)[2] for p in (8, 9, 10, 11)])
print("SOL", round(hist["sol1_duty"][1], 2), round(hist["sol1_duty"][29], 2), round(hist["sol1_duty"][34], 2))
print("WAVE", all(-1.0001 <= v <= 1.0001 for v in hist["wv1_out"]), all(-1.0001 <= v <= 1.0001 for v in hist["wv2_out"]))
print("SEG", [last_out(p)[2] for p in (15, 16, 17, 20, 21, 22, 23)])
print("RGB", last_duty(24)[2], last_duty(25)[2], round(last_duty(26)[2], 4))
print("MELODY", [c[2] for c in GPIO.calls if c[0] == "freq" and c[1] == 19])
print("PLAYING", hist["bz1_playing"][5], hist["bz1_playing"][120])
print("LCD", repr("".join(lcd_chars[-16:])))
print("ESC", hist["esc1_armed"][20], hist["esc1_pulse_us"][20], hist["esc1_armed"][40], hist["esc1_pulse_us"][40])
print("ESC_DUTY", last_duty(18)[2])
''';

void main() {
  final reg = BlockRegistry.fromDirectory(Directory('blocks'));
  final rpi = BoardDef.fromJson(decodeObject(File('sbc_staging/rpi4.json').readAsStringSync()));

  final project = Project.fromJson({
    'board': 'rpi4',
    'lang': 'python',
    'nodes': [
      nodeJ('din7', 'digital_in', {'pin': 7}),
      nodeJ('k_tg', 'constant', {'value': 0}),
      nodeJ('st1', 'stepper', {'in1': 8, 'in2': 9, 'in3': 10, 'in4': 11}),
      nodeJ('sol1', 'solenoid_pwm', {'drv_pin': 12}),
      nodeJ('wv1', 'wave_gen', {'shape': 'sine', 'frequency': 0.5, 'amplitude': 1, 'offset': 0}),
      nodeJ('wv2', 'wave_gen', {'shape': 'noise', 'frequency': 2, 'amplitude': 1, 'offset': 0}),
      nodeJ('k_sev', 'constant', {'value': 0}),
      nodeJ('sg1', 'seven_seg', {'seg_a': 15, 'seg_b': 16, 'seg_c': 17, 'seg_d': 20, 'seg_e': 21, 'seg_f': 22, 'seg_g': 23}),
      nodeJ('k_r', 'constant', {'value': 0}),
      nodeJ('k_g', 'constant', {'value': 0}),
      nodeJ('k_b', 'constant', {'value': 0}),
      nodeJ('rgb1', 'rgb_led', {'r_pin': 24, 'g_pin': 25, 'b_pin': 26}),
      nodeJ('bz1', 'buzzer_melody', {'pin': 19}),
      nodeJ('k_lcd', 'constant', {'value': 0}),
      nodeJ('lcd1', 'lcd_num', {'rs': 2, 'en': 3, 'd4': 4, 'd5': 5, 'd6': 6, 'd7': 13, 'decimals': 2, 'label': 'V: '}),
      nodeJ('k_th', 'constant', {'value': 0}),
      nodeJ('esc1', 'esc_servo', {'pin': 18, 'arm_ms': 100}),
    ],
    'wires': [
      wireJ('din7', 'value', 'sol1', 'on'),
      wireJ('din7', 'value', 'bz1', 'play'),
      wireJ('din7', 'value', 'esc1', 'enable'),
      wireJ('k_tg', 'value', 'st1', 'target'),
      wireJ('k_sev', 'value', 'sg1', 'digit'),
      wireJ('k_r', 'value', 'rgb1', 'r'),
      wireJ('k_g', 'value', 'rgb1', 'g'),
      wireJ('k_b', 'value', 'rgb1', 'b'),
      wireJ('k_lcd', 'value', 'lcd1', 'value'),
      wireJ('k_th', 'value', 'esc1', 'throttle'),
    ],
  });

  test('batch-9 project validates for Python', () {
    final r = validate(project, reg, rpi);
    expect(r.errors, isEmpty, reason: r.diagnostics.join('\n'));
  });

  test('generated code compiles and has no unresolved placeholders', () async {
    final code = generatePython(buildIR(project, reg, rpi));
    expect(code, isNot(contains('{{')));
    final dir = await Directory.systemTemp.createTemp('mb_py_b9_');
    try {
      final f = File('${dir.path}/program.py')..writeAsStringSync(code);
      final r = await Process.run('python3', ['-m', 'py_compile', f.path]);
      expect(r.exitCode, 0, reason: '${r.stdout}\n${r.stderr}');
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test('GPIO and timing dry run of batch 9 (not hardware)', () async {
    final code = generatePython(buildIR(project, reg, rpi));
    final dir = await Directory.systemTemp.createTemp('mb_py_b9run_');
    try {
      File('${dir.path}/program.py').writeAsStringSync(code);
      Directory('${dir.path}/RPi').createSync();
      File('${dir.path}/RPi/__init__.py').writeAsStringSync('');
      File('${dir.path}/RPi/GPIO.py').writeAsStringSync(fakeGpio);
      File('${dir.path}/driver.py').writeAsStringSync(driverPy);
      final r = await Process.run('python3', ['driver.py'], workingDirectory: dir.path);
      expect(r.exitCode, 0, reason: '${r.stdout}\n${r.stderr}');
      final out = r.stdout as String;
      expect(out, contains('STEP [1.0, 2.0, 3.0, 3.0, 3.0]'));
      // Phase 3 of the 8-phase sequence is [0, 1, 1, 0].
      expect(out, contains('PHASE [0, 1, 1, 0]'));
      // Pull-in is full duty for 200 ms, then the hold duty 0.1 A * 48 ohm / 12 V = 0.4.
      expect(out, contains('SOL 1.0 0.4 0.0'));
      expect(out, contains('WAVE True True'));
      // Digit 7 = 0x07: segments a, b and c on, the rest off.
      expect(out, contains('SEG [1, 1, 1, 0, 0, 0, 0]'));
      // 255 -> 100 %, 0 -> 0 %, 100 -> 100 * 100 / 255 = 39.2157 %.
      expect(out, contains("RGB 100.0 0.0 39.2157"));
      // C4 E5 G5 C6 in order; the note stops after the last one (no repeat).
      expect(out, contains('MELODY [523.0, 659.0, 784.0, 1047.0]'));
      expect(out, contains('PLAYING True False'));
      expect(out, contains("LCD 'V: 3.14         '"));
      // Armed after arm_ms = 100 ms while enabled; pulse 1000 + 0.5 * 1000 = 1500 us.
      expect(out, contains('ESC True 1500.0 False 1000.0'));
      expect(out, contains('ESC_DUTY 5.0'));
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
