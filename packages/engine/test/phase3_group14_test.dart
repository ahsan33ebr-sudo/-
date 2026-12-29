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

  group('continuous transfer function', () {
    double settle(Map<String, dynamic> params, double u, {int samples = 3000}) {
      final inputs = SimInputs(analog: {0: u});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('tf', 'tf_continuous', params),
      ], [w('a', 'value', 'tf', 'in')]);
      final s = sim(p, inputs: inputs);
      for (var i = 0; i < samples; i++) {
        s.run(10);
      }
      return s.valueOf('tf', 'out') as double;
    }

    test('H(s) = 3 / (s + 3) has DC gain 1: a constant 1 settles at 1', () {
      expect(settle({'n0': 3, 'd1': 1, 'd0': 3}, 1), closeTo(1.0, 1e-3));
    });

    test('H(s) = 2 / (s + 1) has DC gain 2', () {
      expect(settle({'n0': 2, 'd1': 1, 'd0': 1}, 1), closeTo(2.0, 1e-3));
    });

    test('H(s) = s / (s + 1) blocks DC: a constant input settles at 0', () {
      expect(settle({'n1': 1, 'n0': 0, 'd1': 1, 'd0': 1}, 1), closeTo(0.0, 1e-3));
    });

    test('generated code computes the bilinear coefficients once', () {
      final code = generateCpp(buildIR(mk([n('tf', 'tf_continuous')]), reg, uno));
      expect(code, contains('if (!tf_ok)'));
      expect(code, contains('float K_ = 2.0 / T_;'));
    });
  });

  group('LQR state feedback (2 states)', () {
    test('u = -k1*x1 - k2*x2 with x1 = 1, k1 = 2, x2 = 0 gives -2', () {
      final inputs = SimInputs(analog: {0: 1023, 1: 0});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('b', 'analog_in', {'pin': 1}),
        n('lq', 'lqr2', {'k1': 2, 'k2': 0.5, 'kr': 0, 'umin': -5000, 'umax': 5000}),
      ], [w('a', 'value', 'lq', 'x1'), w('b', 'value', 'lq', 'x2')]);
      final s = sim(p, inputs: inputs);
      s.run(10);
      expect(s.valueOf('lq', 'out') as double, closeTo(-2046.0, 1e-6));
    });

    test('the command is limited to umin..umax', () {
      final inputs = SimInputs(analog: {0: 1000, 1: 0});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('b', 'analog_in', {'pin': 1}),
        n('lq', 'lqr2', {'k1': 1, 'k2': 0, 'kr': 0, 'umin': -10, 'umax': 10}),
      ], [w('a', 'value', 'lq', 'x1'), w('b', 'value', 'lq', 'x2')]);
      final s = sim(p, inputs: inputs);
      s.run(10);
      expect(s.valueOf('lq', 'out') as double, closeTo(-10.0, 1e-9));
    });

    test('the reference r adds kr*r to the command', () {
      final inputs = SimInputs(analog: {0: 0, 1: 0, 2: 5});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('b', 'analog_in', {'pin': 1}),
        n('rf', 'analog_in', {'pin': 2}),
        n('lq', 'lqr2', {'k1': 0, 'k2': 0, 'kr': 2, 'umin': -100, 'umax': 100}),
      ], [w('a', 'value', 'lq', 'x1'), w('b', 'value', 'lq', 'x2'), w('rf', 'value', 'lq', 'r')]);
      final s = sim(p, inputs: inputs);
      s.run(10);
      expect(s.valueOf('lq', 'out') as double, closeTo(10.0, 1e-9));
    });
  });
}
