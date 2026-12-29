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

  // enable comes from digital pin 2, throttle from analog pin 0 (its value is the number we set).
  Project esc([Map<String, dynamic>? extra]) => mk([
        n('btn', 'digital_in', {'pin': 2}),
        n('pot', 'analog_in', {'pin': 0}),
        n('esc', 'esc_servo', {'pin': 9, 'min_us': 1000, 'max_us': 2000, 'arm_ms': 2000, ...?extra}),
      ], [w('btn', 'value', 'esc', 'enable'), w('pot', 'value', 'esc', 'throttle')]);

  group('ESC with arming (Servo.h)', () {
    test('disabled: minimum pulse, not armed', () {
      final s = Simulator.create(esc(), reg, uno, inputs: SimInputs(digital: {2: false}, analog: {0: 0.8}));
      s.run(50);
      expect(s.valueOf('esc', 'pulse_us') as double, closeTo(1000.0, 1e-9));
      expect(s.valueOf('esc', 'armed') as bool, false);
    });

    test('enabled: minimum pulse during the arming time even with throttle, then throttle is live', () {
      final inputs = SimInputs(digital: {2: true}, analog: {0: 1.0});
      final s = Simulator.create(esc(), reg, uno, inputs: inputs);
      s.run(1000);
      expect(s.valueOf('esc', 'pulse_us') as double, closeTo(1000.0, 1e-9));
      expect(s.valueOf('esc', 'armed') as bool, false);
      s.run(1100);
      expect(s.valueOf('esc', 'armed') as bool, true);
      expect(s.valueOf('esc', 'pulse_us') as double, closeTo(2000.0, 1e-9));
    });

    test('throttle 0.5 gives 1500 µs after arming; the throttle is clamped to 0..1', () {
      final inputs = SimInputs(digital: {2: true}, analog: {0: 0.5});
      final s = Simulator.create(esc(), reg, uno, inputs: inputs);
      s.run(2100);
      expect(s.valueOf('esc', 'pulse_us') as double, closeTo(1500.0, 1e-9));
      inputs.analog[0] = 2.0;
      s.run(10);
      expect(s.valueOf('esc', 'pulse_us') as double, closeTo(2000.0, 1e-9));
    });

    test('disabling stops the motor at once and re-enabling arms again', () {
      final inputs = SimInputs(digital: {2: true}, analog: {0: 0.5});
      final s = Simulator.create(esc(), reg, uno, inputs: inputs);
      s.run(2100);
      inputs.digital[2] = false;
      s.run(10);
      expect(s.valueOf('esc', 'pulse_us') as double, closeTo(1000.0, 1e-9));
      expect(s.valueOf('esc', 'armed') as bool, false);
      inputs.digital[2] = true;
      s.run(100);
      expect(s.valueOf('esc', 'pulse_us') as double, closeTo(1000.0, 1e-9));
      expect(s.valueOf('esc', 'armed') as bool, false);
    });

    test('validation: pulse range and arming time', () {
      List<String> codes(Map<String, dynamic> extra) =>
          validate(esc(extra), reg, uno).errors.map((d) => d.code).toList();
      expect(codes({'min_us': 2000, 'max_us': 1000}), contains('param_range'));
      expect(codes({'max_us': 3000}), contains('param_range'));
      expect(codes({'arm_ms': -1}), contains('param_range'));
      expect(codes({}), isEmpty);
    });

    test('generated code includes Servo.h, attaches with the pulse limits and uses the arming check', () {
      final code = generateCpp(buildIR(mk([n('e', 'esc_servo', {'pin': 9, 'min_us': 1000, 'max_us': 2000, 'arm_ms': 2000})]), reg, uno));
      expect(code, contains('#include <Servo.h>'));
      expect(code, contains('e_srv.attach(9, (int)(1000.0), (int)(2000.0));'));
      expect(code, contains('now_ - e_t_en >= 2000.0'));
      expect(code, contains('e_srv.writeMicroseconds((int)(pw_ + 0.5));'));
    });
  });
}
