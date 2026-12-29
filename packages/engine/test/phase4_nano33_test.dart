import 'dart:io';

import 'package:microblock_engine/microblock_engine.dart';
import 'package:test/test.dart';

BoardDef loadBoard(String id) =>
    BoardDef.fromJson(decodeObject(File('boards/$id.json').readAsStringSync()));

void main() {
  final n33 = loadBoard('nano_33_iot');

  group('Arduino Nano 33 IoT (SAMD21, core variant nano_33_iot)', () {
    test('3.3 V logic, 256 KB flash, 32 KB RAM, LED on D13', () {
      expect(n33.voltage, 3.3);
      expect(n33.flashBytes, 262144);
      expect(n33.ramBytes, 32768);
      expect(n33.ledPin, 13);
    });

    test('D0 to D13 digital, A0 to A7 analogue (codes 0 to 7)', () {
      for (var d = 0; d <= 13; d++) {
        expect(n33.findPin(PinKind.digital, d), isNotNull, reason: 'D$d');
      }
      for (var a = 0; a <= 7; a++) {
        expect(n33.findPin(PinKind.analogIn, a), isNotNull, reason: 'A$a');
      }
      expect(n33.findPin(PinKind.digital, 14), isNull);
    });

    test('PWM on D2 to D6, D9 to D12, A2, A3, A5 (not D7, D8, D13)', () {
      for (final d in [2, 3, 4, 5, 6, 9, 10, 11, 12]) {
        expect(n33.findPin(PinKind.pwm, d), isNotNull, reason: 'D$d PWM');
      }
      expect(n33.findPin(PinKind.pwm, 7), isNull, reason: 'D7 has no timer');
      expect(n33.findPin(PinKind.pwm, 8), isNull, reason: 'D8 has no timer');
      expect(n33.findPin(PinKind.pwm, 13), isNull, reason: 'D13 is SCK');
    });

    test('SAMD21: A0 is the only DAC pin, A4/A5 are I2C, D11 is MOSI, D12 MISO', () {
      expect(n33.findPin(PinKind.dac, 0), isNotNull);
      expect(n33.findPin(PinKind.i2c, 4), isNotNull, reason: 'SDA');
      expect(n33.findPin(PinKind.i2c, 5), isNotNull, reason: 'SCL');
      expect(n33.findPin(PinKind.spi, 11), isNotNull, reason: 'MOSI');
      expect(n33.findPin(PinKind.spi, 12), isNotNull, reason: 'MISO');
      expect(n33.findPin(PinKind.spi, 13), isNotNull, reason: 'SCK');
    });

    test('lm35 is excluded from this board (12-bit ADC, /1023 scaling)', () {
      final reg = BlockRegistry.fromDirectory(Directory('blocks'));
      expect(reg.get('lm35'), isNotNull);
      final excluded = reg.get('lm35')!;
      expect(excluded.supportsBoard('nano_33_iot'), isFalse,
          reason: 'lm35 scales by 1023 on a 12-bit ADC');
    });
  });
}
