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

  Simulator sim(Project p) => Simulator.create(p, reg, uno);

  // wave_gen and fft_peak both sample every 20 ms, so fs = 50 Hz. With N = 32 the bin width is
  // 50/32 = 1.5625 Hz: a 12.5 Hz sine is exactly bin 8 and a 6.25 Hz sine is exactly bin 4.
  Project chain({required double waveHz, int n = 32}) => mk([
        n_('wg', 'wave_gen', {'shape': 'sine', 'frequency': waveHz, 'amplitude': 1, 'offset': 0}),
        n_('ff', 'fft_peak', {'n': n, 'sample_time': 0.02}),
      ], [w('wg', 'out', 'ff', 'in')]);

  group('FFT peak', () {
    test('a 12.5 Hz sine of amplitude 1 gives peak 12.5 Hz and amplitude about 1', () {
      final s = sim(chain(waveHz: 12.5));
      s.run(1000);
      expect(s.valueOf('ff', 'freq') as double, closeTo(12.5, 1e-6));
      expect(s.valueOf('ff', 'amp') as double, closeTo(1.0, 0.01));
    });

    test('a 6.25 Hz sine gives peak 6.25 Hz', () {
      final s = sim(chain(waveHz: 6.25));
      s.run(1000);
      expect(s.valueOf('ff', 'freq') as double, closeTo(6.25, 1e-6));
      expect(s.valueOf('ff', 'amp') as double, closeTo(1.0, 0.01));
    });

    test('a constant input has no peak (0 Hz, 0 amplitude)', () {
      final p = mk([
        n_('c', 'constant', {'value': 3}),
        n_('ff', 'fft_peak', {'n': 32, 'sample_time': 0.02}),
      ], [w('c', 'value', 'ff', 'in')]);
      final s = sim(p);
      s.run(1000);
      expect(s.valueOf('ff', 'freq') as double, 0.0);
      expect(s.valueOf('ff', 'amp') as double, closeTo(0.0, 1e-9));
    });

    test('outputs are zero before the first window and held after it', () {
      final s = sim(chain(waveHz: 12.5));
      s.run(300);
      expect(s.valueOf('ff', 'freq') as double, 0.0);
      s.run(1000);
      expect(s.valueOf('ff', 'freq') as double, closeTo(12.5, 1e-6));
    });

    test('validation: n must be a power of 2 from 8 to 64', () {
      List<String> codes(int size) => validate(mk([n_('ff', 'fft_peak', {'n': size})]), reg, uno).errors.map((d) => d.code).toList();
      expect(codes(12), contains('param_range'));
      expect(codes(128), contains('param_range'));
      expect(codes(4), contains('param_range'));
      expect(codes(16), isEmpty);
    });

    test('Hann window: a 12.5 Hz sine keeps amplitude about 1 (coherent-gain correction) and the same peak', () {
      final p = mk([
        n_('wg', 'wave_gen', {'shape': 'sine', 'frequency': 12.5, 'amplitude': 1, 'offset': 0}),
        n_('ff', 'fft_peak', {'n': 32, 'sample_time': 0.02, 'hann': true}),
      ], [w('wg', 'out', 'ff', 'in')]);
      final s = sim(p);
      s.run(1000);
      expect(s.valueOf('ff', 'freq') as double, closeTo(12.5, 1e-6));
      expect(s.valueOf('ff', 'amp') as double, closeTo(1.0, 0.02));
    });

    test('Hann window: an off-bin sine (13.5 Hz) is still found within one bin, with and without the window', () {
      for (final hann in [false, true]) {
        final p = mk([
          n_('wg', 'wave_gen', {'shape': 'sine', 'frequency': 13.5, 'amplitude': 1, 'offset': 0}),
          n_('ff', 'fft_peak', {'n': 32, 'sample_time': 0.02, 'hann': hann}),
        ], [w('wg', 'out', 'ff', 'in')]);
        final s = sim(p);
        s.run(1000);
        expect((s.valueOf('ff', 'freq') as double) - 13.5, closeTo(0, 1.5625), reason: 'hann=$hann');
      }
    });

    test('generated code has the bit reversal, the butterflies and the window size', () {
      final code = generateCpp(buildIR(mk([n_('ff', 'fft_peak', {'n': 32, 'sample_time': 0.02})]), reg, uno));
      expect(code, contains('float ff_re[32];'));
      expect(code, contains('if (ff_cnt >= 32)'));
      expect(code, contains('for (int len_ = 2; len_ <= 32; len_ <<= 1)'));
      expect(code, contains('bk_ * 1000.0 / (20 * 32)'));
      expect(code, contains('if (false) { for (int k_ = 0; k_ < 32; k_++)'));
      expect(code, contains('0.5f * (1.0f - cos(6.28318530718f * k_ / 32))'));
    });
    test('generated code with hann: true enables the window branch and the 4/N amplitude', () {
      final code = generateCpp(buildIR(mk([n_('ff', 'fft_peak', {'n': 32, 'sample_time': 0.02, 'hann': true})]), reg, uno));
      expect(code, contains('if (true) { for (int k_ = 0; k_ < 32; k_++)'));
      expect(code, contains('(true ? 4.0 : 2.0)'));
    });
  });
}

// Short alias so the node lines stay readable inside the test.
Map<String, dynamic> n_(String id, String block, [Map<String, dynamic>? params]) =>
    {'id': id, 'block': block, if (params != null) 'params': params};
