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

  group('state space with N states', () {
    test('three decoupled states with input 1 settle at 6 (each x = 2, y = 3x)', () {
      final inputs = SimInputs(analog: {0: 1});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('ss', 'state_space_n', {'a': '0.5, 0, 0, 0, 0.5, 0, 0, 0, 0.5', 'b': '1, 1, 1', 'c': '1, 1, 1', 'd': 0}),
      ], [w('a', 'value', 'ss', 'in')]);
      final s = sim(p, inputs: inputs);
      s.run(3000);
      expect(s.valueOf('ss', 'out') as double, closeTo(6.0, 1e-6));
    });

    test('with two states it matches state_space2 sample by sample', () {
      final inputs = SimInputs(analog: {0: 1});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('s2', 'state_space2', {'a11': 0.5, 'a12': 0.1, 'a21': 0, 'a22': 0.3, 'b1': 1, 'b2': 0.5, 'c1': 1, 'c2': 0.2, 'd': 0.1}),
        n('sn', 'state_space_n', {'a': '0.5, 0.1, 0, 0.3', 'b': '1, 0.5', 'c': '1, 0.2', 'd': 0.1}),
      ], [w('a', 'value', 's2', 'in'), w('a', 'value', 'sn', 'in')]);
      final s = sim(p, inputs: inputs);
      for (var k = 0; k < 40; k++) {
        s.run(10);
        expect(s.valueOf('sn', 'out') as double, closeTo(s.valueOf('s2', 'out') as double, 1e-12));
      }
    });

    test('a mismatched matrix size is a validation error', () {
      final p = mk([n('ss', 'state_space_n', {'a': '1, 0, 0, 1', 'b': '1, 0, 0', 'c': '1, 0, 0', 'd': 0})]);
      expect(validate(p, reg, uno).errors.map((d) => d.code), contains('param_range'));
    });

    test('more than 8 states is a validation error', () {
      final ones = List.filled(9, '1').join(',');
      final a = List.filled(81, '0').join(',');
      final p = mk([n('ss', 'state_space_n', {'a': a, 'b': ones, 'c': ones, 'd': 0})]);
      expect(validate(p, reg, uno).errors.map((d) => d.code), contains('param_range'));
    });

    test('generated code declares the state array and the matrices', () {
      final code = generateCpp(buildIR(mk([
        n('ss', 'state_space_n', {'a': '0.5, 0, 0, 0.5', 'b': '1, 0', 'c': '1, 0', 'd': 0}),
      ]), reg, uno));
      expect(code, contains('float ss_x[2] = {0};'));
      expect(code, contains('const float ss_A[] = {0.5, 0.0, 0.0, 0.5};'));
      expect(code, contains('const float ss_B[] = {1.0, 0.0};'));
    });
  });
}
