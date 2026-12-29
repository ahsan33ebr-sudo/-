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

  Simulator feedSeq(String block, Map<String, dynamic> params, List<double> xs) {
    final inputs = SimInputs(analog: {0: xs.first});
    final p = mk([
      n('a', 'analog_in', {'pin': 0}),
      n('r', block, params),
    ], [w('a', 'value', 'r', 'in')]);
    final s = sim(p, inputs: inputs);
    for (final x in xs) {
      inputs.analog[0] = x;
      s.run(10);
    }
    return s;
  }

  group('linear regression', () {
    test('inputs 1..5 with window 5 give slope 1, intercept 0 and prediction 6', () {
      final xs = [1.0, 2.0, 3.0, 4.0, 5.0];
      expect(feedSeq('linreg', {'mode': 'slope', 'window': 5}, xs).valueOf('r', 'out') as double, closeTo(1.0, 1e-9));
      expect(feedSeq('linreg', {'mode': 'intercept', 'window': 5}, xs).valueOf('r', 'out') as double, closeTo(1.0, 1e-9)); // value at x = 0 is 1
      expect(feedSeq('linreg', {'mode': 'predict', 'window': 5}, xs).valueOf('r', 'out') as double, closeTo(6.0, 1e-9));
    });

    test('a constant input has zero slope', () {
      final s = feedSeq('linreg', {'mode': 'slope', 'window': 4}, [7, 7, 7, 7, 7]);
      expect(s.valueOf('r', 'out') as double, closeTo(0.0, 1e-9));
    });

    test('the window slides: only the last five samples count', () {
      // last five: 3,4,5,6,7 -> slope 1
      final s = feedSeq('linreg', {'mode': 'slope', 'window': 5}, [100, 0, 3, 4, 5, 6, 7]);
      expect(s.valueOf('r', 'out') as double, closeTo(1.0, 1e-9));
    });

    test('generated code walks the ring buffer from the oldest sample', () {
      final code = generateCpp(buildIR(mk([n('r', 'linreg', {'mode': 'slope', 'window': 5})]), reg, uno));
      expect(code, contains('float r_buf[5] = {0};'));
      expect(code, contains('(r_idx + i_) % 5'));
    });
  });

  group('two-point interpolation', () {
    test('ADC 511.5 on a 0..1023 to 0..100 map gives 50', () {
      final s = feedSeq('interp', {'x0': 0, 'y0': 0, 'x1': 1023, 'y1': 100}, [511.5]);
      expect(s.valueOf('r', 'out') as double, closeTo(50.0, 1e-9));
    });

    test('clamp mode holds the output at the end points', () {
      final s = feedSeq('interp', {'x0': 0, 'y0': 0, 'x1': 1023, 'y1': 100, 'range': 'clamp'}, [2000]);
      expect(s.valueOf('r', 'out') as double, closeTo(100.0, 1e-9));
    });

    test('extrapolate mode extends the line beyond the range', () {
      // analog_in tops out at 1023, so use a map whose end point is below that: x0=100 -> 0, x1=900 -> 100
      final s = feedSeq('interp', {'x0': 100, 'y0': 0, 'x1': 900, 'y1': 100, 'range': 'extrapolate'}, [1000]);
      expect(s.valueOf('r', 'out') as double, closeTo(112.5, 1e-9));
    });

    test('equal x points give y0 instead of a division by zero', () {
      final s = feedSeq('interp', {'x0': 5, 'y0': 9, 'x1': 5, 'y1': 100}, [3]);
      expect(s.valueOf('r', 'out') as double, closeTo(9.0, 1e-9));
    });
  });

  group('random number', () {
    test('values stay between the bounds and vary', () {
      final p = mk([n('r', 'random_num', {'lo': 10, 'hi': 20})]);
      final s = sim(p);
      final seen = <double>{};
      for (var i = 0; i < 40; i++) {
        s.run(100); // sample period 100 ms
        final v = s.valueOf('r', 'out') as double;
        expect(v, inInclusiveRange(10.0, 20.0));
        seen.add(v);
      }
      expect(seen.length, greaterThan(20));
    });

    test('generated code scales random(0, 1001) into the bounds', () {
      final code = generateCpp(buildIR(mk([n('r', 'random_num', {'lo': 0, 'hi': 100})]), reg, uno));
      expect(code, contains('random(0, 1001)'));
    });
  });
}
