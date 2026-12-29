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

// Model used in most tests: x0' = 0.9 x0 + 0.1 u, x1' = 0.5 x1, y = x0.
const modelA = '0.9, 0, 0, 0.5';
const modelB = '0.1, 0';
const modelC = '1, 0';

void main() {
  final reg = loadRegistry();
  final uno = loadUno();

  Simulator sim(Project p, {SimInputs? inputs}) => Simulator.create(p, reg, uno, inputs: inputs);

  Map<String, dynamic> mpc(Map<String, dynamic> extra) => {
        'a': modelA, 'b': modelB, 'c': modelC,
        'umin': -10, 'umax': 10, 'iters': 1,
        'x0_default': 0, 'x1_default': 0, 'ref_default': 0.5,
        ...extra,
      };

  group('MPC (2 states, 1 input)', () {
    test('horizon 1, no effort weight: one gradient step gives the exact input u = 5', () {
      final p = mk([n('m', 'mpc_1', mpc({'horizon': 1, 'wq': 1, 'wr': 0}))]);
      final s = sim(p);
      s.run(10);
      expect(s.valueOf('m', 'out') as double, closeTo(5.0, 1e-9));
    });

    test('horizon 1 with effort weight: u = wq·b·r / (wq·b² + wr) = 2.5', () {
      final p = mk([n('m', 'mpc_1', mpc({'horizon': 1, 'wq': 1, 'wr': 0.01}))]);
      final s = sim(p);
      s.run(10);
      expect(s.valueOf('m', 'out') as double, closeTo(2.5, 1e-9));
    });

    test('the command is clamped to the upper limit', () {
      final p = mk([n('m', 'mpc_1', mpc({'horizon': 1, 'wq': 1, 'wr': 0, 'umax': 2}))]);
      final s = sim(p);
      s.run(10);
      expect(s.valueOf('m', 'out') as double, closeTo(2.0, 1e-9));
    });

    test('closed loop with horizon 5 drives the output close to the reference', () {
      final inputs = SimInputs(analog: {0: 0.0, 1: 0.0});
      final p = mk([
        n('x0', 'analog_in', {'pin': 0}),
        n('x1', 'analog_in', {'pin': 1}),
        n('m', 'mpc_1', mpc({'horizon': 5, 'wq': 1, 'wr': 0.01, 'iters': 200})),
      ], [w('x0', 'value', 'm', 'x0'), w('x1', 'value', 'm', 'x1')]);
      final s = sim(p, inputs: inputs);
      var x0 = 0.0, x1 = 0.0;
      for (var k = 0; k < 150; k++) {
        inputs.analog[0] = x0;
        inputs.analog[1] = x1;
        s.run(10);
        final u = s.valueOf('m', 'out') as double;
        expect(u, inInclusiveRange(-10, 10));
        x0 = 0.9 * x0 + 0.1 * u;
        x1 = 0.5 * x1;
      }
      expect(x0, closeTo(0.5, 0.05));
    });

    test('validation: model sizes, horizon, iterations, limits and weights', () {
      List<String> codes(Map<String, dynamic> p) => validate(mk([n('m', 'mpc_1', p)]), reg, uno).errors.map((d) => d.code).toList();
      expect(codes({'a': '0.9, 0, 0'}), contains('param_range'));
      expect(codes({'b': '0.1'}), contains('param_range'));
      expect(codes({'horizon': 0}), contains('param_range'));
      expect(codes({'iters': 500}), contains('param_range'));
      expect(codes({'umin': 5, 'umax': 5}), contains('param_range'));
      expect(codes({'wq': 0, 'wr': 0}), contains('param_range'));
      expect(codes({}), isEmpty);
    });

    test('generated code has the prediction arrays, the horizon and the iteration count', () {
      final code = generateCpp(buildIR(mk([n('mp', 'mpc_1', {'horizon': 5, 'iters': 30})]), reg, uno));
      expect(code, contains('float g_[5];'));
      expect(code, contains('float u_[5];'));
      expect(code, contains('for (int it_ = 0; it_ < 30; it_++)'));
      expect(code, contains('if (nu_ < -10.0) { nu_ = -10.0; }'));
    });
  });
}
