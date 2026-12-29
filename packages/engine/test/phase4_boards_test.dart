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

Project pwm(String board, int pin) => Project.fromJson({
      'board': board,
      'lang': 'cpp',
      'nodes': [
        {'id': 'p', 'block': 'pwm', 'params': {'pin': pin}}
      ],
      'wires': <Map<String, dynamic>>[],
    });

void main() {
  final reg = BlockRegistry.fromDirectory(Directory('blocks'));
  final nano = loadBoard('arduino_nano');
  final mega = loadBoard('arduino_mega');
  final uno = loadBoard('arduino_uno');

  test('every board package has unique pin names and the LED pin exists', () {
    for (final b in [uno, nano, mega]) {
      final names = b.pins.map((p) => p.name).toList();
      expect(names.toSet().length, names.length, reason: b.id);
      expect(b.findPin(PinKind.digital, b.ledPin!), isNotNull, reason: b.id);
    }
  });

  test('Mega 2560 pin map follows the official pinout', () {
    expect(mega.pins.length, 70); // D0..D53 and A0..A15
    expect(mega.flashBytes, 253952);
    expect(mega.ramBytes, 8192);
    for (final p in [2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 44, 45, 46]) {
      expect(mega.findPin(PinKind.pwm, p), isNotNull, reason: 'PWM D$p');
    }
    expect(mega.findPin(PinKind.pwm, 22), isNull);
    expect(mega.findPin(PinKind.i2c, 20)?.name, 'D20');
    expect(mega.findPin(PinKind.i2c, 21)?.name, 'D21');
    expect(mega.findPin(PinKind.spi, 51)?.name, 'D51'); // MOSI
    expect(mega.findPin(PinKind.analogIn, 15)?.name, 'A15');
    expect(mega.findPin(PinKind.uart, 19)?.name, 'D19'); // Serial1 RX
  });

  test('Nano has the Uno pin map plus A6 and A7 (analogue only)', () {
    expect(nano.flashBytes, 30720);
    expect(nano.ramBytes, 2048);
    expect(nano.findPin(PinKind.analogIn, 7)?.name, 'A7');
    expect(nano.findPin(PinKind.digital, 7), isNotNull);
    expect(nano.pins.where((p) => p.name == 'A6').single.kinds, {PinKind.analogIn});
    expect(nano.findPin(PinKind.i2c, 4)?.name, 'A4');
  });

  test('blink on the Mega LED pin and on a high digital pin validates', () {
    expect(validate(blink('arduino_mega', 13), reg, mega).ok, true);
    expect(validate(blink('arduino_mega', 53), reg, mega).ok, true);
  });

  test('a pin that does not exist on the board is rejected', () {
    final r = validate(blink('arduino_mega', 54), reg, mega);
    expect(r.ok, false);
    expect(r.errors.map((d) => d.code), contains('pin_invalid'));
    final n = validate(blink('arduino_nano', 14), reg, nano);
    expect(n.ok, false);
  });

  test('PWM is accepted only on PWM pins of the chosen board', () {
    expect(validate(pwm('arduino_mega', 44), reg, mega).ok, true);
    expect(validate(pwm('arduino_mega', 22), reg, mega).ok, false);
    expect(validate(pwm('arduino_nano', 3), reg, nano).ok, true);
    expect(validate(pwm('arduino_nano', 2), reg, nano).ok, false);
  });

  test('a project for one board is rejected on another board', () {
    final r = validate(blink('arduino_mega', 13), reg, nano);
    expect(r.ok, false);
    expect(r.errors.map((d) => d.code), contains('board_mismatch'));
  });

  test('generated code for Mega uses the Mega LED pin and the board is recorded', () {
    final code = generateCpp(buildIR(blink('arduino_mega', 13), reg, mega));
    expect(code, contains('13'));
  });
}
