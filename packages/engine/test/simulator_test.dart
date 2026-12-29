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

int changes(List<ScopeSample> s) {
  var c = 0;
  for (var i = 1; i < s.length; i++) {
    if (s[i].value != s[i - 1].value) c++;
  }
  return c;
}

void main() {
  final reg = loadRegistry();
  final uno = loadUno();

  Simulator sim(Project p, {SimInputs? inputs}) =>
      Simulator.create(p, reg, uno, inputs: inputs);

  group('clock (blink)', () {
    test('1 Hz at 50% toggles every 500 ms (6 toggles in 3 s)', () {
      final s = Simulator.create(mk([n('b', 'blink', {'pin': 13, 'frequency': 1, 'duty': 50})]), reg, uno,
          scopeCapacity: 5000);
      s.run(3000);
      final st = s.scope['b.state']!;
      expect(changes(st), 6);
      // Intervals between toggles are 500 ms.
      final times = <int>[];
      for (var i = 1; i < st.length; i++) {
        if (st[i].value != st[i - 1].value) times.add(st[i].timeMs);
      }
      expect(times.first, 500);
      expect(times[1] - times[0], 500);
    });

    test('duty 25% at 1 Hz: on for 250 ms, off for 750 ms', () {
      final s = sim(mk([n('b', 'blink', {'pin': 13, 'frequency': 1, 'duty': 25})]));
      s.run(1000);
      final st = s.scope['b.state']!;
      final times = <int>[];
      final levels = <double>[];
      for (var i = 1; i < st.length; i++) {
        if (st[i].value != st[i - 1].value) {
          times.add(st[i].timeMs);
          levels.add(st[i].value);
        }
      }
      expect(times, [750, 1000]);
      expect(levels, [1.0, 0.0]);
    });
  });

  group('io and wiring', () {
    test('digital input drives digital output (virtual LED)', () {
      final p = mk([
        n('din', 'digital_in', {'pin': 2, 'pull': 'none'}),
        n('dout', 'digital_out', {'pin': 13}),
      ], [w('din', 'value', 'dout', 'value')]);
      final s = sim(p, inputs: SimInputs(digital: {2: true}));
      s.step();
      expect(s.pinLevels[13], isTrue);
      final s2 = sim(p);
      s2.step();
      expect(s2.pinLevels[13], isFalse);
    });

    test('pull-up reads HIGH when the pin is not driven', () {
      final s = sim(mk([n('din', 'digital_in', {'pin': 2, 'pull': 'up'})]));
      s.step();
      expect(s.valueOf('din', 'value'), isTrue);
    });

    test('PWM output records the clamped duty for its pin', () {
      final p = mk([
        n('c', 'constant', {'value': 150}),
        n('pw', 'pwm', {'pin': 9, 'duty_default': 50}),
      ], [w('c', 'value', 'pw', 'duty')]);
      final s = sim(p);
      s.step();
      expect(s.pwmDuty[9], 100.0);
    });
  });

  group('sensors and math', () {
    test('LM35 converts ADC counts with the 5 V reference (counts * 5 / 1023 * 100)', () {
      final s = sim(mk([n('t', 'lm35', {'pin': 0, 'reference': '5V'})]),
          inputs: SimInputs(analog: {0: 100}));
      s.step();
      expect(s.valueOf('t', 'celsius') as double, closeTo(100 * 5 / 1023 * 100, 1e-9));
    });

    test('LM35 without an analog reading uses the simulator default (25 C)', () {
      final s = sim(mk([n('t', 'lm35', {'pin': 0})]));
      s.step();
      expect(s.valueOf('t', 'celsius'), 25.0);
    });

    test('math add / sub / mul / div chain', () {
      final p = mk([
        n('a', 'constant', {'value': 6}),
        n('b', 'constant', {'value': 3}),
        n('add', 'math', {'op': 'add', 'b_default': 0}),
        n('mul', 'math', {'op': 'mul', 'b_default': 0}),
      ], [w('a', 'value', 'add', 'a'), w('b', 'value', 'add', 'b'), w('add', 'out', 'mul', 'a'), w('b', 'value', 'mul', 'b')]);
      final s = sim(p);
      s.step();
      expect(s.valueOf('add', 'out'), 9.0);
      expect(s.valueOf('mul', 'out'), 27.0);
    });

    test('division by zero yields 0 (no crash)', () {
      final p = mk([
        n('a', 'constant', {'value': 5}),
        n('d', 'math', {'op': 'div', 'b_default': 0}),
      ], [w('a', 'value', 'd', 'a')]);
      final s = sim(p);
      s.step();
      expect(s.valueOf('d', 'out'), 0.0);
    });

    test('gain, abs, map, min/max', () {
      final p = mk([
        n('c', 'constant', {'value': -4}),
        n('g', 'gain', {'k': 2.5}),
        n('ab', 'abs'),
        n('m', 'map', {'in_min': 0, 'in_max': 1023, 'out_min': 0, 'out_max': 100}),
        n('mx', 'minmax', {'op': 'max', 'b_default': 0}),
      ], [
        w('c', 'value', 'g', 'in'),
        w('c', 'value', 'ab', 'in'),
        w('c', 'value', 'mx', 'a'),
        w('c', 'value', 'm', 'x'),
      ]);
      final s = sim(p);
      s.step();
      expect(s.valueOf('g', 'out'), -10.0);
      expect(s.valueOf('ab', 'out'), 4.0);
      expect(s.valueOf('mx', 'out'), 0.0);
      expect(s.valueOf('m', 'out'), closeTo((-4 - 0) * (100 - 0) / (1023 - 0) + 0, 1e-9));
    });
  });

  group('logic', () {
    test('comparison and If choose the branch', () {
      final p = mk([
        n('a', 'constant', {'value': 5}),
        n('cmp', 'comparison', {'op': 'gt', 'b_default': 3}),
        n('if', 'if', {'then_default': 10, 'else_default': 20}),
      ], [w('a', 'value', 'cmp', 'a'), w('cmp', 'out', 'if', 'cond')]);
      final s = sim(p);
      s.step();
      expect(s.valueOf('cmp', 'out'), isTrue);
      expect(s.valueOf('if', 'out'), 10.0);
    });

    test('comparison ops: lt, ge, le, eq, ne', () {
      Map<String, bool> run(String op) {
        final p = mk([
          n('a', 'constant', {'value': 2}),
          n('cmp', 'comparison', {'op': op, 'b_default': 2}),
        ], [w('a', 'value', 'cmp', 'a')]);
        final s = sim(p);
        s.step();
        return {op: s.valueOf('cmp', 'out') as bool};
      }
      expect(run('lt'), {'lt': false});
      expect(run('ge'), {'ge': true});
      expect(run('le'), {'le': true});
      expect(run('eq'), {'eq': true});
      expect(run('ne'), {'ne': false});
    });

    test('timer TON goes true only after the delay (1 s here) and resets when input drops', () {
      final p = mk([
        n('din', 'digital_in', {'pin': 2, 'pull': 'none'}),
        n('t', 'timer', {'delay': 1}),
      ], [w('din', 'value', 't', 'in')]);
      final inputs = SimInputs(digital: {2: true});
      final s = sim(p, inputs: inputs);
      s.run(999);
      expect(s.valueOf('t', 'q'), isFalse);
      s.run(2);
      expect(s.valueOf('t', 'q'), isTrue);
      inputs.digital[2] = false;
      s.step();
      expect(s.valueOf('t', 'q'), isFalse);
    });
  });

  group('validation and errors', () {
    test('duplicate pin is refused before simulation', () {
      final p = mk([n('a', 'digital_out', {'pin': 13}), n('b', 'digital_out', {'pin': 13})]);
      expect(() => sim(p), throwsA(isA<SimulationError>()));
    });

    test('algebraic loop is refused', () {
      final p = mk([
        n('a', 'math', {'op': 'add', 'b_default': 0}),
        n('b', 'math', {'op': 'add', 'b_default': 0}),
      ], [w('a', 'out', 'b', 'a'), w('b', 'out', 'a', 'a')]);
      expect(() => sim(p), throwsA(isA<SimulationError>()));
    });

    test('scope keeps at most scopeCapacity samples', () {
      final s = Simulator.create(
          mk([n('b', 'blink', {'pin': 13, 'frequency': 1, 'duty': 50})]), reg, uno, scopeCapacity: 100);
      s.run(500);
      expect(s.scope['b.state']!.length, 100);
    });
  });
}
