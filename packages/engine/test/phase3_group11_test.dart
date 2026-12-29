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

  group('integrator', () {
    test('trapezoidal sum of a constant 2 over 100 samples at 10 ms is about 1.98', () {
      final inputs = SimInputs(analog: {0: 2});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('it', 'integrator'),
      ], [w('a', 'value', 'it', 'in')]);
      final s = sim(p, inputs: inputs);
      for (var i = 0; i < 100; i++) {
        s.run(10);
      }
      expect(s.valueOf('it', 'out') as double, closeTo(1.98, 1e-9)); // first sample only starts the sum
    });

    test('initial value is the starting point', () {
      final inputs = SimInputs(analog: {0: 0});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('it', 'integrator', {'init': 5}),
      ], [w('a', 'value', 'it', 'in')]);
      final s = sim(p, inputs: inputs);
      s.run(10);
      expect(s.valueOf('it', 'out') as double, closeTo(5.0, 1e-9));
    });

    test('saturation holds the sum at out_max', () {
      final inputs = SimInputs(analog: {0: 100});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('it', 'integrator', {'out_max': 1}),
      ], [w('a', 'value', 'it', 'in')]);
      final s = sim(p, inputs: inputs);
      for (var i = 0; i < 100; i++) {
        s.run(10);
      }
      expect(s.valueOf('it', 'out') as double, closeTo(1.0, 1e-9));
    });

    test('reset input returns the sum to the initial value', () {
      final inputs = SimInputs(analog: {0: 2}, digital: {3: false});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('rs', 'digital_in', {'pin': 3, 'pull': 'none'}),
        n('it', 'integrator'),
      ], [w('a', 'value', 'it', 'in'), w('rs', 'value', 'it', 'reset')]);
      final s = sim(p, inputs: inputs);
      for (var i = 0; i < 50; i++) {
        s.run(10);
      }
      expect(s.valueOf('it', 'out') as double, greaterThan(0.5));
      inputs.digital[3] = true;
      s.run(10);
      expect(s.valueOf('it', 'out') as double, closeTo(0.0, 1e-9));
    });
  });

  group('rate limiter', () {
    test('a step from 0 to 10 moves 0.1 per sample at 10 units/s and 10 ms sampling', () {
      final inputs = SimInputs(analog: {0: 0});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('rl', 'rate_limit', {'max_rate': 10}),
      ], [w('a', 'value', 'rl', 'in')]);
      final s = sim(p, inputs: inputs);
      s.run(10); // first sample taken directly
      inputs.analog[0] = 10;
      s.run(10);
      expect(s.valueOf('rl', 'out') as double, closeTo(0.1, 1e-9));
      for (var i = 0; i < 98; i++) {
        s.run(10);
      }
      expect(s.valueOf('rl', 'out') as double, closeTo(9.9, 1e-6));
    });

    test('generated code limits the step to rate times sample period', () {
      final code = generateCpp(buildIR(mk([n('rl', 'rate_limit', {'max_rate': 10})]), reg, uno));
      expect(code, contains('float m_ = 10'));
    });
  });

  group('unit delay', () {
    test('output is the previous input: 1 then 2 gives 0 then 1', () {
      final inputs = SimInputs(analog: {0: 1});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('ud', 'unit_delay'),
      ], [w('a', 'value', 'ud', 'in')]);
      final s = sim(p, inputs: inputs);
      s.step();
      expect(s.valueOf('ud', 'out') as double, closeTo(0.0, 1e-9));
      inputs.analog[0] = 2;
      s.step();
      expect(s.valueOf('ud', 'out') as double, closeTo(1.0, 1e-9));
    });
  });

  group('press type', () {
    // Runs 1 ms per step and records which outputs were ever true.
    Set<String> events(List<(int ms, bool down)> script) {
      final inputs = SimInputs(digital: {2: false});
      final p = mk([
        n('din', 'digital_in', {'pin': 2, 'pull': 'none'}),
        n('pt', 'press_type'),
      ], [w('din', 'value', 'pt', 'in')]);
      final s = sim(p, inputs: inputs);
      final seen = <String>{};
      for (final (ms, down) in script) {
        inputs.digital[2] = down;
        for (var i = 0; i < ms; i++) {
          s.run(1);
          for (final port in ['click', 'long_press', 'double_click']) {
            if (s.valueOf('pt', port) == true) seen.add(port);
          }
        }
      }
      return seen;
    }

    test('a short press gives one click after the gap time', () {
      expect(events([(100, true), (100, false), (500, false)]), {'click'});
    });

    test('a press longer than 1000 ms gives a long press and no click', () {
      expect(events([(1200, true), (100, false), (500, false)]), {'long_press'});
    });

    test('two quick clicks give a double click and no single click', () {
      expect(events([(100, true), (100, false), (100, true), (100, false), (500, false)]), {'double_click'});
    });

    test('generated code uses millis() and the three output variables', () {
      final code = generateCpp(buildIR(mk([n('pt', 'press_type')]), reg, uno));
      expect(code, contains('millis()'));
      expect(code, contains('pt_click'));
      expect(code, contains('pt_double_click'));
    });
  });
}
