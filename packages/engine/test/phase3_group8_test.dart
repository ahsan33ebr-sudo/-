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

  // Feeds sin(2 pi f t) + offset at 100 Hz (one sample per run(10)) and returns the output after [skip] samples.
  List<double> runSine(String type, double f, double offset, {double q = 0.707, int skip = 300, int count = 100}) {
    final inputs = SimInputs(analog: {0: offset});
    final p = mk([
      n('a', 'analog_in', {'pin': 0}),
      n('fp', 'filter_preset', {'ftype': type, 'cutoff': f, 'q': q}),
    ], [w('a', 'value', 'fp', 'in')]);
    final s = sim(p, inputs: inputs);
    final out = <double>[];
    for (var k = 0; k < skip + count; k++) {
      inputs.analog[0] = offset + math.sin(2 * math.pi * f * k / 100.0);
      s.run(10);
      if (k >= skip) out.add(s.valueOf('fp', 'out') as double);
    }
    return out;
  }

  group('preset filter', () {
    test('low-pass passes DC: a constant 1 settles to 1', () {
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('fp', 'filter_preset', {'ftype': 'lowpass', 'cutoff': 5, 'q': 0.707}),
      ], [w('a', 'value', 'fp', 'in')]);
      final inputs = SimInputs(analog: {0: 1});
      final s = sim(p, inputs: inputs);
      for (var i = 0; i < 300; i++) {
        s.run(10);
      }
      expect(s.valueOf('fp', 'out') as double, closeTo(1.0, 1e-3));
    });

    test('high-pass blocks DC: a constant 1 settles to 0', () {
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('fp', 'filter_preset', {'ftype': 'highpass', 'cutoff': 5, 'q': 0.707}),
      ], [w('a', 'value', 'fp', 'in')]);
      final inputs = SimInputs(analog: {0: 1});
      final s = sim(p, inputs: inputs);
      for (var i = 0; i < 300; i++) {
        s.run(10);
      }
      expect(s.valueOf('fp', 'out') as double, closeTo(0.0, 1e-3));
    });

    test('band-pass at its centre frequency keeps a sine of amplitude 1 and blocks the DC offset', () {
      final out = runSine('bandpass', 10, 2);
      final peak = out.map((v) => v.abs()).reduce(math.max);
      expect(peak, inInclusiveRange(0.9, 1.1));
    });

    test('notch at 10 Hz removes a 10 Hz sine and passes the DC offset', () {
      final out = runSine('notch', 10, 2);
      for (final v in out) {
        expect((v - 2.0).abs(), lessThan(0.05));
      }
    });

    test('generated code computes the coefficients once and clamps the cutoff to 0.49 of the sample rate', () {
      final code = generateCpp(buildIR(mk([n('fp', 'filter_preset', {'ftype': 'notch', 'cutoff': 50})]), reg, uno));
      expect(code, contains('if (!fp_ok)'));
      expect(code, contains('fmin('));
      expect(code, contains('0.49 *'));
    });
  });
}
