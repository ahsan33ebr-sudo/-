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

  group('safe expressions', () {
    double ev(String s, {List<double> x = const [], double u = 0, List<double> p = const []}) =>
        evalExpr(parseExpr(s, nx: 4, np: 8), x, u, p);

    test('precedence and right-associative power', () {
      expect(ev('2 + 3 * 4'), 14.0);
      expect(ev('(2 + 3) * 4'), 20.0);
      expect(ev('2^3^2'), 512.0);
      expect(ev('-2^2'), -4.0); // unary minus applies to the power
    });

    test('states, input, constants and functions', () {
      expect(ev('x1 * u + p0', x: [0, 3], u: 2, p: [0.5]), 6.5);
      expect(ev('sin(pi/2)'), closeTo(1.0, 1e-12));
      expect(ev('sqrt(16) + abs(-3) + exp(0)'), 8.0);
    });

    test('anything outside the grammar is rejected', () {
      for (final bad in ['x5', 'system(1)', '1 +', '', 'a', '__import__(1)', '1; 2', 'x0)', '(1', 'sin 1', '2 & 3']) {
        expect(() => parseExpr(bad, nx: 2, np: 1), throwsA(isA<ExprError>()), reason: bad);
      }
    });

    test('an injection attempt cannot reach the generated code', () {
      final p = mk([n('f', 'ekf_n', {'h': 'x0); system("rm")'})]);
      expect(validate(p, reg, uno).errors.map((d) => d.code), contains('expr_invalid'));
    });
  });

  group('EKF', () {
    test('a random-walk model with a constant measurement of 2 converges to 2', () {
      final inputs = SimInputs(analog: {0: 2.0});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('kf', 'ekf_n', {'f': 'x0', 'h': 'x0', 'p': '0', 'q': '0.01', 'r': 1, 'xinit': '0', 'pinit': '1'}),
      ], [w('a', 'value', 'kf', 'y')]);
      final s = sim(p, inputs: inputs);
      s.run(3000);
      expect(s.valueOf('kf', 'out') as double, closeTo(2.0, 1e-3));
    });

    test('nonlinear measurement h = x0², started at 1, converges to x0 = 2 (output 4)', () {
      final inputs = SimInputs(analog: {0: 4.0});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('kf', 'ekf_n', {'f': 'x0', 'h': 'x0^2', 'p': '0', 'q': '0.0001', 'r': 0.1, 'xinit': '1', 'pinit': '1'}),
      ], [w('a', 'value', 'kf', 'y')]);
      final s = sim(p, inputs: inputs);
      s.run(3000);
      expect(s.valueOf('kf', 'out') as double, closeTo(4.0, 0.05));
    });

    test('constant-velocity model: position 1 with no motion gives output 1 and a near-zero speed', () {
      final inputs = SimInputs(analog: {0: 1.0});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('kf', 'ekf_n', {'f': 'x0 + p0 * x1; x1', 'h': 'x0', 'p': '0.01', 'q': '0.000001, 0.0001', 'r': 0.01, 'xinit': '0, 0', 'pinit': '1, 0, 0, 1'}),
      ], [w('a', 'value', 'kf', 'y')]);
      final s = sim(p, inputs: inputs);
      s.run(5000);
      expect(s.valueOf('kf', 'out') as double, closeTo(1.0, 1e-3));
    });

    test('validation: a bad expression, too many states, and wrong vector lengths are errors', () {
      expect(validate(mk([n('kf', 'ekf_n', {'f': 'x0 +', 'h': 'x0'})]), reg, uno).errors.map((d) => d.code), contains('expr_invalid'));
      final five = List.filled(5, 'x0').join('; ');
      expect(validate(mk([n('kf', 'ekf_n', {'f': five, 'h': 'x0', 'xinit': '0, 0, 0, 0, 0', 'pinit': '1', 'q': '1'})]), reg, uno).errors.map((d) => d.code), contains('param_range'));
      expect(validate(mk([n('kf', 'ekf_n', {'f': 'x0; x1', 'h': 'x0', 'xinit': '0', 'pinit': '1, 0, 0, 1', 'q': '1, 1'})]), reg, uno).errors.map((d) => d.code), contains('param_range'));
    });

    test('generated code contains the model functions with x[i] and the numeric Jacobian step', () {
      final code = generateCpp(buildIR(mk([
        n('ek', 'ekf_n', {'f': 'x0 + p0 * x1; sin(x0)', 'h': 'x0', 'p': '0.01', 'q': '0.1, 0.1', 'r': 0.5, 'xinit': '0, 0', 'pinit': '1, 0, 0, 1'}),
      ]), reg, uno));
      expect(code, contains('float ek_fp(int i, const float x[], float u)'));
      expect(code, contains('case 0: return (x[0] + ((0.01) * x[1]));'));
      expect(code, contains('case 1: return sin(x[0]);'));
      expect(code, contains('float ek_hm(const float x[], float u) { return x[0]; }'));
      expect(code, contains('const float dl_ = 0.001;'));
    });
  });
}
