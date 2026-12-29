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

  group('Luenberger state observer', () {
    test('one state: with A = 1, C = 1, L = 0.5 the estimate of a constant y = 1 converges to 1', () {
      final inputs = SimInputs(analog: {0: 1});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('ob', 'observer_n', {'a': '1', 'b': '0', 'c': '1', 'l': '0.5', 'd': 0}),
      ], [w('a', 'value', 'ob', 'y')]);
      final s = sim(p, inputs: inputs);
      s.run(10); // first sample: output is the estimate before the correction (still 0)
      expect(s.valueOf('ob', 'out') as double, closeTo(0.0, 1e-9));
      s.run(3000); // 300 more samples
      expect(s.valueOf('ob', 'out') as double, closeTo(1.0, 1e-9));
    });

    test('two states: the sum x1 + x2 tracks a constant measurement y = 2 when only C = [1 1] is measured', () {
      final inputs = SimInputs(analog: {0: 2});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('ob', 'observer_n', {'a': '1, 0, 0, 1', 'b': '0, 0', 'c': '1, 1', 'l': '0.5, 0.5', 'd': 0}),
      ], [w('a', 'value', 'ob', 'y')]);
      final s = sim(p, inputs: inputs);
      s.run(4000);
      expect(s.valueOf('ob', 'out') as double, closeTo(2.0, 1e-6));
    });

    test('with the plant model the estimate follows a state_space_n plant (same A, B, C, input 1)', () {
      // Plant and observer start from zero and use the same matrices, so with L = 0 they agree exactly
      // because the observer is driven by the same input; the output y is the plant output fed back.
      final inputs = SimInputs(analog: {0: 1});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('pl', 'state_space_n', {'a': '0.5, 0.1, 0, 0.3', 'b': '1, 0.5', 'c': '1, 0.2', 'd': 0}),
        n('ob', 'observer_n', {'a': '0.5, 0.1, 0, 0.3', 'b': '1, 0.5', 'c': '1, 0.2', 'l': '0, 0', 'd': 0}),
      ], [w('a', 'value', 'pl', 'in'), w('a', 'value', 'ob', 'u'), w('pl', 'out', 'ob', 'y')]);
      final s = sim(p, inputs: inputs);
      for (var k = 0; k < 30; k++) {
        s.run(10);
        expect(s.valueOf('ob', 'out') as double, closeTo(s.valueOf('pl', 'out') as double, 1e-9));
      }
    });

    test('validation: L must have N numbers', () {
      final p = mk([n('ob', 'observer_n', {'a': '1, 0, 0, 1', 'b': '0, 0', 'c': '1, 1', 'l': '0.5'})]);
      expect(validate(p, reg, uno).errors.map((d) => d.code), contains('param_range'));
    });

    test('generated code declares the state and the gain array', () {
      final code = generateCpp(buildIR(mk([
        n('ob', 'observer_n', {'a': '1, 0, 0, 1', 'b': '0, 0', 'c': '1, 1', 'l': '0.5, 0.5'}),
      ]), reg, uno));
      expect(code, contains('float ob_x[2] = {0};'));
      expect(code, contains('const float ob_L[] = {0.5, 0.5};'));
      expect(code, contains('float e_ = y_ - yh_;'));
    });
  });
}
