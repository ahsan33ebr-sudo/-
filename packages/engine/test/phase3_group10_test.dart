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

  group('1-D Kalman filter', () {
    test('first sample is taken as the estimate; second sample uses gain P/(P+R)', () {
      final inputs = SimInputs(analog: {0: 0});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('kf', 'kalman1d', {'q': 0.01, 'r': 0.1}),
      ], [w('a', 'value', 'kf', 'in')]);
      final s = sim(p, inputs: inputs);
      s.run(10);
      expect(s.valueOf('kf', 'out') as double, closeTo(0.0, 1e-9));
      inputs.analog[0] = 1;
      s.run(10);
      expect(s.valueOf('kf', 'out') as double, closeTo(1.01 / 1.11, 1e-9));
    });

    test('a constant measurement is reached after many samples', () {
      final inputs = SimInputs(analog: {0: 5});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('kf', 'kalman1d'),
      ], [w('a', 'value', 'kf', 'in')]);
      final s = sim(p, inputs: inputs);
      for (var i = 0; i < 200; i++) {
        s.run(10);
      }
      expect(s.valueOf('kf', 'out') as double, closeTo(5.0, 1e-6));
    });

    test('a larger R smooths more: the estimate moves less on a single jump', () {
      double after(double r) {
        final inputs = SimInputs(analog: {0: 0});
        final p = mk([
          n('a', 'analog_in', {'pin': 0}),
          n('kf', 'kalman1d', {'q': 0.01, 'r': r}),
        ], [w('a', 'value', 'kf', 'in')]);
        final s = sim(p, inputs: inputs);
        s.run(10);
        inputs.analog[0] = 10;
        s.run(10);
        return s.valueOf('kf', 'out') as double;
      }
      expect(after(10), lessThan(after(0.1)));
    });

    test('generated code keeps the estimate and its variance as state', () {
      final code = generateCpp(buildIR(mk([n('kf', 'kalman1d')]), reg, uno));
      expect(code, contains('float kf_p = 1.0;'));
      expect(code, contains('float k_ = kf_p / (kf_p + 0.1);'));
      expect(code, contains('} else {'));
    });
  });

  group('debounce', () {
    test('a bounce shorter than the stable time does not change the output', () {
      final inputs = SimInputs(digital: {2: false});
      final p = mk([
        n('din', 'digital_in', {'pin': 2, 'pull': 'none'}),
        n('db', 'debounce', {'time_ms': 50}),
      ], [w('din', 'value', 'db', 'in')]);
      final s = sim(p, inputs: inputs);
      s.run(10);
      inputs.digital[2] = true;
      s.run(10);
      inputs.digital[2] = false;
      for (var i = 0; i < 10; i++) {
        s.run(10);
      }
      expect(s.valueOf('db', 'out'), isFalse);
    });

    test('a press held longer than the stable time turns the output on', () {
      final inputs = SimInputs(digital: {2: false});
      final p = mk([
        n('din', 'digital_in', {'pin': 2, 'pull': 'none'}),
        n('db', 'debounce', {'time_ms': 50}),
      ], [w('din', 'value', 'db', 'in')]);
      final s = sim(p, inputs: inputs);
      s.run(10);
      inputs.digital[2] = true;
      for (var i = 0; i < 4; i++) {
        s.run(10); // 40 ms: not yet
      }
      expect(s.valueOf('db', 'out'), isFalse);
      s.run(20); // total 60 ms held: on
      expect(s.valueOf('db', 'out'), isTrue);
    });

    test('generated code uses millis() for the stable timer', () {
      final code = generateCpp(buildIR(mk([n('db', 'debounce', {'time_ms': 50})]), reg, uno));
      expect(code, contains('millis()'));
      expect(code, contains('(unsigned long)50'));
    });
  });
}
