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

  group('low-pass filter', () {
    test('first sample equals the input, then moves by alpha', () {
      final inputs = SimInputs(analog: {0: 10});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('lp', 'low_pass', {'alpha': 0.2}),
      ], [w('a', 'value', 'lp', 'in')]);
      final s = sim(p, inputs: inputs);
      s.run(50); // sample at t=1: initialises to 10
      expect(s.valueOf('lp', 'out') as double, closeTo(10.0, 1e-9));
      inputs.analog[0] = 0;
      s.run(50); // sample at t=51: 10 + 0.2*(0-10) = 8
      expect(s.valueOf('lp', 'out') as double, closeTo(8.0, 1e-9));
    });

    test('generated code initialises once and uses alpha', () {
      final code = generateCpp(buildIR(mk([n('lp', 'low_pass', {'alpha': 0.25})]), reg, uno));
      expect(code, contains('bool lp_init = false;'));
      expect(code, contains('0.25'));
    });
  });

  group('wave generator', () {
    test('sine at 0.5 Hz is about +1 at the quarter cycle (t = 501 ms)', () {
      final s = sim(mk([n('wv', 'wave_gen', {'shape': 'sine', 'frequency': 0.5, 'amplitude': 1, 'offset': 0})]));
      s.run(501);
      expect(s.valueOf('wv', 'out') as double, closeTo(1.0, 0.01));
    });

    test('square and triangle shapes at the same instant', () {
      final sq = sim(mk([n('wv', 'wave_gen', {'shape': 'square', 'frequency': 0.5, 'amplitude': 2, 'offset': 1})]));
      sq.run(501);
      expect(sq.valueOf('wv', 'out'), 3.0); // +amplitude + offset
      final tr = sim(mk([n('wv', 'wave_gen', {'shape': 'triangle', 'frequency': 0.5, 'amplitude': 1, 'offset': 0})]));
      tr.run(501);
      expect(tr.valueOf('wv', 'out') as double, closeTo(0.0, 0.01)); // mid-rise of the triangle
    });

    test('generated code uses the enum shape codes', () {
      final code = generateCpp(buildIR(mk([n('wv', 'wave_gen', {'shape': 'triangle'})]), reg, uno));
      expect(code, contains('(2) == 2'));
    });
  });

  group('edge detector', () {
    test('rising edge gives one pulse lasting one sample period', () {
      final inputs = SimInputs(digital: {2: false});
      final p = mk([
        n('din', 'digital_in', {'pin': 2, 'pull': 'none'}),
        n('edge', 'edge_detector', {'mode': 'rising'}),
      ], [w('din', 'value', 'edge', 'in')]);
      final s = sim(p, inputs: inputs);
      s.run(10); // sample at t=1: input low
      expect(s.valueOf('edge', 'out'), isFalse);
      inputs.digital[2] = true;
      s.run(10); // sample at t=11: low -> high
      expect(s.valueOf('edge', 'out'), isTrue);
      s.run(10); // sample at t=21: still high, pulse ends
      expect(s.valueOf('edge', 'out'), isFalse);
    });

    test('falling edge mode fires on the high-to-low change', () {
      final inputs = SimInputs(digital: {2: true});
      final p = mk([
        n('din', 'digital_in', {'pin': 2, 'pull': 'none'}),
        n('edge', 'edge_detector', {'mode': 'falling'}),
      ], [w('din', 'value', 'edge', 'in')]);
      final s = sim(p, inputs: inputs);
      s.run(10);
      expect(s.valueOf('edge', 'out'), isFalse);
      inputs.digital[2] = false;
      s.run(10);
      expect(s.valueOf('edge', 'out'), isTrue);
    });
  });
}
