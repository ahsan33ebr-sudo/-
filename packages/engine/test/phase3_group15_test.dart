import 'dart:io';
import 'dart:math' as math;

import 'package:microblock_engine/microblock_engine.dart';
import 'package:test/test.dart';

BlockRegistry loadRegistry() => BlockRegistry.fromDirectory(Directory('blocks'));
BoardDef loadUno() => BoardDef.fromJson(decodeObject(File('boards/arduino_uno.json').readAsStringSync()));

Project mk(List<Map<String, dynamic>> nodes, [List<Map<String, dynamic>> wires = const []]) => Project.fromJson({
      'board': 'arduino_uno',
      'lang': 'cpp',
      'nodes': nodes,
      'wires': wires,
    });

Map<String, dynamic> n(String id, String block, [Map<String, dynamic>? params]) =>
    {'id': id, 'block': block, if (params != null) 'params': params};

Map<String, dynamic> w(String fn, String fp, String tn, String tp) =>
    {'from': [fn, fp], 'to': [tn, tp]};


void main() {
  final reg = loadRegistry();
  final uno = loadUno();

  Simulator sim(Project p, {SimInputs? inputs}) => Simulator.create(p, reg, uno, inputs: inputs);

  group('RGB LED', () {
    test('red 255 gives 100 percent on pin 3; green and blue default to 0', () {
      final inputs = SimInputs(analog: {0: 255});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('led', 'rgb_led', {'r_pin': 3, 'g_pin': 5, 'b_pin': 6}),
      ], [w('a', 'value', 'led', 'r')]);
      final s = sim(p, inputs: inputs);
      s.run(10);
      expect(s.pwmDuty[3], closeTo(100.0, 1e-9));
      expect(s.pwmDuty[5], closeTo(0.0, 1e-9));
      expect(s.pwmDuty[6], closeTo(0.0, 1e-9));
    });

    test('values above 255 are clamped', () {
      final p = mk([n('led', 'rgb_led', {'r_pin': 3, 'g_pin': 5, 'b_pin': 6, 'r_default': 400, 'g_default': 0, 'b_default': 0})]);
      final s = sim(p);
      s.run(10);
      expect(s.pwmDuty[3], closeTo(100.0, 1e-9));
    });

    test('generated code calls analogWrite on the three pins', () {
      final code = generateCpp(buildIR(mk([n('led', 'rgb_led', {'r_pin': 3, 'g_pin': 5, 'b_pin': 6})]), reg, uno));
      expect(code, contains('analogWrite(3,'));
      expect(code, contains('analogWrite(5,'));
      expect(code, contains('analogWrite(6,'));
    });
  });

  group('buzzer', () {
    test('on gives a tone at the set frequency; off stops it', () {
      final inputs = SimInputs(digital: {2: true});
      final p = mk([
        n('din', 'digital_in', {'pin': 2, 'pull': 'none'}),
        n('bz', 'buzzer', {'pin': 8, 'frequency': 1000}),
      ], [w('din', 'value', 'bz', 'on')]);
      final s = sim(p, inputs: inputs);
      s.run(10);
      expect(s.toneHz[8], 1000.0);
      inputs.digital[2] = false;
      s.run(10);
      expect(s.toneHz[8], 0.0);
    });

    test('generated code uses tone() and noTone() and not a library', () {
      final code = generateCpp(buildIR(mk([n('bz', 'buzzer', {'pin': 8, 'frequency': 1000})]), reg, uno));
      expect(code, contains('tone(8, 1000);'));
      expect(code, contains('noTone(8);'));
    });
  });

  group('seven-segment display', () {
    List<bool> segs(Simulator s) => ['a', 'b', 'c', 'd', 'e', 'f', 'g'].asMap().entries.map((e) {
          final pin = [2, 3, 4, 5, 6, 7, 8][e.key];
          return s.pinLevels[pin] ?? false;
        }).toList();

    test('digit 8 lights all seven segments', () {
      final inputs = SimInputs(analog: {0: 8});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('sg', 'seven_seg'),
      ], [w('a', 'value', 'sg', 'digit')]);
      final s = sim(p, inputs: inputs);
      s.run(10);
      expect(segs(s), everyElement(isTrue));
    });

    test('digit 1 lights only segments b and c', () {
      final inputs = SimInputs(analog: {0: 1});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('sg', 'seven_seg'),
      ], [w('a', 'value', 'sg', 'digit')]);
      final s = sim(p, inputs: inputs);
      s.run(10);
      expect(segs(s), [false, true, true, false, false, false, false]);
    });

    test('digit out of range turns all segments off', () {
      final p = mk([n('sg', 'seven_seg', {'digit_default': 12})]);
      final s = sim(p);
      s.run(10);
      expect(segs(s), everyElement(isFalse));
    });

    test('generated code has the ten-digit table', () {
      final code = generateCpp(buildIR(mk([n('sg', 'seven_seg')]), reg, uno));
      expect(code, contains('0x3F, 0x06, 0x5B'));
    });
  });

  group('stepper motor', () {
    test('moves one half-step per sample towards the target and stops there', () {
      final inputs = SimInputs(analog: {0: 3});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('st', 'stepper', {'in1': 8, 'in2': 9, 'in3': 10, 'in4': 11}),
      ], [w('a', 'value', 'st', 'target')]);
      final s = sim(p, inputs: inputs);
      for (var i = 0; i < 2; i++) {
        s.run(10);
      }
      expect(s.valueOf('st', 'pos') as double, 2.0);
      for (var i = 0; i < 10; i++) {
        s.run(10);
      }
      expect(s.valueOf('st', 'pos') as double, 3.0); // stops at the target
    });

    test('first half-step energises IN1 and IN2 (phase 1)', () {
      final inputs = SimInputs(analog: {0: 1});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('st', 'stepper', {'in1': 8, 'in2': 9, 'in3': 10, 'in4': 11}),
      ], [w('a', 'value', 'st', 'target')]);
      final s = sim(p, inputs: inputs);
      s.run(10);
      expect([s.pinLevels[8], s.pinLevels[9], s.pinLevels[10], s.pinLevels[11]], [true, true, false, false]);
    });

    test('a negative target runs the phase sequence backwards', () {
      final p = mk([n('st', 'stepper', {'target_default': -2})]);
      final s = sim(p);
      s.run(10);
      expect(s.valueOf('st', 'pos') as double, -1.0);
      s.run(10);
      expect(s.valueOf('st', 'pos') as double, -2.0);
    });

    test('generated code keeps the position and the phase as state', () {
      final code = generateCpp(buildIR(mk([n('st', 'stepper')]), reg, uno));
      expect(code, contains('long st_st = 0;'));
      expect(code, contains('int st_ph = 0;'));
      expect(code, contains('% 8;'));
    });
  });
}
