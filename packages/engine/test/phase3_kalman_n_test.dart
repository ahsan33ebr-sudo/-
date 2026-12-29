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

  const scalar = {'a': '1', 'b': '0', 'c': '1', 'q': '0.01', 'r': 1, 'p0': '1'};

  group('Kalman filter, N states', () {
    test('a constant measurement of 2 is tracked: after 300 samples the output is 2', () {
      final inputs = SimInputs(analog: {0: 2.0});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('kf', 'kalman_n', scalar),
      ], [{'from': ['a', 'value'], 'to': ['kf', 'y']}]);
      final s = sim(p, inputs: inputs);
      s.run(3000);
      expect(s.valueOf('kf', 'out') as double, closeTo(2.0, 1e-3));
    });

    test('alternating measurements 1 and 3 are smoothed: mean near 2 and ripple well below the raw swing of 2', () {
      final inputs = SimInputs(analog: {0: 1.0});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('kf', 'kalman_n', scalar),
      ], [{'from': ['a', 'value'], 'to': ['kf', 'y']}]);
      final s = sim(p, inputs: inputs);
      final out = <double>[];
      for (var k = 0; k < 400; k++) {
        inputs.analog[0] = k.isEven ? 1.0 : 3.0;
        s.run(10);
        out.add(s.valueOf('kf', 'out') as double);
      }
      final tail = out.sublist(out.length - 40);
      final mean = tail.reduce((a, b) => a + b) / tail.length;
      final ripple = tail.reduce((a, b) => a > b ? a : b) - tail.reduce((a, b) => a < b ? a : b);
      expect(mean, closeTo(2.0, 0.1));
      expect(ripple, lessThan(0.5));
    });

    test('two states: with A = [1 1; 0 1], C = [1 0], a constant measurement 4 gives an output near 4', () {
      final inputs = SimInputs(analog: {0: 4.0});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('kf', 'kalman_n', {'a': '1, 1, 0, 1', 'b': '0, 0', 'c': '1, 0', 'q': '0.01, 0.01', 'r': 1, 'p0': '1, 0, 0, 1'}),
      ], [{'from': ['a', 'value'], 'to': ['kf', 'y']}]);
      final s = sim(p, inputs: inputs);
      s.run(5000);
      expect(s.valueOf('kf', 'out') as double, closeTo(4.0, 0.05));
    });

    test('validation: R must be positive', () {
      final p = mk([n('kf', 'kalman_n', {...scalar, 'r': 0})]);
      expect(validate(p, reg, uno).errors.map((d) => d.code), contains('param_range'));
    });

    test('validation: Q must have N numbers', () {
      final p = mk([n('kf', 'kalman_n', {'a': '1, 1, 0, 1', 'b': '0, 0', 'c': '1, 0', 'q': '0.01', 'r': 1, 'p0': '1, 0, 0, 1'})]);
      expect(validate(p, reg, uno).errors.map((d) => d.code), contains('param_range'));
    });

    test('generated code has the state, covariance and noise arrays', () {
      final code = generateCpp(buildIR(mk([n('kf', 'kalman_n', scalar)]), reg, uno));
      expect(code, contains('float kf_x[1] = {0};'));
      expect(code, contains('float kf_P[1 * 1] = {1.0};'));
      expect(code, contains('const float kf_Q[] = {0.01};'));
    });
  });
}
