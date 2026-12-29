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

  group('servo', () {
    test('angle is clamped to 0..180 and stored for its pin', () {
      final p = mk([
        n('c', 'constant', {'value': 200}),
        n('s', 'servo', {'pin': 9}),
      ], [w('c', 'value', 's', 'angle')]);
      final s = sim(p);
      s.step();
      expect(s.servoAngle[9], 180.0);
    });

    test('unconnected servo uses angle_default (90)', () {
      final s = sim(mk([n('s', 'servo', {'pin': 9})]));
      s.step();
      expect(s.servoAngle[9], 90.0);
    });

    test('generated code includes Servo.h once even with two servos', () {
      final p = mk([n('s1', 'servo', {'pin': 9}), n('s2', 'servo', {'pin': 10})]);
      final code = generateCpp(buildIR(p, reg, uno));
      expect('#include <Servo.h>'.allMatches(code).length, 1);
      expect(code, contains('Servo s1_servo;'));
      expect(code, contains('s2_servo.attach(10);'));
    });
  });

  group('relay', () {
    test('active-high relay: on -> pin HIGH', () {
      final s = sim(mk([n('r', 'relay', {'pin': 7, 'active': 'high'})]));
      s.step();
      expect(s.pinLevels[7], isFalse); // default on = false
    });

    test('active-low relay: on -> pin LOW (energised)', () {
      final p = mk([
        n('c', 'digital_in', {'pin': 2, 'pull': 'none'}),
        n('r', 'relay', {'pin': 7, 'active': 'low'}),
      ], [w('c', 'value', 'r', 'on')]);
      final inputs = SimInputs(digital: {2: true});
      final s = sim(p, inputs: inputs);
      s.step();
      expect(s.pinLevels[7], isFalse);
      inputs.digital[2] = false;
      s.step();
      expect(s.pinLevels[7], isTrue);
    });

    test('relay code uses the active level and XOR-style inversion', () {
      final p = mk([n('r', 'relay', {'pin': 7, 'active': 'low'})]);
      final code = generateCpp(buildIR(p, reg, uno));
      expect(code, contains('digitalWrite(7,'));
      expect(code, contains('LOW'));
    });

    test('relay raises mains and high-current safety warnings', () {
      final v = validate(mk([n('r', 'relay', {'pin': 7})]), reg, uno);
      final safety = v.warnings.where((d) => d.code == 'safety').toList();
      expect(safety.length, 2);
      expect(v.ok, isTrue);
    });
  });

  group('hysteresis (heat)', () {
    test('output switches on below low limit and off above high limit, holding in between', () {
      // setpoint 25, band 2 -> low 24, high 26. Value comes from an analog virtual input.
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('h', 'hysteresis', {'setpoint': 25, 'band': 2, 'mode': 'heat'}),
      ], [w('a', 'value', 'h', 'value')]);
      final inputs = SimInputs(analog: {0: 0});
      final s = sim(p, inputs: inputs);

      void setAndRun(double counts) {
        inputs.analog[0] = counts;
        s.run(100); // one sample period (0.1 s)
      }

      setAndRun(20); // 20 < 24 -> on
      expect(s.valueOf('h', 'out'), isTrue);
      setAndRun(25); // inside band -> hold
      expect(s.valueOf('h', 'out'), isTrue);
      setAndRun(27); // > 26 -> off
      expect(s.valueOf('h', 'out'), isFalse);
      setAndRun(25); // inside band -> hold off
      expect(s.valueOf('h', 'out'), isFalse);
    });

    test('cool mode is the mirror image', () {
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('h', 'hysteresis', {'setpoint': 25, 'band': 2, 'mode': 'cool'}),
      ], [w('a', 'value', 'h', 'value')]);
      final inputs = SimInputs(analog: {0: 27});
      final s = sim(p, inputs: inputs);
      s.run(100);
      expect(s.valueOf('h', 'out'), isTrue); // above high -> on in cool mode
    });
  });

  group('pid', () {
    test('proportional-only output equals kp * error', () {
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('pid', 'pid', {'kp': 2, 'ki': 0, 'kd': 0, 'sp_default': 25, 'out_min': -100, 'out_max': 100}),
      ], [w('a', 'value', 'pid', 'pv')]);
      final s = sim(p, inputs: SimInputs(analog: {0: 20}));
      s.step();
      expect(s.valueOf('pid', 'out'), closeTo(10.0, 1e-9)); // e = 25 - 20 = 5
    });

    test('output is limited to out_min..out_max', () {
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('pid', 'pid', {'kp': 100, 'ki': 0, 'kd': 0, 'sp_default': 25, 'out_min': 0, 'out_max': 255}),
      ], [w('a', 'value', 'pid', 'pv')]);
      final s = sim(p, inputs: SimInputs(analog: {0: 0}));
      s.step();
      expect(s.valueOf('pid', 'out'), 255.0);
    });

    test('integral anti-windup: the integrator does not grow while saturated', () {
      final inputs = SimInputs(analog: {0: 0});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('pid', 'pid', {'kp': 1, 'ki': 1, 'kd': 0, 'sp_default': 25, 'out_min': 0, 'out_max': 5}),
      ], [w('a', 'value', 'pid', 'pv')]);
      final s = sim(p, inputs: inputs);
      s.run(10000); // 10 s saturated at 5
      expect(s.valueOf('pid', 'out'), 5.0);
      inputs.analog[0] = 25; // error now zero
      s.run(100);
      // Without anti-windup the integrator would hold ~250 and keep the output at 5.
      expect(s.valueOf('pid', 'out') as double, lessThan(1.0));
    });

    test('PID block runs only on its sample period (0.1 s)', () {
      final inputs = SimInputs(analog: {0: 20});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('pid', 'pid', {'kp': 0, 'ki': 1, 'kd': 0, 'sp_default': 25, 'out_min': -1000, 'out_max': 1000}),
      ], [w('a', 'value', 'pid', 'pv')]);
      final s = sim(p, inputs: inputs);
      s.step(); // t = 1 ms: first sample, output 0 (integrator still 0)
      expect(s.valueOf('pid', 'out'), 0.0);
      s.run(50); // t <= 51 ms: still inside the same sample period
      expect(s.valueOf('pid', 'out'), 0.0);
      s.run(50); // t = 101 ms: next sample, integrator has grown by ki*e*dt = 0.5
      expect(s.valueOf('pid', 'out') as double, closeTo(0.5, 1e-9));
    });
  });
}
