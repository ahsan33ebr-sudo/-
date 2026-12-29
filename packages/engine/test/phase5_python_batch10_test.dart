import 'dart:io';

import 'package:microblock_engine/microblock_engine.dart';
import 'package:test/test.dart';

// Batch 10 of the Python target (Raspberry Pi): analog inputs through an external MCP3008 (spidev),
// LM35 / LDR / NTC conversions, MPU-6050 over I2C (smbus2), DHT11/DHT22 (adafruit_dht), NeoPixel
// (rpi_ws281x) and a projected-gradient MPC. All hardware libraries are fake modules written by the
// test. Expected values were computed independently in Python with the MCP3008 Vref of 3.3 V.
// Not hardware-tested.

Map<String, dynamic> nodeJ(String id, String block, [Map<String, dynamic>? params]) =>
    {'id': id, 'block': block, if (params != null) 'params': params};

Map<String, dynamic> wireJ(String fn, String fp, String tn, String tp) =>
    {'from': [fn, fp], 'to': [tn, tp]};

const String fakeSpidev = '''
CH = {0: 300, 1: 100, 2: 512, 3: 512}
class SpiDev:
    max_speed_hz = 0
    def open(self, bus, dev): pass
    def xfer2(self, cmd):
        ch = (cmd[1] >> 4) - 8
        raw = CH.get(ch, 0)
        return [0, (raw >> 8) & 3, raw & 0xFF]
''';

const String fakeSmbus = '''
class SMBus:
    def __init__(self, n): pass
    def write_byte_data(self, addr, reg, val): pass
    def read_i2c_block_data(self, addr, reg, n):
        vals = [16384, 0, -16384, 0, 6554, 0, 0]
        out = []
        for v in vals:
            v &= 0xFFFF
            out += [v >> 8, v & 0xFF]
        return out
''';

const String fakeDht = '''
class DHT22:
    def __init__(self, pin, use_pulseio=False): pass
    temperature = 23.5
    humidity = 40.2
class DHT11(DHT22):
    pass
''';

const String fakeBoard = '''
for _i in range(28):
    globals()["D%d" % _i] = _i
''';

const String fakeWs = '''
calls = []
class PixelStrip:
    def __init__(self, n, pin, freq, dma, invert, brightness):
        calls.append(("new", n, pin))
    def begin(self): calls.append(("begin",))
    def setPixelColor(self, i, c): calls.append(("px", i, c))
    def show(self): calls.append(("show",))
def Color(r, g, b):
    return (r, g, b)
''';

const String driverAnalogPy = '''
import time
import program
program.setup()
time.sleep(0.02)
for _ in range(3):
    program.loop()
    time.sleep(0.06)
print("AIN", program.ai1_value)
print("LM35", round(program.lm1_celsius, 4))
print("LDR", round(program.ldr1_lux, 4))
print("NTC", round(program.ntc1_celsius, 4))
''';

const String driverSensorsPy = '''
import time
import program
import rpi_ws281x
program.setup()
seq = {"k_r": 255, "k_g": 128, "k_b": 0}
for _ in range(3):
    for k, v in seq.items():
        setattr(program, k + "_value", v)
    program.loop()
    time.sleep(0.011)
print("DHT", program.dht1_temp, program.dht1_hum, program.dht1_ok)
print("NP", [c for c in rpi_ws281x.calls if c[0] == "px"][-1])
print("IMU", round(program.imu1_ax, 4), round(program.imu1_az, 4), round(program.imu1_gx, 4), program.imu1_ok)

# Closed loop: x0' = 0.9 x0 + 0.1 u, x1' = 0.5 x1; output y = x0; reference 0.
x0, x1 = 1.0, 0.0
first_u = None
for i in range(60):
    setattr(program, "kx0_value", x0)
    setattr(program, "kx1_value", x1)
    setattr(program, "kref_value", 0.0)
    program.loop()
    u = program.mpc1_out
    if first_u is None:
        first_u = u
    x0 = 0.9 * x0 + 0.1 * u
    x1 = 0.5 * x1
    time.sleep(0.011)
print("MPC_FIRST_NEG", first_u < 0)
print("MPC_FINAL_OK", abs(x0) < 0.05, abs(first_u) <= 10.0001)
''';

Project analogProject(String board) => Project.fromJson({
      'board': board,
      'lang': 'python',
      'nodes': [
        nodeJ('ai1', 'analog_in', {'pin': 0, 'reference': 'DEFAULT', 'average': 1, 'sample_time': 0.05}),
        nodeJ('lm1', 'lm35', {'pin': 1, 'reference': '5V', 'average': 1, 'sample_time': 0.05}),
        nodeJ('ldr1', 'ldr', {'pin': 2, 'reference': '5V', 'average': 1, 'sample_time': 0.05}),
        nodeJ('ntc1', 'ntc', {'pin': 3, 'reference': '5V', 'average': 1, 'sample_time': 0.05}),
      ],
      'wires': <Map<String, dynamic>>[],
    });

Project sensorProject(String board) => Project.fromJson({
      'board': board,
      'lang': 'python',
      'nodes': [
        nodeJ('k_r', 'constant', {'value': 0}),
        nodeJ('k_g', 'constant', {'value': 0}),
        nodeJ('k_b', 'constant', {'value': 0}),
        nodeJ('kx0', 'constant', {'value': 0}),
        nodeJ('kx1', 'constant', {'value': 0}),
        nodeJ('kref', 'constant', {'value': 0}),
        nodeJ('dht1', 'dht_sensor', {'pin': 4, 'type': 22, 'sample_time': 2}),
        nodeJ('np1', 'neopixel', {'pin': 18, 'count': 8, 'index': 0}),
        nodeJ('imu1', 'imu_mpu6050', {'addr': 104, 'accel_g': 2, 'gyro_dps': 500, 'sample_time': 0.01}),
        nodeJ('mpc1', 'mpc_1', {'horizon': 5, 'iters': 30, 'sample_time': 0.01}),
      ],
      'wires': [
        wireJ('k_r', 'value', 'np1', 'r'),
        wireJ('k_g', 'value', 'np1', 'g'),
        wireJ('k_b', 'value', 'np1', 'b'),
        wireJ('kx0', 'value', 'mpc1', 'x0'),
        wireJ('kx1', 'value', 'mpc1', 'x1'),
        wireJ('kref', 'value', 'mpc1', 'ref'),
      ],
    });

const String fakeLumaSerial = '''
class i2c:
    def __init__(self, bus=None, port=1, address=0x3C):
        self.port = port
        self.address = address
class gpio_cs_spi:
    def __init__(self, *args, **kwargs):
        self.kw = kwargs
''';

const String fakeOled = '''
class ssd1306:
    def __init__(self, serial, width=128, height=64, rotate=0, **kwargs):
        self.serial = serial
        self.width = width
        self.height = height
        self.frames = 0
    def display(self, image):
        self.frames += 1
''';

const String fakeLcd = '''
class st7735:
    def __init__(self, serial, width=160, height=128, rotate=0, **kwargs):
        self.serial = serial
        self.width = width
        self.height = height
        self.frames = 0
    def display(self, image):
        self.frames += 1
''';

const String fakePilImage = '''
class _Img:
    def __init__(self, mode, size):
        self.mode = mode
        self.size = size
def new(mode, size, color=0):
    return _Img(mode, size)
''';

const String fakePilDraw = '''
class Draw:
    def __init__(self, img):
        self.img = img
        self.texts = []
        self.rects = []
    def rectangle(self, box, fill=None):
        self.rects.append((box, fill))
    def text(self, pos, s, fill=None):
        self.texts.append((pos, s, fill))
''';

Map<String, String> fakeModules() => {
      'spidev.py': fakeSpidev,
      'smbus2.py': fakeSmbus,
      'adafruit_dht.py': fakeDht,
      'board.py': fakeBoard,
      'rpi_ws281x.py': fakeWs,
      'luma/__init__.py': '',
      'luma/core/__init__.py': '',
      'luma/core/interface/__init__.py': '',
      'luma/core/interface/serial.py': fakeLumaSerial,
      'luma/oled/__init__.py': '',
      'luma/oled/device.py': fakeOled,
      'luma/lcd/__init__.py': '',
      'luma/lcd/device.py': fakeLcd,
      'PIL/__init__.py': '',
      'PIL/Image.py': fakePilImage,
      'PIL/ImageDraw.py': fakePilDraw,
    };

Project oledProject() => Project.fromJson({
      'board': 'rpi4',
      'lang': 'python',
      'nodes': [
        nodeJ('koled', 'constant', {'value': 0}),
        nodeJ('oled1', 'oled_text', {'addr': 60, 'row': 1, 'col': 0, 'label': 'V: ', 'decimals': 2, 'sample_time': 0.2}),
        nodeJ('ktft', 'constant', {'value': 0}),
        nodeJ('tft1', 'tft_text', {'cs': 22, 'dc': 23, 'rst': 24, 'row': 0, 'col': 0, 'label': 'T=', 'decimals': 1, 'sample_time': 0.5}),
      ],
      'wires': [
        wireJ('koled', 'value', 'oled1', 'value'),
        wireJ('ktft', 'value', 'tft1', 'value'),
      ],
    });

const String driverDisplayPy = '''
import program
program.setup()
program.koled_value = 3.14159
program.ktft_value = 21.456
program.loop()
print("OLED", program.oled1_draw.texts[-1])
print("OLED_ADDR", program.oled1_dev.serial.address)
print("TFT", program.tft1_draw.texts[-1])
print("TFT_PINS", program.tft1_dev.serial.kw["gpio_DC"], program.tft1_dev.serial.kw["gpio_RST"], program.tft1_dev.serial.kw["gpio_CS"])
''';

Future<void> runDry(String code, String driver, List<String> expectLines) async {
  final dir = await Directory.systemTemp.createTemp('mb_py_b10_');
  try {
    File('${dir.path}/program.py').writeAsStringSync(code);
    for (final e in fakeModules().entries) {
      File('${dir.path}/${e.key}').createSync(recursive: true);
      File('${dir.path}/${e.key}').writeAsStringSync(e.value);
    }
    File('${dir.path}/driver.py').writeAsStringSync(driver);
    final r = await Process.run('python3', ['driver.py'], workingDirectory: dir.path);
    expect(r.exitCode, 0, reason: '${r.stdout}\n${r.stderr}');
    final out = r.stdout as String;
    for (final l in expectLines) {
      expect(out, contains(l));
    }
  } finally {
    await dir.delete(recursive: true);
  }
}

void main() {
  final reg = BlockRegistry.fromDirectory(Directory('blocks'));
  final rpi4 = BoardDef.fromJson(decodeObject(File('sbc_staging/rpi4.json').readAsStringSync()));
  final rpi5 = BoardDef.fromJson(decodeObject(File('sbc_staging/rpi5.json').readAsStringSync()));
  final rpi4m = BoardDef.fromJson(decodeObject(File('sbc_staging/rpi4_mcp3008.json').readAsStringSync()));
  final rpi5m = BoardDef.fromJson(decodeObject(File('sbc_staging/rpi5_mcp3008.json').readAsStringSync()));

  test('batch-10 projects validate for Python on every board', () {
    for (final pair in [
      [analogProject('rpi4_mcp3008'), rpi4m],
      [analogProject('rpi5_mcp3008'), rpi5m],
      [sensorProject('rpi4'), rpi4],
      [sensorProject('rpi5'), rpi5],
    ]) {
      final r = validate(pair[0] as Project, reg, pair[1] as BoardDef);
      expect(r.errors, isEmpty, reason: r.diagnostics.join('\n'));
    }
  });

  test('an analog block is refused on the plain Pi (no ADC) and accepted with the MCP3008', () {
    final bad = validate(analogProject('rpi4'), reg, rpi4);
    expect(bad.errors.where((d) => d.code == 'pin_invalid' || d.code == 'param_invalid' || d.code == 'param_range'),
        isNotEmpty, reason: bad.diagnostics.join('\n'));
    final good = validate(analogProject('rpi4_mcp3008'), reg, rpi4m);
    expect(good.errors, isEmpty, reason: good.diagnostics.join('\n'));
  });

  test('generated analog and sensor code compiles without unresolved placeholders', () async {
    for (final p in [
      [analogProject('rpi4_mcp3008'), rpi4m],
      [sensorProject('rpi4'), rpi4],
    ]) {
      final code = generatePython(buildIR(p[0] as Project, reg, p[1] as BoardDef));
      expect(code, isNot(contains('{{')));
      final dir = await Directory.systemTemp.createTemp('mb_py_b10c_');
      try {
        final f = File('${dir.path}/program.py')..writeAsStringSync(code);
        final r = await Process.run('python3', ['-m', 'py_compile', f.path]);
        expect(r.exitCode, 0, reason: '${r.stdout}\n${r.stderr}');
      } finally {
        await dir.delete(recursive: true);
      }
    }
  });

  test('MCP3008 channels, LM35, LDR and NTC dry run (not hardware)', () async {
    final code = generatePython(buildIR(analogProject('rpi4_mcp3008'), reg, rpi4m));
    await runDry(code, driverAnalogPy, [
      'AIN 300',
      'LM35 32.2581',
      'LDR 99.3838',
      'NTC 24.956',
    ]);
  });

  test('DHT, NeoPixel, MPU-6050 and MPC dry run (not hardware)', () async {
    final code = generatePython(buildIR(sensorProject('rpi4'), reg, rpi4));
    await runDry(code, driverSensorsPy, [
      'DHT 23.5 40.2 True',
      "NP ('px', 0, (255, 128, 0))",
      'IMU 1.0 -1.0 100.0061 True',
      'MPC_FIRST_NEG True',
      'MPC_FINAL_OK True True',
    ]);
  });

  test('OLED and TFT text blocks validate and generate Python (not hardware)', () async {
    final oled = validate(oledProject(), reg, rpi4);
    expect(oled.errors, isEmpty, reason: oled.diagnostics.join('\n'));
    final code = generatePython(buildIR(oledProject(), reg, rpi4));
    expect(code, isNot(contains('{{')));
    await runDry(code, driverDisplayPy, [
      "OLED ((0, 8), 'V: 3.14', 1)",
      'OLED_ADDR 60',
      "TFT ((0, 0), 'T=21.5', (255, 255, 255))",
      'TFT_PINS 23 24 22',
    ]);
  });

  test('a Python project warns when a block pin sits on an SPI bus pin (tft default 8/9/10)', () {
    final p = Project.fromJson({
      'board': 'rpi4',
      'lang': 'python',
      'nodes': [
        nodeJ('ktft', 'constant', {'value': 0}),
        nodeJ('tft1', 'tft_text', {'cs': 10, 'dc': 9, 'rst': 8, 'row': 0, 'col': 0, 'label': 'T=', 'decimals': 1, 'sample_time': 0.5}),
      ],
      'wires': [wireJ('ktft', 'value', 'tft1', 'value')],
    });
    final r = validate(p, reg, rpi4);
    expect(r.errors, isEmpty, reason: r.diagnostics.join('\n'));
    expect(r.warnings.where((d) => d.code == 'spi_pin').length, 3, reason: r.diagnostics.join('\n'));
    final ok = validate(oledProject(), reg, rpi4);
    expect(ok.warnings.where((d) => d.code == 'spi_pin'), isEmpty);
  });
}
