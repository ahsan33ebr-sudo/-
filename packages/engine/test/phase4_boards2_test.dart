import 'dart:io';

import 'package:microblock_engine/microblock_engine.dart';
import 'package:test/test.dart';

BoardDef loadBoard(String id) =>
    BoardDef.fromJson(decodeObject(File('boards/$id.json').readAsStringSync()));

Project blink(String board, int pin) => Project.fromJson({
      'board': board,
      'lang': 'cpp',
      'nodes': [
        {'id': 'b', 'block': 'blink', 'params': {'pin': pin}}
      ],
      'wires': <Map<String, dynamic>>[],
    });

void main() {
  final reg = BlockRegistry.fromDirectory(Directory('blocks'));
  final esp = loadBoard('esp32_devkit_v1');
  final nuc = loadBoard('nucleo_f401re');

  group('ESP32 DevKit V1 (WROOM-32, datasheet and core pin map)', () {
    test('26 usable GPIOs, no flash pins 6 to 11', () {
      expect(esp.pins.length, 26);
      for (final g in [6, 7, 8, 9, 10, 11]) {
        expect(esp.findPin(PinKind.digital, g), isNull, reason: 'GPIO$g is the flash bus');
      }
    });

    test('GPIO34 to GPIO39 are input only: no digital output and no PWM', () {
      for (final g in [34, 35, 36, 39]) {
        expect(esp.findPin(PinKind.digital, g), isNull, reason: 'GPIO$g');
        expect(esp.findPin(PinKind.pwm, g), isNull, reason: 'GPIO$g');
        expect(esp.findPin(PinKind.analogIn, g), isNotNull, reason: 'GPIO$g');
      }
    });

    test('default I2C, SPI and UART pins match the core variant and HardwareSerial', () {
      expect(esp.findPin(PinKind.i2c, 21)?.name, 'GPIO21'); // SDA
      expect(esp.findPin(PinKind.i2c, 22)?.name, 'GPIO22'); // SCL
      expect(esp.findPin(PinKind.spi, 23), isNotNull); // MOSI
      expect(esp.findPin(PinKind.spi, 19), isNotNull); // MISO
      expect(esp.findPin(PinKind.spi, 18), isNotNull); // SCK
      expect(esp.findPin(PinKind.spi, 5), isNotNull); // SS
      expect(esp.findPin(PinKind.uart, 1), isNotNull); // UART0 TX
      expect(esp.findPin(PinKind.uart, 3), isNotNull); // UART0 RX
      expect(esp.findPin(PinKind.uart, 25), isNotNull); // UART2 TX default
      expect(esp.findPin(PinKind.uart, 4), isNotNull); // UART2 RX default
    });

    test('DAC pins are 25 and 26; ADC1 pins are analogue inputs', () {
      expect(esp.findPin(PinKind.dac, 25), isNotNull);
      expect(esp.findPin(PinKind.dac, 26), isNotNull);
      for (final g in [32, 33, 34, 35, 36, 39]) {
        expect(esp.findPin(PinKind.analogIn, g), isNotNull, reason: 'GPIO$g');
      }
    });

    test('blink on the LED pin GPIO2 validates; blink on GPIO34 is rejected', () {
      expect(validate(blink('esp32_devkit_v1', 2), reg, esp).ok, true);
      final r = validate(blink('esp32_devkit_v1', 34), reg, esp);
      expect(r.ok, false);
      expect(r.errors.map((d) => d.code), contains('pin_invalid'));
    });

    test('memory limits from the core: 1310720 B program, 327680 B data', () {
      expect(esp.flashBytes, 1310720);
      expect(esp.ramBytes, 327680);
    });
  });

  group('STM32 Nucleo-64 F401RE (core variant and PeripheralPins.c)', () {
    test('D0 to D51 are digital pins; D18 is not connected', () {
      expect(nuc.findPin(PinKind.digital, 13)?.name, 'D13'); // PA_5, LED
      expect(nuc.findPin(PinKind.digital, 51), isNotNull);
      expect(nuc.findPin(PinKind.digital, 18), isNull);
      expect(nuc.findPin(PinKind.digital, 52), isNull);
    });

    test('LED pin 13 and PWM on the timer pins from the core table', () {
      expect(nuc.ledPin, 13);
      expect(nuc.findPin(PinKind.pwm, 13), isNotNull); // PA_5 TIM2_CH1
      expect(nuc.findPin(PinKind.pwm, 9), isNotNull); // PC_7 TIM3_CH2
      expect(nuc.findPin(PinKind.pwm, 22), isNotNull); // PB_7 is TIM4_CH2 in the core table
      expect(nuc.findPin(PinKind.pwm, 16), isNull); // PC_10 has no timer channel in the core table
    });

    test('analogue pins A0 to A15 use the core codes 0xC0 + n', () {
      expect(nuc.findPin(PinKind.analogIn, 0xC0)?.name, 'A0');
      expect(nuc.findPin(PinKind.analogIn, 0xC0 + 15)?.name, 'A15');
      expect(nuc.findPin(PinKind.analogIn, 0), isNull);
    });

    test('blink on D13 validates; a non-existent D52 is rejected', () {
      expect(validate(blink('nucleo_f401re', 13), reg, nuc).ok, true);
      expect(validate(blink('nucleo_f401re', 52), reg, nuc).ok, false);
    });

    test('memory limits from the core: 524288 B program, 98304 B data', () {
      expect(nuc.flashBytes, 524288);
      expect(nuc.ramBytes, 98304);
    });
  });
}
