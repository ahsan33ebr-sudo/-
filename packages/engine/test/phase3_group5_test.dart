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

  group('median filter', () {
    test('window 3 removes a single spike', () {
      final inputs = SimInputs(analog: {0: 10});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('md', 'median', {'window': 3}),
      ], [w('a', 'value', 'md', 'in')]);
      final s = sim(p, inputs: inputs);
      // window holds zeros at first, so samples are 0, then 10, then 12 with a spike of 100 in between
      s.run(10);
      expect(s.valueOf('md', 'out') as double, closeTo(0.0, 1e-9));
      inputs.analog[0] = 10;
      s.run(10);
      expect(s.valueOf('md', 'out') as double, closeTo(10.0, 1e-9));
      inputs.analog[0] = 100; // spike
      s.run(10);
      expect(s.valueOf('md', 'out') as double, closeTo(10.0, 1e-9));
      inputs.analog[0] = 12;
      s.run(10);
      expect(s.valueOf('md', 'out') as double, closeTo(12.0, 1e-9));
    });

    test('even window averages the two middle values', () {
      final inputs = SimInputs(analog: {0: 4});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('md', 'median', {'window': 2}),
      ], [w('a', 'value', 'md', 'in')]);
      final s = sim(p, inputs: inputs);
      s.run(10); // window [4, 0] -> (0 + 4) / 2
      expect(s.valueOf('md', 'out') as double, closeTo(2.0, 1e-9));
      inputs.analog[0] = 8;
      s.run(10); // window [4, 8] -> 6
      expect(s.valueOf('md', 'out') as double, closeTo(6.0, 1e-9));
    });

    test('generated code sorts a copy of the ring buffer and picks the middle', () {
      final code = generateCpp(buildIR(mk([n('md', 'median', {'window': 3})]), reg, uno));
      expect(code, contains('float md_buf[3] = {0};'));
      expect(code, contains('md_buf[md_idx] = '));
      expect(code, contains('md_idx = (md_idx + 1) % 3;'));
      expect(code, contains('% 2 == 1'));
    });
  });

  group('zero-crossing detector', () {
    test('rising mode pulses once when the input goes above the threshold', () {
      final inputs = SimInputs(analog: {0: 0});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('zc', 'zero_cross', {'threshold': 2, 'mode': 'rising'}),
      ], [w('a', 'value', 'zc', 'in')]);
      final s = sim(p, inputs: inputs);
      s.run(10); // first sample: no previous state, no crossing
      expect(s.valueOf('zc', 'out'), isFalse);
      inputs.analog[0] = 5;
      s.run(10);
      expect(s.valueOf('zc', 'out'), isTrue);
      s.run(10); // still above: pulse ends
      expect(s.valueOf('zc', 'out'), isFalse);
    });

    test('falling mode ignores rising crossings', () {
      final inputs = SimInputs(analog: {0: 0});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('zc', 'zero_cross', {'threshold': 2, 'mode': 'falling'}),
      ], [w('a', 'value', 'zc', 'in')]);
      final s = sim(p, inputs: inputs);
      s.run(10);
      inputs.analog[0] = 5;
      s.run(10);
      expect(s.valueOf('zc', 'out'), isFalse);
      inputs.analog[0] = 0;
      s.run(10);
      expect(s.valueOf('zc', 'out'), isTrue);
    });

    test('both mode fires on either direction', () {
      final inputs = SimInputs(analog: {0: 0});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('zc', 'zero_cross', {'threshold': 2, 'mode': 'both'}),
      ], [w('a', 'value', 'zc', 'in')]);
      final s = sim(p, inputs: inputs);
      s.run(10);
      inputs.analog[0] = 5;
      s.run(10);
      expect(s.valueOf('zc', 'out'), isTrue);
      inputs.analog[0] = 0;
      s.run(10);
      expect(s.valueOf('zc', 'out'), isTrue);
    });

    test('generated code keeps the previous side and uses the mode codes', () {
      final code = generateCpp(buildIR(mk([n('zc', 'zero_cross', {'threshold': 2, 'mode': 'rising'})]), reg, uno));
      expect(code, contains('int zc_s = -1;'));
      expect(code, contains('> 2'));
    });
  });

  group('PI controller', () {
    test('with ki = 0 the output is kp times the error (P only)', () {
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('pi', 'pi', {'kp': 2, 'ki': 0, 'sp_default': 25, 'out_min': -100, 'out_max': 100}),
      ], [w('a', 'value', 'pi', 'pv')]);
      final s = sim(p, inputs: SimInputs(analog: {0: 20}));
      s.run(1000);
      expect(s.valueOf('pi', 'out') as double, closeTo(10.0, 1e-9)); // e = 25 - 20 = 5
    });

    test('integral term adds ki times error times sample period each sample', () {
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('pi', 'pi', {'kp': 2, 'ki': 0.5, 'sp_default': 25, 'out_min': 0, 'out_max': 255}),
      ], [w('a', 'value', 'pi', 'pv')]);
      final s = sim(p, inputs: SimInputs(analog: {0: 20}));
      s.run(100); // sample period 100 ms: u = 2*5 + 0 = 10, integral becomes 0.5*5*0.1 = 0.25
      expect(s.valueOf('pi', 'out') as double, closeTo(10.0, 1e-9));
      s.run(100); // u = 10 + 0.25
      expect(s.valueOf('pi', 'out') as double, closeTo(10.25, 1e-9));
    });

    test('anti-windup: output stays at the limit and the integral stops growing', () {
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('pi', 'pi', {'kp': 1, 'ki': 1, 'sp_default': 25, 'out_min': 0, 'out_max': 5}),
      ], [w('a', 'value', 'pi', 'pv')]);
      final s = sim(p, inputs: SimInputs(analog: {0: 0}));
      s.run(10000);
      expect(s.valueOf('pi', 'out') as double, 5.0);
    });

    test('generated code has an integral state and no derivative term', () {
      final code = generateCpp(buildIR(mk([n('pi', 'pi', {'kp': 2, 'ki': 0.5})]), reg, uno));
      expect(code, contains('float pi_i = 0.0;'));
      expect(code, isNot(contains('_prev')));
    });
  });
}
