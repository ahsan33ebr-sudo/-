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

  group('lookup table', () {
    test('an ADC count between two points is interpolated: 256 on 0..512 gives 12.5', () {
      final inputs = SimInputs(analog: {0: 256});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('lk', 'lookup_table'),
      ], [w('a', 'value', 'lk', 'in')]);
      final s = sim(p, inputs: inputs);
      s.run(10);
      expect(s.valueOf('lk', 'out') as double, closeTo(12.5, 1e-9));
    });

    test('a point exactly on a breakpoint returns its y value', () {
      final inputs = SimInputs(analog: {0: 512});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('lk', 'lookup_table'),
      ], [w('a', 'value', 'lk', 'in')]);
      final s = sim(p, inputs: inputs);
      s.run(10);
      expect(s.valueOf('lk', 'out') as double, closeTo(25.0, 1e-9));
    });

    test('inputs outside the table are clamped to the end values', () {
      final inputs = SimInputs(analog: {0: 2000});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('lk', 'lookup_table'),
      ], [w('a', 'value', 'lk', 'in')]);
      final s = sim(p, inputs: inputs);
      s.run(10);
      expect(s.valueOf('lk', 'out') as double, closeTo(100.0, 1e-9));
      inputs.analog[0] = -5;
      s.run(10);
      expect(s.valueOf('lk', 'out') as double, closeTo(0.0, 1e-9));
    });

    test('a custom multi-segment table uses the right segment: 55 on xs 0,10,100 and ys 0,1,50 gives 25.5', () {
      final inputs = SimInputs(analog: {0: 55});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('lk', 'lookup_table', {'xs': '0, 10, 100', 'ys': '0, 1, 50'}),
      ], [w('a', 'value', 'lk', 'in')]);
      final s = sim(p, inputs: inputs);
      s.run(10);
      expect(s.valueOf('lk', 'out') as double, closeTo(25.5, 1e-9));
    });

    test('codegen emits the table as constant arrays and a segment search', () {
      final code = generateCpp(buildIR(mk([
        n('lk', 'lookup_table', {'xs': '0, 512, 1023', 'ys': '0, 25, 100'}),
      ]), reg, uno));
      expect(code, contains('const float lk_xs[] = {0.0, 512.0, 1023.0};'));
      expect(code, contains('const float lk_ys[] = {0.0, 25.0, 100.0};'));
      expect(code, contains('sizeof(lk_xs)'));
    });

    test('validation rejects a non-increasing xs', () {
      final p = mk([n('lk', 'lookup_table', {'xs': '0, 10, 5', 'ys': '0, 1, 2'})]);
      expect(validate(p, reg, uno).errors.map((d) => d.code), contains('param_range'));
    });

    test('validation rejects xs and ys of different lengths', () {
      final p = mk([n('lk', 'lookup_table', {'xs': '0, 10, 20', 'ys': '0, 1'})]);
      expect(validate(p, reg, uno).errors.map((d) => d.code), contains('param_range'));
    });

    test('validation rejects text that is not a number list', () {
      final p = mk([n('lk', 'lookup_table', {'xs': '0, abc', 'ys': '0, 1'})]);
      expect(validate(p, reg, uno).errors.map((d) => d.code), contains('param_type'));
    });
  });
}
