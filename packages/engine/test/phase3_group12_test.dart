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

  group('derivative with noise filter', () {
    test('a ramp rising 0.1 per 10 ms with tau = 0 gives a derivative of 10', () {
      final inputs = SimInputs(analog: {0: 0});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('dv', 'derivative', {'tau': 0, 'gain': 1}),
      ], [w('a', 'value', 'dv', 'in')]);
      final s = sim(p, inputs: inputs);
      s.run(10);
      expect(s.valueOf('dv', 'out') as double, closeTo(0.0, 1e-9)); // first sample has no previous value
      inputs.analog[0] = 0.1;
      s.run(10);
      expect(s.valueOf('dv', 'out') as double, closeTo(10.0, 1e-9));
    });

    test('a step through a filter with tau = 0.1 reaches only 100/11 on the first sample', () {
      final inputs = SimInputs(analog: {0: 0});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('dv', 'derivative', {'tau': 0.1, 'gain': 1}),
      ], [w('a', 'value', 'dv', 'in')]);
      final s = sim(p, inputs: inputs);
      s.run(10);
      inputs.analog[0] = 1;
      s.run(10);
      // raw derivative 100; alpha = 0.01 / 0.11 -> filtered 100/11
      expect(s.valueOf('dv', 'out') as double, closeTo(100 / 11, 1e-9));
    });

    test('a constant input has zero derivative', () {
      final inputs = SimInputs(analog: {0: 3});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('dv', 'derivative'),
      ], [w('a', 'value', 'dv', 'in')]);
      final s = sim(p, inputs: inputs);
      for (var i = 0; i < 20; i++) {
        s.run(10);
      }
      expect(s.valueOf('dv', 'out') as double, closeTo(0.0, 1e-9));
    });

    test('generated code keeps the previous value and the filter coefficient', () {
      final code = generateCpp(buildIR(mk([n('dv', 'derivative', {'tau': 0.05})]), reg, uno));
      expect(code, contains('float dv_xp = 0.0;'));
      expect(code, contains('float al_ = dt_ / (0.05 + dt_);'));
    });
  });

  group('discrete state space (2 states)', () {
    test('defaults with input 1 give 0, 1, 1.5, 1.75', () {
      final inputs = SimInputs(analog: {0: 1});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('ss', 'state_space2'),
      ], [w('a', 'value', 'ss', 'in')]);
      final s = sim(p, inputs: inputs);
      final expected = [0.0, 1.0, 1.5, 1.75];
      for (var i = 0; i < expected.length; i++) {
        s.run(10);
        expect(s.valueOf('ss', 'out') as double, closeTo(expected[i], 1e-9), reason: 'sample $i');
      }
    });

    test('D passes the input straight through in the same sample', () {
      final inputs = SimInputs(analog: {0: 4});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('ss', 'state_space2', {'a11': 0, 'a22': 0, 'b1': 0, 'c1': 0, 'd': 2.5}),
      ], [w('a', 'value', 'ss', 'in')]);
      final s = sim(p, inputs: inputs);
      s.run(10);
      expect(s.valueOf('ss', 'out') as double, closeTo(10.0, 1e-9));
    });

    test('generated code computes both next states from the old ones', () {
      final code = generateCpp(buildIR(mk([n('ss', 'state_space2')]), reg, uno));
      expect(code, contains('float n1_ ='));
      expect(code, contains('float n2_ ='));
      expect(code, contains('ss_s1 = n1_;'));
    });
  });
}
