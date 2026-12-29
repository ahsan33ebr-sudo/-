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

  Simulator sim(Project p) => Simulator.create(p, reg, uno);

  // Rules depend on e only: e = -1 gives 0, e = 1 gives 10.
  const onlyE = {'ce': '-1, 1', 'cd': '-1, 1', 'rules': '0, 0, 10, 10'};

  group('fuzzy controller, two inputs', () {
    test('at e = 0 (halfway between the sets) the output is 5 whatever de is', () {
      final s = sim(mk([n('f', 'fuzzy2', {...onlyE, 'e_default': 0, 'de_default': 0.7})]));
      s.run(10);
      expect(s.valueOf('f', 'out') as double, closeTo(5.0, 1e-9));
    });

    test('e = 0.5 weights the upper set 0.75 and gives 7.5', () {
      final s = sim(mk([n('f', 'fuzzy2', {...onlyE, 'e_default': 0.5, 'de_default': -1})]));
      s.run(10);
      expect(s.valueOf('f', 'out') as double, closeTo(7.5, 1e-9));
    });

    test('an input beyond the outer set is clamped: e = 5 gives 10', () {
      final s = sim(mk([n('f', 'fuzzy2', {...onlyE, 'e_default': 5, 'de_default': 0})]));
      s.run(10);
      expect(s.valueOf('f', 'out') as double, closeTo(10.0, 1e-9));
    });

    test('a single active corner rule is averaged: only e = 1, de = 1 has a value of 10, so (0, 0) gives 2.5', () {
      final rules = {'ce': '-1, 1', 'cd': '-1, 1', 'rules': '0, 0, 0, 10'};
      final a = sim(mk([n('f', 'fuzzy2', {...rules, 'e_default': 1, 'de_default': 1})]));
      a.run(10);
      expect(a.valueOf('f', 'out') as double, closeTo(10.0, 1e-9));
      final b = sim(mk([n('f', 'fuzzy2', {...rules, 'e_default': 0, 'de_default': 0})]));
      b.run(10);
      expect(b.valueOf('f', 'out') as double, closeTo(2.5, 1e-9));
    });

    test('the output is always inside the range of the rule values', () {
      const rules = {'ce': '-1, 0, 1', 'cd': '-1, 0, 1', 'rules': '-3, -1, 0, -1, 0, 1, 0, 1, 3'};
      for (final e in [-2.0, -0.7, -0.1, 0.0, 0.3, 0.9, 2.0]) {
        for (final de in [-2.0, -0.5, 0.0, 0.6, 2.0]) {
          final s = sim(mk([n('f', 'fuzzy2', {...rules, 'e_default': e, 'de_default': de})]));
          s.run(10);
          final v = s.valueOf('f', 'out') as double;
          expect(v, inInclusiveRange(-3.0, 3.0));
        }
      }
    });

    test('generated code has the set centres and the rule table', () {
      final code = generateCpp(buildIR(mk([n('f', 'fuzzy2', onlyE)]), reg, uno));
      expect(code, contains('const float f_ce[] = {-1.0, 1.0};'));
      expect(code, contains('const float f_r[] = {0.0, 0.0, 10.0, 10.0};'));
      expect(code, contains('float w_'));
    });

    test('validation: rule count must equal len(ce) × len(cd)', () {
      final p = mk([n('f', 'fuzzy2', {'ce': '-1, 1', 'cd': '-1, 0, 1', 'rules': '0, 0, 10, 10'})]);
      expect(validate(p, reg, uno).errors.map((d) => d.code), contains('param_range'));
    });

    test('validation: centres must be increasing and there must be at least 2', () {
      final p1 = mk([n('f', 'fuzzy2', {'ce': '1, -1', 'cd': '-1, 1', 'rules': '0, 0, 10, 10'})]);
      expect(validate(p1, reg, uno).errors.map((d) => d.code), contains('param_range'));
      final p2 = mk([n('f', 'fuzzy2', {'ce': '0', 'cd': '-1, 1', 'rules': '0, 10'})]);
      expect(validate(p2, reg, uno).errors.map((d) => d.code), contains('param_range'));
    });
  });
}
