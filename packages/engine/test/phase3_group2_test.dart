import 'dart:io';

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

  group('dc motor', () {
    test('speed goes to the PWM pin as duty and direction to the direction pin', () {
      final p = mk([
        n('c', 'constant', {'value': 50}),
        n('m', 'dc_motor', {'pwm_pin': 9, 'dir_pin': 8}),
      ], [w('c', 'value', 'm', 'speed')]);
      final s = sim(p);
      s.step();
      expect(s.pwmDuty[9], 50.0);
      expect(s.pinLevels[8], isTrue); // default forward = true
    });

    test('speed is clamped to 0..100 and reverse sets the direction pin low', () {
      final p = mk([
        n('c', 'constant', {'value': 250}),
        n('m', 'dc_motor', {'pwm_pin': 9, 'dir_pin': 8, 'forward_default': false}),
      ], [w('c', 'value', 'm', 'speed')]);
      final s = sim(p);
      s.step();
      expect(s.pwmDuty[9], 100.0);
      expect(s.pinLevels[8], isFalse);
    });

    test('generated code writes the duty as speed*255/100 and sets direction', () {
      final p = mk([n('m', 'dc_motor', {'pwm_pin': 9, 'dir_pin': 8})]);
      final code = generateCpp(buildIR(p, reg, uno));
      expect(code, contains('pinMode(8, OUTPUT);'));
      expect(code, contains('analogWrite(9,'));
      expect(code, contains('255.0 / 100.0'));
    });

    test('motor warns about driver and separate supply', () {
      final v = validate(mk([n('m', 'dc_motor', {'pwm_pin': 9, 'dir_pin': 8})]), reg, uno);
      expect(v.warnings.where((d) => d.code == 'safety').length, 1);
    });
  });

  group('ultrasonic (HC-SR04)', () {
    test('reports the virtual distance for its echo pin', () {
      final s = sim(mk([n('u', 'ultrasonic', {'trig_pin': 12, 'echo_pin': 11})]),
          inputs: SimInputs(distance: {11: 34.0}));
      s.step();
      expect(s.valueOf('u', 'distance'), 34.0);
    });

    test('no echo gives -1', () {
      final s = sim(mk([n('u', 'ultrasonic', {'trig_pin': 12, 'echo_pin': 11})]));
      s.step();
      expect(s.valueOf('u', 'distance'), -1.0);
    });

    test('generated code converts round-trip time with 0.0343/2 and has a bounded pulseIn', () {
      final code = generateCpp(buildIR(mk([n('u', 'ultrasonic', {'trig_pin': 12, 'echo_pin': 11})]), reg, uno));
      expect(code, contains('pulseIn(11, HIGH, 25000)'));
      expect(code, contains('* 0.0343 / 2.0'));
    });
  });

  group('moving average', () {
    test('averages the last window samples', () {
      final inputs = SimInputs(analog: {0: 0});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('ma', 'moving_average', {'window': 4}),
      ], [w('a', 'value', 'ma', 'in')]);
      final s = sim(p, inputs: inputs);
      final values = [4.0, 8.0, 12.0, 16.0, 20.0];
      final outs = <double>[];
      for (final v in values) {
        inputs.analog[0] = v;
        s.run(50); // one sample period
        outs.add(s.valueOf('ma', 'out') as double);
      }
      // Window 4 starting from zeros: 1, 3, 6, 10, then (8+12+16+20)/4 = 14.
      expect(outs[0], closeTo(1.0, 1e-9));
      expect(outs[1], closeTo(3.0, 1e-9));
      expect(outs[2], closeTo(6.0, 1e-9));
      expect(outs[3], closeTo(10.0, 1e-9));
      expect(outs[4], closeTo(14.0, 1e-9));
    });

    test('generated code uses a fixed ring buffer of the window size', () {
      final code = generateCpp(buildIR(mk([n('ma', 'moving_average', {'window': 8})]), reg, uno));
      expect(code, contains('float ma_buf[8] = {0};'));
      expect(code, contains('% 8'));
    });
  });
}
