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

  // wave_gen (sine) -> goertzel. Both sample every 20 ms (50 Hz). A 100-sample window is 2 s,
  // so a 5 Hz sine has exactly 10 whole cycles in it and the 10 Hz bin sees nothing.
  Project chain({required double waveHz, required double target, int window = 100}) => mk([
        n('wg', 'wave_gen', {'shape': 'sine', 'frequency': waveHz, 'amplitude': 1, 'offset': 0}),
        n('gz', 'goertzel', {'freq': target, 'n': window, 'sample_time': 0.02}),
      ], [w('wg', 'out', 'gz', 'in')]);

  group('Goertzel frequency detector', () {
    test('a 5 Hz sine of amplitude 1 is measured as about 1 at 5 Hz', () {
      final s = sim(chain(waveHz: 5, target: 5));
      s.run(3000);
      expect(s.valueOf('gz', 'out') as double, closeTo(1.0, 0.02));
    });

    test('a 5 Hz sine gives almost nothing at 10 Hz (whole cycles in the window)', () {
      final s = sim(chain(waveHz: 5, target: 10));
      s.run(3000);
      expect(s.valueOf('gz', 'out') as double, lessThan(0.02));
    });

    test('a 5 Hz sine is only weakly seen at 4 Hz (not a whole number of cycles)', () {
      final s = sim(chain(waveHz: 5, target: 4));
      s.run(3000);
      expect(s.valueOf('gz', 'out') as double, lessThan(0.3));
    });

    test('a constant input has no 5 Hz amplitude', () {
      final p = mk([
        n('c', 'constant', {'value': 3}),
        n('gz', 'goertzel', {'freq': 5, 'n': 100, 'sample_time': 0.02}),
      ], [w('c', 'value', 'gz', 'in')]);
      final s = sim(p);
      s.run(3000);
      expect(s.valueOf('gz', 'out') as double, closeTo(0.0, 1e-6));
    });

    test('the output is zero before the first window and held between windows', () {
      final s = sim(chain(waveHz: 5, target: 5));
      s.run(1000);
      expect(s.valueOf('gz', 'out') as double, 0.0);
      s.run(2000);
      expect(s.valueOf('gz', 'out') as double, closeTo(1.0, 0.02));
    });

    test('validation: a frequency above half the sample rate and a window outside 8..200 are errors', () {
      final high = mk([n('gz', 'goertzel', {'freq': 30, 'n': 40, 'sample_time': 0.02})]);
      expect(validate(high, reg, uno).errors.map((d) => d.code), contains('param_range'));
      final short = mk([n('gz', 'goertzel', {'freq': 5, 'n': 5, 'sample_time': 0.02})]);
      expect(validate(short, reg, uno).errors.map((d) => d.code), contains('param_range'));
      final ok = mk([n('gz', 'goertzel', {'freq': 5, 'n': 40, 'sample_time': 0.02})]);
      expect(validate(ok, reg, uno).errors, isEmpty);
    });

    test('generated code has the per-sample recursion and the window check', () {
      final code = generateCpp(buildIR(mk([
        n('gz', 'goertzel', {'freq': 5, 'n': 40, 'sample_time': 0.02}),
      ]), reg, uno));
      expect(code, contains('int gz_cnt = 0;'));
      expect(code, contains('if (gz_cnt >= 40)'));
      expect(code, contains('2.0 * sqrt(pw_) / 40'));
    });
  });
}
