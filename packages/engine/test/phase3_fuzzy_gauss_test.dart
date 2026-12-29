import 'dart:io';

import 'package:microblock_engine/microblock_engine.dart';
import 'package:test/test.dart';

BlockRegistry loadRegistry() => BlockRegistry.fromDirectory(Directory('blocks'));
BoardDef loadUno() => BoardDef.fromJson(decodeObject(File('boards/arduino_uno.json').readAsStringSync()));

Project mk(List<Map<String, dynamic>> nodes) => Project.fromJson({
      'board': 'arduino_uno',
      'lang': 'cpp',
      'nodes': nodes,
      'wires': <Map<String, dynamic>>[],
    });

Map<String, dynamic> g(Map<String, dynamic> params) => {'id': 'f', 'block': 'fuzzy2_gauss', 'params': params};

void main() {
  final reg = loadRegistry();
  final uno = loadUno();

  double run(Map<String, dynamic> params) {
    final s = Simulator.create(mk([g(params)]), reg, uno);
    s.run(10);
    return s.valueOf('f', 'out') as double;
  }

  group('fuzzy2_gauss', () {
    test('hand-checked: e = 0.5, σ = 0.5, rules depend only on e → weighted average 0.486', () {
      final out = run({
        'ce': '-1, 0, 1', 'cd': '-1, 0, 1', 'rules': '-1, -1, -1, 0, 0, 0, 1, 1, 1',
        'sigma_e': 0.5, 'sigma_d': 0.5, 'e_default': 0.5, 'de_default': 0,
      });
      // memberships at e = 0.5: exp(-4.5), exp(-0.5), exp(-0.5), normalised
      expect(out, closeTo((0.6065306597 - 0.0111089965) / (0.0111089965 + 2 * 0.6065306597), 1e-6));
      expect(out, closeTo(0.486, 0.001));
    });

    test('the normalised memberships sum to 1, so constant rules give that constant anywhere', () {
      for (final (e, d) in [(0.3, -0.7), (-0.9, 0.9), (1.4, 0.0)]) {
        final out = run({
          'ce': '-1, 0, 1', 'cd': '-1, 0, 1', 'rules': '2, 2, 2, 2, 2, 2, 2, 2, 2',
          'sigma_e': 0.5, 'sigma_d': 0.5, 'e_default': e, 'de_default': d,
        });
        expect(out, closeTo(2.0, 1e-9), reason: 'e=$e de=$d');
      }
    });

    test('a narrow σ selects the rule at the nearest centre', () {
      final out = run({
        'ce': '-1, 0, 1', 'cd': '-1, 0, 1', 'rules': '1, 2, 3, 4, 5, 6, 7, 8, 9',
        'sigma_e': 0.05, 'sigma_d': 0.05, 'e_default': 0, 'de_default': 0,
      });
      expect(out, closeTo(5.0, 1e-6)); // rules[1*3 + 1]
    });

    test('an input far from every centre gives 0 instead of dividing by zero', () {
      final out = run({
        'ce': '-1, 0, 1', 'cd': '-1, 0, 1', 'rules': '1, 1, 1, 1, 1, 1, 1, 1, 1',
        'sigma_e': 0.1, 'sigma_d': 0.1, 'e_default': 50, 'de_default': 0,
      });
      expect(out, 0.0);
    });

    test('validation: σ must be greater than 0, centres increasing, rules sized rows × columns', () {
      List<String> codes(Map<String, dynamic> p) => validate(mk([g(p)]), reg, uno).errors.map((d) => d.code).toList();
      expect(codes({'sigma_e': 0}), contains('param_range'));
      expect(codes({'ce': '0, 0, 1'}), contains('param_range'));
      expect(codes({'rules': '1, 2, 3'}), contains('param_range'));
      expect(codes({}), isEmpty);
    });

    test('generated code has the Gaussian memberships with the sigma values', () {
      final code = generateCpp(buildIR(mk([g({'sigma_e': 0.5, 'sigma_d': 0.25})]), reg, uno));
      expect(code, contains('float me_[3];'));
      expect(code, contains('exp(-0.5f * t_ * t_)'));
      expect(code, contains('/ 0.5;'));
      expect(code, contains('/ 0.25;'));
    });
  });
}
