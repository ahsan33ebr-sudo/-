import 'dart:io';

import 'package:microblock_engine/microblock_engine.dart';
import 'package:test/test.dart';

// Phase 6: one-pin bit link (bitpack_tx / bitpack_rx), counter, sample & hold,
// the block-count optimiser and the equivalence checker.
// Run from packages/engine: dart run test/phase6_blocks_optimizer_test.dart

BlockRegistry loadRegistry() => BlockRegistry.fromDirectory(Directory('blocks'));
BoardDef loadUno() => BoardDef.fromJson(decodeObject(File('boards/arduino_uno.json').readAsStringSync()));

Project proj(Map<String, dynamic> j) => Project.fromJson(j);

Map<String, dynamic> nodeJ(String id, String block, [Map<String, dynamic>? params]) =>
    {'id': id, 'block': block, if (params != null) 'params': params};

Map<String, dynamic> wireJ(String fn, String fp, String tn, String tp) =>
    {'from': [fn, fp], 'to': [tn, tp]};

void main() {
  final reg = loadRegistry();
  final uno = loadUno();

  group('one-pin bit link', () {
    // Sender and receiver are two boards: each has its own project, and the
    // wire between them is the shared channel (see MultiSimulator).
    Map<String, dynamic> txJ({int bits = 8, double lo = 0, double hi = 100, double value = 37.5}) => {
          'board': 'arduino_uno',
          'lang': 'cpp',
          'nodes': [
            nodeJ('k', 'constant', {'value': value}),
            nodeJ('tx', 'bitpack_tx', {'channel': 'T1', 'pin': 2, 'bits': bits, 'range_min': lo, 'range_max': hi, 'period_ms': 50}),
          ],
          'wires': [wireJ('k', 'value', 'tx', 'value')],
        };

    Map<String, dynamic> rxJ({int bits = 8, double lo = 0, double hi = 100}) => {
          'board': 'arduino_uno',
          'lang': 'cpp',
          'nodes': [nodeJ('rx', 'bitpack_rx', {'channel': 'T1', 'pin': 2, 'bits': bits, 'range_min': lo, 'range_max': hi})],
          'wires': [],
        };

    MultiSimulator pair(Map<String, dynamic> tx, Map<String, dynamic> rx) => MultiSimulator.create([
          BoardSlot(id: 'tx', board: uno, project: proj(tx)),
          BoardSlot(id: 'rx', board: uno, project: proj(rx)),
        ], reg);

    test('8-bit round trip recovers the value to the nearest code step', () {
      final sim = pair(txJ(), rxJ());
      sim.run(10);
      final rx = sim.sims['rx']!;
      final v = rx.valueOf('rx', 'value') as double;
      final step = 100 / 255;
      expect((v - 37.5).abs(), lessThanOrEqualTo(step / 2 + 1e-9));
      expect(rx.valueOf('rx', 'ok'), isTrue);
    });

    test('32-bit round trip keeps full precision', () {
      final sim = pair(txJ(bits: 32, lo: 0, hi: 1000000, value: 123456.7), rxJ(bits: 32, lo: 0, hi: 1000000));
      sim.run(3);
      expect((sim.sims['rx']!.valueOf('rx', 'value') as double) - 123456.7, closeTo(0, 0.001));
    });

    test('values outside the range are clamped to the range ends', () {
      final sim = pair(txJ(value: 250), rxJ());
      sim.run(3);
      expect(sim.sims['rx']!.valueOf('rx', 'value'), closeTo(100, 1e-9));
    });

    test('no sender means ok is false', () {
      final solo = Simulator.create(proj(rxJ()), reg, uno);
      solo.run(3);
      expect(solo.valueOf('rx', 'ok'), isFalse);
    });

    test('bit count below 8 or above 32 is refused by the validator', () {
      final low = validate(proj(txJ(bits: 4)), reg, uno);
      final high = validate(proj(rxJ(bits: 40)), reg, uno);
      expect(low.ok, isFalse);
      expect(high.ok, isFalse);
      expect(low.errors.map((d) => d.code), contains('param_range'));
    });

    test('generated C++ uses the chosen pin, bit count and bit time', () {
      final tx = generateCpp(buildIR(proj(txJ(bits: 12)), reg, uno));
      expect(tx, contains('pinMode(2, OUTPUT)'));
      expect(tx, contains('i_ = 12 - 1'));
      expect(tx, contains('delayMicroseconds(5UL * 500UL)'));
      final rx = generateCpp(buildIR(proj(rxJ(bits: 12)), reg, uno));
      expect(rx, contains('pinMode(2, INPUT)'));
      expect(rx, contains('pulseIn(2, HIGH'));
      expect(rx, contains('i_ < 12'));
    });
  });

  group('counter', () {
    Map<String, dynamic> counterProject(int max) => {
          'board': 'arduino_uno',
          'lang': 'cpp',
          'nodes': [
            nodeJ('btn', 'digital_in', {'pin': 4, 'pull': 'none'}),
            nodeJ('rst', 'digital_in', {'pin': 5, 'pull': 'none'}),
            nodeJ('cnt', 'counter', {'init': 0, 'max': max}),
          ],
          'wires': [wireJ('btn', 'value', 'cnt', 'count'), wireJ('rst', 'value', 'cnt', 'reset')],
        };

    void pulse(Simulator sim, int pin, int times) {
      for (var i = 0; i < times; i++) {
        sim.inputs.digital[pin] = true;
        sim.run(20);
        sim.inputs.digital[pin] = false;
        sim.run(20);
      }
    }

    test('counts rising edges only', () {
      final sim = Simulator.create(proj(counterProject(10)), reg, uno);
      pulse(sim, 4, 4);
      expect(sim.valueOf('cnt', 'out'), 4.0);
    });

    test('stops at the maximum and reports at_max', () {
      final sim = Simulator.create(proj(counterProject(3)), reg, uno);
      pulse(sim, 4, 5);
      expect(sim.valueOf('cnt', 'out'), 3.0);
      expect(sim.valueOf('cnt', 'at_max'), isTrue);
    });

    test('reset returns the count to the initial value', () {
      final sim = Simulator.create(proj(counterProject(10)), reg, uno);
      pulse(sim, 4, 3);
      sim.inputs.digital[5] = true;
      sim.run(20);
      expect(sim.valueOf('cnt', 'out'), 0.0);
      sim.inputs.digital[5] = false;
    });
  });

  group('sample and hold', () {
    final p = proj({
      'board': 'arduino_uno',
      'lang': 'cpp',
      'nodes': [
        nodeJ('a', 'analog_in', {'pin': 0}),
        nodeJ('trg', 'digital_in', {'pin': 6, 'pull': 'none'}),
        nodeJ('sh', 'sample_hold', {'init': 7}),
      ],
      'wires': [wireJ('a', 'value', 'sh', 'in'), wireJ('trg', 'value', 'sh', 'trigger')],
    });

    test('starts at init, captures on the rising edge and holds until the next edge', () {
      final sim = Simulator.create(p, reg, uno);
      sim.run(5);
      expect(sim.valueOf('sh', 'out'), 7.0, reason: 'starts at init');
      sim.inputs.analog[0] = 300;
      sim.run(5);
      expect(sim.valueOf('sh', 'out'), 7.0, reason: 'no edge yet, so nothing is captured');
      sim.inputs.digital[6] = true;
      sim.run(5);
      expect(sim.valueOf('sh', 'out'), 300.0);
      sim.inputs.analog[0] = 900;
      sim.run(5);
      expect(sim.valueOf('sh', 'out'), 300.0, reason: 'held until the next edge');
    });
  });

  group('optimiser', () {
    // analog -> gain(1) -> abs -> pwm; a second abs on the same signal is a duplicate;
    // an unused LM35 sensor has no effect at all.
    Map<String, dynamic> reducible() => {
          'board': 'arduino_uno',
          'lang': 'cpp',
          'nodes': [
            nodeJ('src', 'analog_in', {'pin': 0}),
            nodeJ('g1', 'gain', {'k': 1}),
            nodeJ('a1', 'abs'),
            nodeJ('a2', 'abs'),
            nodeJ('out1', 'pwm', {'pin': 9}),
            nodeJ('out2', 'pwm', {'pin': 10}),
            nodeJ('unused', 'ldr', {'pin': 1}),
          ],
          'wires': [
            wireJ('src', 'value', 'g1', 'in'),
            wireJ('g1', 'out', 'a1', 'in'),
            wireJ('g1', 'out', 'a2', 'in'),
            wireJ('a1', 'out', 'out1', 'duty'),
            wireJ('a2', 'out', 'out2', 'duty'),
          ],
        };

    List<void Function(int, SimInputs)> sweep() => [
          (t, inp) {
            for (var pin = 0; pin < 6; pin++) {
              inp.analog[pin] = ((t ~/ 50) * 37 + pin * 111) % 1024;
            }
          },
        ];

    test('removes the gain of 1, the duplicate and the unused sensor', () {
      final p = proj(reducible());
      final r = optimizeProject(p, reg, uno);
      expect(r.accepted, isTrue);
      expect(r.blocksBefore, 7);
      expect(r.blocksAfter, 4);
      final pass = r.steps.map((s) => s.pass).toList();
      expect(pass, containsAll(['bypass', 'merge', 'dead']));
      expect(validate(r.after, reg, uno).ok, isTrue);
    });

    test('an unused lm35 is kept, because its setup changes the global ADC reference', () {
      final j = reducible();
      (j['nodes'] as List).removeWhere((n) => (n as Map)['id'] == 'unused');
      (j['nodes'] as List).add(nodeJ('unused', 'lm35', {'pin': 1}));
      final r = optimizeProject(proj(j), reg, uno);
      expect(r.after.nodes.map((n) => n.id), contains('unused'));
    });

    test('the reduced project is equivalent to the original under a stimulus', () {
      final p = proj(reducible());
      final r = optimizeProject(p, reg, uno);
      final eq = checkEquivalence(p, r.after, reg, uno, durationMs: 3000, drive: (t, inp) => sweep().first(t, inp));
      expect(eq.error, isNull);
      expect(eq.equivalent, isTrue, reason: eq.mismatches.join('\n'));
    });

    test('code size goes down when blocks are removed', () {
      final r = optimizeProject(proj(reducible()), reg, uno);
      expect(r.codeBytesAfter, lessThan(r.codeBytesBefore));
    });

    test('a block with a real effect (digital output) is never removed', () {
      final p = proj({
        'board': 'arduino_uno',
        'lang': 'cpp',
        'nodes': [
          nodeJ('btn', 'digital_in', {'pin': 2, 'pull': 'up'}),
          nodeJ('led', 'digital_out', {'pin': 13}),
        ],
        'wires': [wireJ('btn', 'value', 'led', 'value')],
      });
      final r = optimizeProject(p, reg, uno);
      expect(r.blocksAfter, 2);
      expect(r.steps, isEmpty);
    });

    test('stateful blocks with identical wiring are not merged', () {
      final p = proj({
        'board': 'arduino_uno',
        'lang': 'cpp',
        'nodes': [
          nodeJ('src', 'analog_in', {'pin': 0}),
          nodeJ('f1', 'unit_delay'),
          nodeJ('f2', 'unit_delay'),
          nodeJ('o1', 'pwm', {'pin': 9}),
          nodeJ('o2', 'pwm', {'pin': 10}),
        ],
        'wires': [
          wireJ('src', 'value', 'f1', 'in'),
          wireJ('src', 'value', 'f2', 'in'),
          wireJ('f1', 'out', 'o1', 'duty'),
          wireJ('f2', 'out', 'o2', 'duty'),
        ],
      });
      final r = optimizeProject(p, reg, uno);
      expect(r.blocksAfter, 5);
    });

    test('the equivalence checker reports a real difference', () {
      final p = proj(reducible());
      final changed = proj(reducible()..['nodes'] = [
        for (final n in (reducible()['nodes'] as List))
          if ((n as Map)['id'] == 'out2') {'id': 'out2', 'block': 'pwm', 'params': {'pin': 11}} else n,
      ]);
      final eq = checkEquivalence(p, changed, reg, uno, durationMs: 200, drive: (t, inp) => sweep().first(t, inp));
      expect(eq.equivalent, isFalse);
      expect(eq.mismatches, isNotEmpty);
    });

    group('shipped example projects', () {
      for (final name in ['blink_uno', 'if_math_uno', 'lm35_fan_uno']) {
        test('$name: optimised project is valid and equivalent', () {
          final file = File('../../projects/$name.json');
          final p = proj(decodeObject(file.readAsStringSync()));
          final r = optimizeProject(p, reg, uno);
          expect(r.accepted, isTrue);
          expect(validate(r.after, reg, uno).ok, isTrue);
          final eq = checkEquivalence(p, r.after, reg, uno,
              durationMs: 2000, drive: (t, inp) => sweep().first(t, inp));
          expect(eq.error, isNull);
          expect(eq.equivalent, isTrue, reason: eq.mismatches.join('\n'));
        });
      }
    });
  });
}
