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

  group('wave generator shapes added in group 6', () {
    test('sawtooth at 0.5 Hz is about -0.5 at t = 501 ms (phase 0.25)', () {
      final s = sim(mk([n('wv', 'wave_gen', {'shape': 'sawtooth', 'frequency': 0.5, 'amplitude': 1, 'offset': 0})]));
      s.run(501);
      expect(s.valueOf('wv', 'out') as double, closeTo(-0.499, 0.01));
    });

    test('ramp rises from 0 to 1 over one period', () {
      final s = sim(mk([n('wv', 'wave_gen', {'shape': 'ramp', 'frequency': 0.5, 'amplitude': 1, 'offset': 0})]));
      s.run(501);
      expect(s.valueOf('wv', 'out') as double, closeTo(0.25, 0.01));
    });

    test('step has four levels, so phase 0.25 is the second level (-0.5)', () {
      final s = sim(mk([n('wv', 'wave_gen', {'shape': 'step', 'frequency': 0.5, 'amplitude': 1, 'offset': 0})]));
      s.run(501);
      expect(s.valueOf('wv', 'out') as double, closeTo(-0.5, 1e-9));
    });

    test('noise stays between -amplitude and +amplitude and changes from sample to sample', () {
      final s = sim(mk([n('wv', 'wave_gen', {'shape': 'noise', 'frequency': 0.5, 'amplitude': 2, 'offset': 1})]));
      final seen = <double>{};
      for (var i = 0; i < 50; i++) {
        s.run(20); // wave_gen samples every 20 ms
        final v = s.valueOf('wv', 'out') as double;
        expect(v, inInclusiveRange(-1.0, 3.0));
        seen.add(v);
      }
      expect(seen.length, greaterThan(40));
    });

    test('generated code has a branch for every shape code', () {
      final code = generateCpp(buildIR(mk([n('wv', 'wave_gen', {'shape': 'noise'})]), reg, uno));
      expect(code, contains('random(-1000, 1001)'));
      expect(code, contains('(6) == 5'));
    });
  });

  group('IIR biquad', () {
    test('default coefficients pass the input through unchanged', () {
      final inputs = SimInputs(analog: {0: 7});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('f', 'iir'),
      ], [w('a', 'value', 'f', 'in')]);
      final s = sim(p, inputs: inputs);
      s.run(10);
      expect(s.valueOf('f', 'out') as double, closeTo(7.0, 1e-9));
    });

    test('feedback a1 = -0.5 turns a unit step into 1, 1.5, 1.75 ... (gain 2)', () {
      final inputs = SimInputs(analog: {0: 1});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('f', 'iir', {'b0': 1, 'b1': 0, 'b2': 0, 'a1': -0.5, 'a2': 0}),
      ], [w('a', 'value', 'f', 'in')]);
      final s = sim(p, inputs: inputs);
      s.run(10);
      expect(s.valueOf('f', 'out') as double, closeTo(1.0, 1e-9));
      s.run(10);
      expect(s.valueOf('f', 'out') as double, closeTo(1.5, 1e-9));
      s.run(10);
      expect(s.valueOf('f', 'out') as double, closeTo(1.75, 1e-9));
    });

    test('generated code keeps two input and two output states', () {
      final code = generateCpp(buildIR(mk([n('f', 'iir')]), reg, uno));
      expect(code, contains('float f_x1 = 0.0;'));
      expect(code, contains('float f_y2 = 0.0;'));
    });
  });

  group('FIR filter', () {
    test('default taps average the last four samples (constant 4 ramps up 1, 2, 3, 4)', () {
      final inputs = SimInputs(analog: {0: 4});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('f', 'fir'),
      ], [w('a', 'value', 'f', 'in')]);
      final s = sim(p, inputs: inputs);
      final expected = [1.0, 2.0, 3.0, 4.0, 4.0];
      for (var i = 0; i < expected.length; i++) {
        s.run(10);
        expect(s.valueOf('f', 'out') as double, closeTo(expected[i], 1e-9), reason: 'sample $i');
      }
    });

    test('a single tap b0 = 1 with others 0 passes the input through', () {
      final inputs = SimInputs(analog: {0: 3});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('f', 'fir', {'b0': 1, 'b1': 0, 'b2': 0, 'b3': 0}),
      ], [w('a', 'value', 'f', 'in')]);
      final s = sim(p, inputs: inputs);
      s.run(10);
      expect(s.valueOf('f', 'out') as double, closeTo(3.0, 1e-9));
    });

    test('generated code shifts a four-sample register', () {
      final code = generateCpp(buildIR(mk([n('f', 'fir')]), reg, uno));
      expect(code, contains('f_x3 = f_x2;'));
      expect(code, contains('f_x0 = '));
    });
  });
}
