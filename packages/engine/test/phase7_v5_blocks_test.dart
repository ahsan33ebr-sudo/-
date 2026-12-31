import 'dart:convert';
import 'dart:io';

import 'package:microblock_engine/microblock_engine.dart';
import 'package:test/test.dart';

// v5 blocks: logic, math, algorithms and user interface (15 blocks).
// Run from packages/engine: dart run test/phase7_v5_blocks_test.dart
//
// Also writes one C++ file per block into the system temp folder, so the
// generated code can be compiled against an Arduino stub (see the CI notes).

BlockRegistry loadReg() => BlockRegistry.fromDirectory(Directory('blocks'));

BoardDef loadUno() =>
    BoardDef.fromJson(jsonDecode(File('boards/arduino_uno.json').readAsStringSync()) as Map<String, dynamic>);

Project proj(List<Map<String, dynamic>> nodes, [List<Map<String, dynamic>> wires = const []]) => Project.fromJson({
      'board': 'arduino_uno',
      'lang': 'cpp',
      'nodes': nodes,
      'wires': wires,
    });

Map<String, dynamic> node(String id, String block, [Map<String, dynamic> params = const {}]) =>
    {'id': id, 'block': block, 'params': params};

Map<String, dynamic> wire(String fn, String fp, String tn, String tp) =>
    {'from': [fn, fp], 'to': [tn, tp]};

Simulator sim(Project p, {SimInputs? inputs}) => Simulator.create(p, loadReg(), loadUno(), inputs: inputs);

void main() {
  final reg = loadReg();
  final uno = loadUno();

  group('registry', () {
    test('the 15 v5 blocks are present and the total is 101', () {
      const ids = [
        'logic_op', 'logic_not', 'mux4', 'clamp', 'math_fn',
        'toggle', 'sr_latch', 'high_pass', 'notch', 'freq_meter', 'quad_encoder',
        'rotary_encoder', 'keypad_4x4', 'joystick', 'lcd_16x2_i2c',
      ];
      for (final id in ids) {
        expect(reg.get(id), isNotNull, reason: id);
      }
      expect(reg.length, 101);
    });

    test('every v5 block validates in its own project', () {
      // One project per block: the pin params are only checked for conflicts
      // inside a project, and the rotary/keypad pin sets do not fit together.
      final nodes = <String, Map<String, dynamic>>{
        'logic_op': node('x', 'logic_op', {'op': 'xor'}),
        'logic_not': node('x', 'logic_not'),
        'mux4': node('x', 'mux4'),
        'clamp': node('x', 'clamp'),
        'math_fn': node('x', 'math_fn', {'op': 'pow'}),
        'toggle': node('x', 'toggle'),
        'sr_latch': node('x', 'sr_latch'),
        'high_pass': node('x', 'high_pass'),
        'notch': node('x', 'notch'),
        'freq_meter': node('x', 'freq_meter', {'pin': 2}),
        'quad_encoder': node('x', 'quad_encoder', {'pin_a': 2, 'pin_b': 3}),
        'rotary_encoder': node('x', 'rotary_encoder', {'pin_a': 4, 'pin_b': 5, 'pin_sw': 6}),
        'keypad_4x4': node('x', 'keypad_4x4', {'row0': 2, 'row1': 3, 'row2': 4, 'row3': 5, 'col0': 6, 'col1': 7, 'col2': 8, 'col3': 9}),
        'joystick': node('x', 'joystick', {'pin_x': 0, 'pin_y': 1, 'pin_sw': 8}),
        'lcd_16x2_i2c': node('x', 'lcd_16x2_i2c'),
      };
      nodes.forEach((id, n) {
        final v = validate(proj([n]), reg, uno);
        expect(v.ok, isTrue,
            reason: '$id: ${v.errors.map((d) => '${d.code} ${d.messageEn}').join('; ')}');
      });
    });
  });

  group('logic and math', () {
    test('logic gates follow their truth tables', () {
      const cases = <String, List<bool>>{
        // op: [a=F,b=F], [F,T], [T,F], [T,T]
        'and': [false, false, false, true],
        'or': [false, true, true, true],
        'xor': [false, true, true, false],
        'nand': [true, true, true, false],
        'nor': [true, false, false, false],
      };
      cases.forEach((op, expected) {
        final combos = [[false, false], [false, true], [true, false], [true, true]];
        for (var i = 0; i < 4; i++) {
          final s = sim(proj([
            node('g', 'logic_op', {'op': op, 'a_default': combos[i][0], 'b_default': combos[i][1]}),
          ]));
          s.step(1);
          expect(s.valueOf('g', 'out'), expected[i], reason: '$op ${combos[i]}');
        }
      });
    });

    test('NOT inverts', () {
      final s = sim(proj([node('n', 'logic_not', {'in_default': true})]));
      s.step(1);
      expect(s.valueOf('n', 'out'), false);
    });

    test('mux picks the input by index and clamps the index to 0..3', () {
      Map<String, dynamic> m(num sel) => node('m', 'mux4', {
            'sel_default': sel,
            'in0_default': 10,
            'in1_default': 11,
            'in2_default': 12,
            'in3_default': 13,
          });
      for (final c in [(0, 10.0), (2, 12.0), (3, 13.0), (9, 13.0), (-4, 10.0)]) {
        final s = sim(proj([m(c.$1)]));
        s.step(1);
        expect(s.valueOf('m', 'out'), c.$2, reason: 'sel=${c.$1}');
      }
    });

    test('clamp limits to [lo, hi]', () {
      for (final c in [(15.0, 10.0), (-3.0, 0.0), (4.5, 4.5)]) {
        final s = sim(proj([node('c', 'clamp', {'lo': 0, 'hi': 10, 'in_default': c.$1})]));
        s.step(1);
        expect(s.valueOf('c', 'out'), c.$2, reason: 'in=${c.$1}');
      }
    });

    test('math functions', () {
      final cases = <(String, double, double, double)>[
        ('sqrt', 9, 0, 3),
        ('sqrt', -4, 0, 0),
        ('pow', 2, 10, 1024),
        ('mod', 7, 3, 1),
        ('mod', 7, 0, 0),
        ('round', 2.5, 0, 3),
        ('floor', -1.5, 0, -2),
        ('ceil', 1.2, 0, 2),
        ('sign', -4, 0, -1),
        ('exp', 0, 0, 1),
      ];
      for (final c in cases) {
        final s = sim(proj([node('f', 'math_fn', {'op': c.$1, 'a_default': c.$2, 'b_default': c.$3})]));
        s.step(1);
        expect((s.valueOf('f', 'out') as double), closeTo(c.$4, 1e-9), reason: '${c.$1}(${c.$2}, ${c.$3})');
      }
    });
  });

  group('algorithms and signal', () {
    test('toggle flips on each rising edge of its input', () {
      final inp = SimInputs();
      final s = sim(proj([
        node('d', 'digital_in', {'pin': 4}),
        node('t', 'toggle'),
      ], [wire('d', 'value', 't', 'in')]), inputs: inp);
      final seq = <bool>[];
      for (final level in [false, true, true, false, true, false, false, true]) {
        inp.digital[4] = level;
        s.run(30); // digital_in samples every 10 ms
        seq.add(s.valueOf('t', 'out') as bool);
      }
      // rising edges at index 1, 4, 7 flip the state: F, T, T, T, F, F, F, T
      expect(seq, [false, true, true, true, false, false, false, true]);
    });

    test('SR latch: set holds, reset clears, reset wins', () {
      final s = sim(proj([node('l', 'sr_latch', {'set_default': true, 'reset_default': false})]));
      s.step(1);
      expect(s.valueOf('l', 'out'), true);

      final r = sim(proj([node('l', 'sr_latch', {'set_default': true, 'reset_default': true})]));
      r.step(1);
      expect(r.valueOf('l', 'out'), false);
    });

    test('high-pass removes a constant input', () {
      final s = sim(proj([node('h', 'high_pass', {'cutoff_hz': 1, 'in_default': 5})]));
      s.run(3000);
      expect((s.valueOf('h', 'out') as double).abs(), lessThan(0.01));
    });

    test('notch passes DC (its sine response is not checked here, see note)', () {
      // A sine test needs an input sampled at the notch rate (2 ms). The
      // available sources sample every 10-20 ms, which aliases, so only the
      // DC gain is checked at block level.
      final s = sim(proj([node('x', 'notch', {'f0': 50, 'q': 10, 'in_default': 2})]));
      s.run(3000);
      expect((s.valueOf('x', 'out') as double), closeTo(2, 0.01));
    });

    test('frequency meter reads a 10 Hz pulse train and reports invalid after silence', () {
      final inp = SimInputs();
      final s = sim(proj([node('f', 'freq_meter', {'pin': 2, 'timeout_ms': 500})]), inputs: inp);
      for (var cycle = 0; cycle < 6; cycle++) {
        inp.digital[2] = true;
        s.run(50);
        inp.digital[2] = false;
        s.run(50);
      }
      expect(s.valueOf('f', 'valid'), true);
      expect((s.valueOf('f', 'out') as double), closeTo(10, 0.5));

      inp.digital[2] = false;
      s.run(800);
      expect(s.valueOf('f', 'valid'), false);
      expect(s.valueOf('f', 'out'), 0.0);
    });

    test('quadrature encoder counts direction from A and B', () {
      final inp = SimInputs();
      final s = sim(proj([node('q', 'quad_encoder', {'pin_a': 2, 'pin_b': 3})]), inputs: inp);
      void set(bool a, bool b, [int ms = 5]) {
        inp.digital[2] = a;
        inp.digital[3] = b;
        s.run(ms);
      }

      set(false, true); // initialise A
      set(true, true); // A rises, A == B -> +1
      expect(s.valueOf('q', 'out'), 1.0);
      set(false, true); // A falls, A != B -> -1
      expect(s.valueOf('q', 'out'), 0.0);
      set(true, false); // A rises, A != B -> -1
      expect(s.valueOf('q', 'out'), -1.0);
      set(false, false); // A falls, A == B -> +1
      expect(s.valueOf('q', 'out'), 0.0);
    });

    test('quadrature speed is counts per second over 100 ms windows', () {
      final inp = SimInputs();
      final s = sim(proj([node('q', 'quad_encoder', {'pin_a': 2, 'pin_b': 3})]), inputs: inp);
      inp.digital[3] = false;
      inp.digital[2] = false;
      s.run(10);
      // Each 100 ms cycle has two edges, both counted -1 (A rises with B low,
      // A falls with B high). Five cycles -> count -10, speed -20 counts/s.
      for (var i = 0; i < 5; i++) {
        inp.digital[2] = true;
        inp.digital[3] = false;
        s.run(50);
        inp.digital[2] = false;
        inp.digital[3] = true;
        s.run(50);
      }
      expect((s.valueOf('q', 'out') as double), -10);
      expect((s.valueOf('q', 'speed') as double), closeTo(-20, 1));
    });
  });

  group('user interface', () {
    test('rotary encoder: turn changes the value within the range, press pulses once', () {
      final inp = SimInputs();
      final s = sim(proj([
        node('e', 'rotary_encoder', {'pin_a': 2, 'pin_b': 3, 'pin_sw': 4, 'start': 0, 'min': 0, 'max': 2}),
      ]), inputs: inp);

      void edge(bool b) {
        inp.digital[3] = b; // B
        inp.digital[2] = false;
        s.run(10);
        inp.digital[2] = true; // A rises
        s.run(10);
      }

      edge(false); // B low -> +1
      expect(s.valueOf('e', 'value'), 1.0);
      edge(false);
      edge(false); // would be 3, clamped to 2
      expect(s.valueOf('e', 'value'), 2.0);
      edge(true); // B high -> -1
      expect(s.valueOf('e', 'value'), 1.0);

      inp.digital[4] = false; // press
      s.step(1);
      expect(s.valueOf('e', 'press'), true);
      s.run(20);
      expect(s.valueOf('e', 'press'), false, reason: 'held button gives one pulse');
    });

    test('keypad: row 2, column 2 gives key "5"', () {
      final inp = SimInputs();
      final s = sim(proj([node('k', 'keypad_4x4')]), inputs: inp);
      inp.digital[3] = false; // row 2 (pin 3)
      inp.digital[7] = false; // column 2 (pin 7)
      s.step(1);
      expect(s.valueOf('k', 'key'), 53.0); // ASCII '5'
      expect(s.valueOf('k', 'press'), true);
      inp.digital[3] = true;
      s.step(1);
      expect(s.valueOf('k', 'key'), 0.0);
    });

    test('joystick maps the axes to -100..100 with a dead zone and reads the button', () {
      final inp = SimInputs(analog: {0: 1023.0, 1: 511.5}, digital: {2: false});
      final s = sim(proj([node('j', 'joystick')]), inputs: inp);
      s.run(40);
      expect((s.valueOf('j', 'x') as double), closeTo(100, 1e-6));
      expect((s.valueOf('j', 'y') as double), 0.0);
      expect(s.valueOf('j', 'button'), true);

      inp.analog[0] = 520; // inside the 5 % dead zone
      s.run(40);
      expect(s.valueOf('j', 'x'), 0.0);
    });

    test('LCD shows label and number on the chosen row and column', () {
      final s = sim(proj([
        node('d', 'lcd_16x2_i2c', {'row': 1, 'col': 2, 'label': 'T:', 'decimals': 1}),
      ]), inputs: SimInputs());
      final s2 = sim(proj([
        node('c', 'constant', {'value': 3.14159}),
        node('d', 'lcd_16x2_i2c', {'row': 1, 'col': 2, 'label': 'T:', 'decimals': 1}),
      ], [wire('c', 'value', 'd', 'value')]));
      s2.run(600); // sample time 0.5 s
      expect(s2.lcdRow('d', 1), '  T:3.1'.padRight(16));
      expect(s.lcdRow('d', 1), isNull, reason: 'nothing is drawn before the first sample');
    });
  });

  group('optimiser with v5 blocks', () {
    // Button drives two identical XOR gates (a duplicate), one toggle that
    // reaches an LED, one toggle and one NOT that reach nothing (dead).
    Project reducible() => proj([
          node('btn', 'digital_in', {'pin': 2, 'pull': 'up'}),
          node('a', 'logic_op', {'op': 'xor'}),
          node('a2', 'logic_op', {'op': 'xor'}),
          node('t1', 'toggle'),
          node('t2', 'toggle'),
          node('n', 'logic_not'),
          node('led13', 'digital_out', {'pin': 13}),
          node('led12', 'digital_out', {'pin': 12}),
          node('led11', 'digital_out', {'pin': 11}),
        ], [
          wire('btn', 'value', 'a', 'a'),
          wire('btn', 'value', 'a', 'b'),
          wire('btn', 'value', 'a2', 'a'),
          wire('btn', 'value', 'a2', 'b'),
          wire('btn', 'value', 't1', 'in'),
          wire('btn', 'value', 't2', 'in'),
          wire('a', 'out', 'n', 'in'),
          wire('t1', 'out', 'led13', 'value'),
          wire('a', 'out', 'led12', 'value'),
          wire('a2', 'out', 'led11', 'value'),
        ]);

    test('reduces the project, keeps it valid and equivalent under a stimulus', () {
      final p = reducible();
      final r = optimizeProject(p, reg, uno);
      expect(r.accepted, isTrue, reason: r.rejectReason ?? '');
      expect(r.blocksAfter, lessThan(r.blocksBefore));
      expect(validate(r.after, reg, uno).ok, isTrue);
      final eq = checkEquivalence(p, r.after, reg, uno,
          durationMs: 3000,
          drive: (t, inp) => inp.digital[2] = (t ~/ 40) % 2 == 0);
      expect(eq.error, isNull);
      expect(eq.equivalent, isTrue, reason: eq.mismatches.join('\n'));
    });

    test('the unused NOT and toggle are removed', () {
      final r = optimizeProject(reducible(), reg, uno);
      final ids = r.after.nodes.map((n) => n.id).toSet();
      expect(ids, isNot(contains('n')));
      expect(ids, isNot(contains('t2')));
      expect(ids, containsAll(['btn', 'led13', 'led12', 'led11']));
    });
  });

  test('generated C++ for every v5 block is written for a compile check', () {
    final dir = Directory('${Directory.systemTemp.path}/mb_v5_gen')..createSync(recursive: true);
    final cases = <String, Map<String, dynamic>>{
      'logic_op': node('x', 'logic_op', {'op': 'nand'}),
      'logic_not': node('x', 'logic_not'),
      'mux4': node('x', 'mux4'),
      'clamp': node('x', 'clamp'),
      'math_fn': node('x', 'math_fn', {'op': 'mod'}),
      'toggle': node('x', 'toggle'),
      'sr_latch': node('x', 'sr_latch'),
      'high_pass': node('x', 'high_pass'),
      'notch': node('x', 'notch'),
      'freq_meter': node('x', 'freq_meter'),
      'quad_encoder': node('x', 'quad_encoder'),
      'rotary_encoder': node('x', 'rotary_encoder'),
      'keypad_4x4': node('x', 'keypad_4x4'),
      'joystick': node('x', 'joystick'),
      'lcd_16x2_i2c': node('x', 'lcd_16x2_i2c'),
    };
    cases.forEach((name, n) {
      final p = proj([n]);
      final v = validate(p, reg, uno);
      expect(v.ok, isTrue, reason: name);
      final cpp = generateCpp(buildIR(p, reg, uno));
      expect(cpp.contains('{{'), isFalse, reason: '$name has an unresolved placeholder');
      File('${dir.path}/$name.ino').writeAsStringSync(cpp);
    });
  });
}
