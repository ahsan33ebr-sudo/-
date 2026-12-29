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

void main() {
  final reg = loadRegistry();
  final uno = loadUno();

  Simulator sim(Project p, {SimInputs? inputs}) => Simulator.create(p, reg, uno, inputs: inputs);

  // Closed loop run by hand: a plant x' = 0.9x + u with y = x is stepped in Dart, and the
  // measurement is fed to the block through the analog input.
  group('LQG with observer (closed loop)', () {
    test('a starting offset decays to zero (A = 0.9, B = 1, C = 1, L = 0.5, K = 0.5)', () {
      final inputs = SimInputs(analog: {0: 1.0});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('g', 'lqg_n', {'a': '0.9', 'b': '1', 'c': '1', 'l': '0.5', 'k': '0.5', 'umin': -10, 'umax': 10}),
      ], [{'from': ['a', 'value'], 'to': ['g', 'y']}]);
      final s = sim(p, inputs: inputs);
      var x = 1.0;
      for (var k = 0; k < 100; k++) {
        inputs.analog[0] = x;
        s.run(10);
        final u = s.valueOf('g', 'out') as double;
        x = 0.9 * x + u;
      }
      expect(x.abs(), lessThan(1e-4));
    });

    test('the command stays inside the limits', () {
      final inputs = SimInputs(analog: {0: 5.0});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('g', 'lqg_n', {'a': '0.9', 'b': '1', 'c': '1', 'l': '0.5', 'k': '0.5', 'umin': -0.1, 'umax': 0.1}),
      ], [{'from': ['a', 'value'], 'to': ['g', 'y']}]);
      final s = sim(p, inputs: inputs);
      for (var k = 0; k < 20; k++) {
        s.run(10);
        final u = s.valueOf('g', 'out') as double;
        expect(u, inInclusiveRange(-0.1, 0.1));
      }
    });

    test('with a reference r = 1 the output settles at r ÷ (1 − A + K) = 1 ÷ 0.6', () {
      final inputs = SimInputs(analog: {0: 0.0});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('g', 'lqg_n', {'a': '0.9', 'b': '1', 'c': '1', 'l': '0.5', 'k': '0.5', 'umin': -100, 'umax': 100, 'r_default': 1}),
      ], [{'from': ['a', 'value'], 'to': ['g', 'y']}]);
      final s = sim(p, inputs: inputs);
      var x = 0.0;
      for (var k = 0; k < 200; k++) {
        inputs.analog[0] = x;
        s.run(10);
        x = 0.9 * x + (s.valueOf('g', 'out') as double);
      }
      expect(x, closeTo(1 / 0.6, 1e-4));
    });
  });

  group('LQG validation and code', () {
    test('validation: K must have N numbers', () {
      final p = mk([n('g', 'lqg_n', {'a': '1, 0, 0, 1', 'b': '0, 0', 'c': '1, 1', 'l': '0.5, 0.5', 'k': '0.5'})]);
      expect(validate(p, reg, uno).errors.map((d) => d.code), contains('param_range'));
    });

    test('generated code has the state, gains and the command limits', () {
      final code = generateCpp(buildIR(mk([
        n('g', 'lqg_n', {'a': '0.9', 'b': '1', 'c': '1', 'l': '0.5', 'k': '0.5', 'umin': -10, 'umax': 10}),
      ]), reg, uno));
      expect(code, contains('float g_x[1] = {0};'));
      expect(code, contains('const float g_K[] = {0.5};'));
      expect(code, contains('if (u_ < -10.0)'));
    });
  });
}
