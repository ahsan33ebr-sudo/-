import 'dart:io';

import 'package:microblock_engine/microblock_engine.dart';
import 'package:test/test.dart';

BoardDef loadBoard(String id) =>
    BoardDef.fromJson(decodeObject(File('boards/$id.json').readAsStringSync()));

void main() {
  for (final id in ['rpipico', 'rpipico2']) {
    test('$id: GPIO 0-22, LED GP25 and 26-28 usable; 23, 24 and 29 absent', () {
      final b = loadBoard(id);
      for (final g in [23, 24, 29]) {
        expect(b.findPin(PinKind.digital, g), isNull, reason: 'GP$g');
      }
      expect(b.findPin(PinKind.digital, 25), isNotNull, reason: 'GP25 is the LED');
      expect(b.findPin(PinKind.digital, 0), isNotNull);
      expect(b.findPin(PinKind.digital, 22), isNotNull);
      expect(b.findPin(PinKind.digital, 26), isNotNull);
      expect(b.findPin(PinKind.digital, 28), isNotNull);
      expect(b.ledPin, 25);
      expect(b.voltage, 3.3);
    });

    test('$id: A0-A2 are GP26-GP28 and analog-capable; no A3', () {
      final b = loadBoard(id);
      for (final g in [26, 27, 28]) {
        expect(b.findPin(PinKind.analogIn, g), isNotNull, reason: 'GP$g');
      }
      expect(b.findPin(PinKind.analogIn, 25), isNull);
      expect(b.findPin(PinKind.analogIn, 4), isNull);
    });

    test('$id: default buses from the core header', () {
      final b = loadBoard(id);
      expect(b.findPin(PinKind.i2c, 4), isNotNull, reason: 'I2C0 SDA');
      expect(b.findPin(PinKind.i2c, 5), isNotNull, reason: 'I2C0 SCL');
      expect(b.findPin(PinKind.i2c, 26), isNotNull, reason: 'I2C1 SDA');
      expect(b.findPin(PinKind.spi, 19), isNotNull, reason: 'SPI0 MOSI');
      expect(b.findPin(PinKind.spi, 15), isNotNull, reason: 'SPI1 MOSI');
      expect(b.findPin(PinKind.uart, 0), isNotNull, reason: 'UART0 TX');
      expect(b.findPin(PinKind.uart, 9), isNotNull, reason: 'UART1 RX');
    });
  }

  test('RP2040 limits: 264 KiB RAM, 2 MB program default', () {
    final b = loadBoard('rpipico');
    expect(b.ramBytes, 270336);
    expect(b.flashBytes, 2093056);
    expect(b.fqbn, 'rp2040:rp2040:rpipico');
  });

  test('RP2350 limits: 520 KiB RAM, 4 MB program default', () {
    final b = loadBoard('rpipico2');
    expect(b.ramBytes, 532480);
    expect(b.flashBytes, 4186112);
    expect(b.fqbn, 'rp2040:rp2040:rpipico2');
  });

  test('both boards are UF2, not phone-uploadable, and give a non-empty phone note', () {
    for (final id in ['rpipico', 'rpipico2']) {
      final b = loadBoard(id);
      expect(b.uploadMethod, 'uf2');
      expect(b.phoneUploadable, isFalse);
      expect(b.phoneNoteEn, isNotEmpty);
      expect(b.phoneNoteFa, isNotEmpty);
    }
  });
}
