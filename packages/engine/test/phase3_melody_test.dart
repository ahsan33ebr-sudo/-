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

void main() {
  final reg = loadRegistry();
  final uno = loadUno();

  Simulator sim(Project p, {SimInputs? inputs}) => Simulator.create(p, reg, uno, inputs: inputs);

  Project melody(Map<String, dynamic> params) => mk([
        n('btn', 'digital_in', {'pin': 2, 'pull': 'none'}),
        n('mel', 'buzzer_melody', {'pin': 8, ...params}),
      ], [{'from': ['btn', 'value'], 'to': ['mel', 'play']}]);

  group('buzzer melody', () {
    test('plays two notes in order and stops; the pin is silent after the end', () {
      final inputs = SimInputs(digital: {2: true});
      final s = sim(melody({'notes': '440, 880', 'durations': '100, 100'}), inputs: inputs);
      s.run(50);
      expect(s.toneHz[8], 440.0);
      expect(s.valueOf('mel', 'playing'), true);
      s.run(100); // t = 150 ms
      expect(s.toneHz[8], 880.0);
      s.run(100); // t = 250 ms
      expect(s.toneHz[8], 0.0);
      expect(s.valueOf('mel', 'playing'), false);
    });

    test('a 0 Hz note is a rest', () {
      final inputs = SimInputs(digital: {2: true});
      final s = sim(melody({'notes': '0, 880', 'durations': '50, 50'}), inputs: inputs);
      s.run(25);
      expect(s.toneHz[8], 0.0);
      s.run(50); // t = 75 ms
      expect(s.toneHz[8], 880.0);
    });

    test('repeat starts the melody again after the end', () {
      final inputs = SimInputs(digital: {2: true});
      final s = sim(melody({'notes': '440', 'durations': '100', 'repeat': true}), inputs: inputs);
      s.run(150);
      expect(s.toneHz[8], 440.0);
      expect(s.valueOf('mel', 'playing'), true);
    });

    test('a rising edge is needed to start: no play input means silence', () {
      final inputs = SimInputs(digital: {2: false});
      final s = sim(melody({'notes': '440', 'durations': '100'}), inputs: inputs);
      s.run(50);
      expect(s.toneHz[8], 0.0);
      expect(s.valueOf('mel', 'playing'), false);
    });

    test('generated code uses tone() and noTone() on the pin and a note table', () {
      final code = generateCpp(buildIR(mk([n('mel', 'buzzer_melody', {'pin': 8, 'notes': '523, 659', 'durations': '150, 150'})]), reg, uno));
      expect(code, contains('tone(8, (unsigned int)mel_f[mel_idx]);'));
      expect(code, contains('noTone(8);'));
      expect(code, contains('const float mel_f[] = {523.0, 659.0};'));
    });

    test('validation: notes and durations must have the same length', () {
      final p = mk([n('mel', 'buzzer_melody', {'pin': 8, 'notes': '523, 659', 'durations': '150'})]);
      expect(validate(p, reg, uno).errors.map((d) => d.code), contains('param_range'));
    });

    test('validation: a duration must be greater than 0', () {
      final p = mk([n('mel', 'buzzer_melody', {'pin': 8, 'notes': '523', 'durations': '0'})]);
      expect(validate(p, reg, uno).errors.map((d) => d.code), contains('param_range'));
    });
  });
}
