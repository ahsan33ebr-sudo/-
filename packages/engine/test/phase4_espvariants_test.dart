import 'dart:io';

import 'package:microblock_engine/microblock_engine.dart';
import 'package:test/test.dart';

BoardDef loadBoard(String id) =>
    BoardDef.fromJson(decodeObject(File('boards/$id.json').readAsStringSync()));

void main() {
  test('ESP32-S2: flash 26-32, USB 19/20, unbonded 22-25 and input-only 46 are not digital outputs', () {
    final b = loadBoard('esp32s2_devkit');
    for (final g in [19, 20, 22, 23, 24, 25, 26, 32, 46]) {
      expect(b.findPin(PinKind.digital, g), isNull, reason: 'GPIO$g');
    }
    expect(b.findPin(PinKind.dac, 17), isNotNull);
    expect(b.findPin(PinKind.dac, 18), isNotNull);
    expect(b.findPin(PinKind.analogIn, 1), isNotNull);
    expect(b.findPin(PinKind.spi, 35), isNotNull, reason: 'MOSI');
    expect(b.findPin(PinKind.uart, 43), isNotNull, reason: 'TX0');
  });

  test('ESP32-S3: flash 26-32 excluded, GPIO 33-48 usable, no DAC', () {
    final b = loadBoard('esp32s3_devkit');
    for (final g in [19, 20, 26, 32]) {
      expect(b.findPin(PinKind.digital, g), isNull, reason: 'GPIO$g');
    }
    expect(b.findPin(PinKind.digital, 48), isNotNull);
    expect(b.findPin(PinKind.digital, 33), isNotNull);
    expect(b.findPin(PinKind.dac, 17), isNull);
    expect(b.findPin(PinKind.i2c, 8), isNotNull, reason: 'SDA');
    expect(b.findPin(PinKind.i2c, 9), isNotNull, reason: 'SCL');
  });

  test('ESP32-C3: GPIO 0-11 and 20-21 only (flash 12-17, USB 18/19)', () {
    final b = loadBoard('esp32c3_devkit');
    for (final g in [12, 15, 17, 18, 19]) {
      expect(b.findPin(PinKind.digital, g), isNull, reason: 'GPIO$g');
    }
    expect(b.findPin(PinKind.digital, 0), isNotNull);
    expect(b.findPin(PinKind.digital, 21), isNotNull);
    expect(b.findPin(PinKind.analogIn, 4), isNotNull);
    expect(b.findPin(PinKind.analogIn, 5), isNull, reason: 'ADC channels 0-4 only');
  });

  test('ESP32-C6: flash 24-30 excluded, USB 12/13 excluded, GPIO 23 and I2C 22 usable', () {
    final b = loadBoard('esp32c6_devkit');
    for (final g in [12, 13, 24, 30]) {
      expect(b.findPin(PinKind.digital, g), isNull, reason: 'GPIO$g');
    }
    expect(b.findPin(PinKind.digital, 23), isNotNull);
    expect(b.findPin(PinKind.i2c, 22), isNotNull);
  });

  test('ESP32-H2: USB 26/27 excluded, 0-25 usable, 3.3 V, RAM 256 KB', () {
    final b = loadBoard('esp32h2_devkit');
    expect(b.findPin(PinKind.digital, 26), isNull);
    expect(b.findPin(PinKind.digital, 27), isNull);
    expect(b.findPin(PinKind.digital, 25), isNotNull);
    expect(b.voltage, 3.3);
    expect(b.ramBytes, 262144);
  });

  test('every Espressif variant package is validated by the remap engine (all 5 load)', () {
    for (final id in ['esp32s2_devkit', 'esp32s3_devkit', 'esp32c3_devkit', 'esp32c6_devkit', 'esp32h2_devkit']) {
      final b = loadBoard(id);
      expect(b.family, 'espressif', reason: id);
      expect(b.pins, isNotEmpty, reason: id);
    }
  });
}
