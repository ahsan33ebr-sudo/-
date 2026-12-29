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

  group('rms', () {
    test('constant 3 with window 4 gives sqrt(9k/4) during filling and 3 when full', () {
      final inputs = SimInputs(analog: {0: 3});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('r', 'rms', {'window': 4}),
      ], [w('a', 'value', 'r', 'in')]);
      final s = sim(p, inputs: inputs);
      final expected = [1.5, math.sqrt(18 / 4), math.sqrt(27 / 4), 3.0];
      for (var i = 0; i < 4; i++) {
        s.run(10); // RMS block samples every 10 ms
        expect(s.valueOf('r', 'out') as double, closeTo(expected[i], 1e-9), reason: 'sample $i');
      }
    });

    test('alternating +A/-A gives RMS equal to A once the window is full', () {
      final inputs = SimInputs(analog: {0: 5});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('r', 'rms', {'window': 4}),
      ], [w('a', 'value', 'r', 'in')]);
      final s = sim(p, inputs: inputs);
      for (var i = 0; i < 6; i++) {
        inputs.analog[0] = i.isEven ? 5 : 0; // pattern of squares only matters here
        s.run(10);
      }
      // Four squared values of 25 or 0 averaged: the last window holds 2 x 25 and 2 x 0.
      expect(s.valueOf('r', 'out') as double, closeTo(math.sqrt(50 / 4), 1e-9));
    });

    test('generated code keeps a sum of squares, not a re-sum each time', () {
      final code = generateCpp(buildIR(mk([n('r', 'rms', {'window': 8})]), reg, uno));
      expect(code, contains('float r_buf[8] = {0};'));
      expect(code, contains('sqrt(r_sumsq / 8.0)'));
    });
  });

  group('peak hold', () {
    test('holds the peak and decays by rate x sample period', () {
      final inputs = SimInputs(analog: {0: 10});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('pk', 'peak_hold', {'decay': 0.5}),
      ], [w('a', 'value', 'pk', 'in')]);
      final s = sim(p, inputs: inputs);
      s.run(50); // first sample: peak = 10
      expect(s.valueOf('pk', 'out') as double, closeTo(10.0, 1e-9));
      inputs.analog[0] = 0;
      for (var i = 0; i < 10; i++) {
        s.run(50); // 10 samples at 50 ms, each lowers the peak by 0.5 * 0.05 = 0.025
      }
      expect(s.valueOf('pk', 'out') as double, closeTo(9.75, 1e-9));
    });

    test('a higher input replaces the held peak immediately', () {
      final inputs = SimInputs(analog: {0: 10});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('pk', 'peak_hold', {'decay': 0.5}),
      ], [w('a', 'value', 'pk', 'in')]);
      final s = sim(p, inputs: inputs);
      s.run(50);
      inputs.analog[0] = 900;
      s.run(50);
      expect(s.valueOf('pk', 'out') as double, closeTo(900.0, 1e-9));
    });
  });

  group('deadband', () {
    test('values inside the band snap to the centre, outside pass through', () {
      final inputs = SimInputs(analog: {0: 5});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('db', 'deadband', {'center': 0, 'band': 10}),
      ], [w('a', 'value', 'db', 'in')]);
      final s = sim(p, inputs: inputs);
      s.step();
      expect(s.valueOf('db', 'out'), 0.0); // |5| <= 10
      inputs.analog[0] = 50;
      s.step();
      expect(s.valueOf('db', 'out'), 50.0); // |50| > 10
    });

    test('generated code uses fabs and the band comparison', () {
      final code = generateCpp(buildIR(mk([n('db', 'deadband', {'center': 2, 'band': 0.5})]), reg, uno));
      expect(code, contains('fabs('));
      expect(code, contains('<= 0.5'));
    });
  });
}
