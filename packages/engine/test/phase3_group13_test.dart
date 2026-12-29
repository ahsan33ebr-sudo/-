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

  group('NTC thermistor', () {
    test('resistance equal to R0 at mid-scale (2.5 V) reads 25 C', () {
      final inputs = SimInputs(analog: {0: 511.5});
      final s = sim(mk([n('t', 'ntc', {'pin': 0})]), inputs: inputs);
      s.run(600);
      expect(s.valueOf('t', 'celsius') as double, closeTo(25.0, 0.01));
    });

    test('a higher pin voltage (lower NTC resistance) reads hotter than 25 C', () {
      final inputs = SimInputs(analog: {0: 800});
      final s = sim(mk([n('t', 'ntc', {'pin': 0})]), inputs: inputs);
      s.run(600);
      // V = 800 * 5 / 1023 = 3.91 V -> R = 10k * 3.91 / 1.09 = 35.9k -> colder than 25 C
      expect(s.valueOf('t', 'celsius') as double, lessThan(25.0));
    });

    test('generated code uses the beta equation with T0 = 298.15 K', () {
      final code = generateCpp(buildIR(mk([n('t', 'ntc', {'pin': 0})]), reg, uno));
      expect(code, contains('298.15'));
      expect(code, contains('log('));
      expect(code, contains('273.15'));
    });
  });

  group('LDR light sensor', () {
    test('LDR at its 10-lux resistance (50 kOhm) with 10 kOhm fixed reads about 10 lux', () {
      // V = 5 * 50 / 60 = 4.1667 V -> counts = 852.5
      final inputs = SimInputs(analog: {0: 852.5});
      final s = sim(mk([n('l', 'ldr', {'pin': 0})]), inputs: inputs);
      s.run(600);
      expect(s.valueOf('l', 'lux') as double, closeTo(10.0, 0.01));
    });

    test('a brighter reading (lower pin voltage) gives more lux', () {
      final inputs = SimInputs(analog: {0: 300});
      final s = sim(mk([n('l', 'ldr', {'pin': 0})]), inputs: inputs);
      s.run(600);
      expect(s.valueOf('l', 'lux') as double, greaterThan(10.0));
    });

    test('generated code uses a power law with log10 and pow', () {
      final code = generateCpp(buildIR(mk([n('l', 'ldr', {'pin': 0})]), reg, uno));
      expect(code, contains('pow(10.0'));
      expect(code, contains('log10('));
    });
  });
}
