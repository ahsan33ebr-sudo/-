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

  group('window statistics', () {
    Simulator feed(String mode, List<double> xs) {
      final inputs = SimInputs(analog: {0: xs.first});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('ws', 'window_stats', {'mode': mode, 'window': 4}),
      ], [w('a', 'value', 'ws', 'in')]);
      final s = sim(p, inputs: inputs);
      for (final x in xs) {
        inputs.analog[0] = x;
        s.run(10);
      }
      return s;
    }

    test('mean of 1, 2, 3, 4 over a window of 4 is 2.5', () {
      final s = feed('mean', [1, 2, 3, 4]);
      expect(s.valueOf('ws', 'out') as double, closeTo(2.5, 1e-9));
    });

    test('population variance of 1, 2, 3, 4 is 1.25 and std dev is sqrt(1.25)', () {
      expect(feed('variance', [1, 2, 3, 4]).valueOf('ws', 'out') as double, closeTo(1.25, 1e-9));
      expect(feed('stddev', [1, 2, 3, 4]).valueOf('ws', 'out') as double, closeTo(math.sqrt(1.25), 1e-9));
    });

    test('a constant input has zero variance once the window is full', () {
      expect(feed('variance', [6, 6, 6, 6, 6]).valueOf('ws', 'out') as double, closeTo(0.0, 1e-9));
    });

    test('the window slides: only the last four samples count', () {
      // after 1,2,3,4,10 the window holds 2,3,4,10 -> mean 4.75
      expect(feed('mean', [1, 2, 3, 4, 10]).valueOf('ws', 'out') as double, closeTo(4.75, 1e-9));
    });

    test('generated code computes the mean in a loop and uses the mode codes', () {
      final code = generateCpp(buildIR(mk([n('ws', 'window_stats', {'mode': 'stddev', 'window': 4})]), reg, uno));
      expect(code, contains('float ws_buf[4] = {0};'));
      expect(code, contains('sqrt(v_)'));
    });
  });
}
