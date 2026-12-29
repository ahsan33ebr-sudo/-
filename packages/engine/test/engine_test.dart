import 'dart:convert';
import 'dart:io';

import 'package:microblock_engine/microblock_engine.dart';
import 'package:test/test.dart';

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

  group('block definitions', () {
    test('all phase-1 block files load', () {
      expect(reg.length, 82); // 76 + 4 multi-board link blocks + text_const, text_equals // 15 phase-1 base blocks + phase-2 and phase-3 blocks (groups 1-5)
      for (final id in ['blink', 'digital_out', 'digital_in', 'analog_in', 'pwm', 'timer', 'constant', 'lm35', 'math',
          'gain', 'abs', 'minmax', 'map', 'comparison', 'if']) {
        expect(reg.get(id), isNotNull, reason: id);
      }
    });

    test('every phase-1 block has a C++ template and bilingual guide', () {
      for (final def in reg.all) {
        expect(def.supportsLang(Lang.cpp), isTrue, reason: def.id);
        expect(def.guide.fa.purpose, isNotEmpty, reason: def.id);
        expect(def.guide.en.purpose, isNotEmpty, reason: def.id);
      }
    });

    test('board package loads with the Uno pin map and limits', () {
      expect(uno.flashBytes, 32256);
      expect(uno.ramBytes, 2048);
      expect(uno.findPin(PinKind.digital, 13), isNotNull);
      expect(uno.findPin(PinKind.analogIn, 0)?.name, 'A0');
      expect(uno.findPin(PinKind.digital, 99), isNull);
      expect(uno.phoneUploadable, isFalse);
    });
  });

  group('Phase 1 criterion: blink → pin 13 → upload', () {
    final p = proj({
      'board': 'arduino_uno',
      'lang': 'cpp',
      'nodes': [nodeJ('blink1', 'blink', {'pin': 13, 'frequency': 1, 'duty': 50})],
      'wires': [],
    });

    test('validates with no errors', () {
      final r = validate(p, reg, uno);
      expect(r.errors, isEmpty, reason: r.diagnostics.join('\n'));
    });

    test('generates setup pinMode(13) and a non-blocking toggle loop', () {
      final code = generateCpp(buildIR(p, reg, uno));
      expect(code, contains('void setup() {'));
      expect(code, contains('pinMode(13, OUTPUT);'));
      expect(code, contains('digitalWrite(13, blink1_state ? HIGH : LOW);'));
      expect(code, contains('millis()'));
      expect(code, isNot(contains('delay(')), reason: 'must not block');
      expect(code, contains('// @block blink1'));
    });
  });

  group('validation errors', () {
    test('duplicate pin is reported on both blocks', () {
      final p = proj({
        'board': 'arduino_uno',
        'lang': 'cpp',
        'nodes': [nodeJ('o1', 'digital_out', {'pin': 7}), nodeJ('o2', 'digital_out', {'pin': 7})],
      });
      final r = validate(p, reg, uno);
      final dups = r.errors.where((d) => d.code == 'pin_duplicate').toList();
      expect(dups.map((d) => d.nodeId), containsAll(['o1', 'o2']));
    });

    test('pin not valid for the board', () {
      final p = proj({'board': 'arduino_uno', 'lang': 'cpp', 'nodes': [nodeJ('o1', 'digital_out', {'pin': 40})]});
      expect(validate(p, reg, uno).errors.map((d) => d.code), contains('pin_invalid'));
    });

    test('type mismatch: boolean digital input into float math input', () {
      final p = proj({
        'board': 'arduino_uno',
        'lang': 'cpp',
        'nodes': [nodeJ('din', 'digital_in', {'pin': 2}), nodeJ('m', 'math', {'op': 'add'})],
        'wires': [wireJ('din', 'value', 'm', 'a'), wireJ('din', 'value', 'm', 'b')],
      });
      expect(validate(p, reg, uno).errors.map((d) => d.code), contains('type_mismatch'));
    });

    test('algebraic loop is detected', () {
      final p = proj({
        'board': 'arduino_uno',
        'lang': 'cpp',
        'nodes': [nodeJ('m1', 'math', {'op': 'add'}), nodeJ('m2', 'math', {'op': 'mul'})],
        'wires': [wireJ('m1', 'out', 'm2', 'a'), wireJ('m2', 'out', 'm1', 'a')],
      });
      final r = validate(p, reg, uno);
      expect(r.errors.where((d) => d.code == 'algebraic_loop').length, 2);
    });

    test('required input left unconnected is reported', () {
      final p = proj({'board': 'arduino_uno', 'lang': 'cpp', 'nodes': [nodeJ('c', 'comparison', {'op': 'gt'})]});
      expect(validate(p, reg, uno).errors.map((d) => d.code), contains('input_missing'));
    });

    test('unsupported language is reported, never silently emitted', () {
      final p = proj({'board': 'arduino_uno', 'lang': 'micropython', 'nodes': [nodeJ('b', 'blink')]});
      expect(validate(p, reg, uno).ok, isFalse);
    });

    test('out-of-range parameter is reported', () {
      final p = proj({'board': 'arduino_uno', 'lang': 'cpp', 'nodes': [nodeJ('b', 'blink', {'duty': 100})]});
      expect(validate(p, reg, uno).errors.map((d) => d.code), contains('param_range'));
    });
  });

  group('shipped example projects', () {
    for (final name in ['blink_uno', 'lm35_fan_uno', 'if_math_uno']) {
      test('$name validates with no errors and generates code', () {
        final p = Project.fromJson(decodeObject(File('../../projects/$name.json').readAsStringSync()));
        final r = validate(p, reg, uno);
        expect(r.errors, isEmpty, reason: r.diagnostics.join('\n'));
        final code = generateCpp(buildIR(p, reg, uno));
        expect(code, contains('void setup()'));
        expect(code, contains('void loop()'));
      });
    }

    test('LM35 → Comparison → Digital Out uses the threshold and timed sampling', () {
      final p = Project.fromJson(decodeObject(File('../../projects/lm35_fan_uno.json').readAsStringSync()));
      final code = generateCpp(buildIR(p, reg, uno));
      expect(code, contains('temp_celsius > 30.0'));
      expect(code, contains('digitalWrite(8, (hot_out) ? HIGH : LOW);'));
      expect(code, contains('>= 100UL'));
    });
  });

  group('wiring rules', () {
    test('wire from float output into bool input is a type mismatch', () {
      final p = proj({
        'board': 'arduino_uno',
        'lang': 'cpp',
        'nodes': [nodeJ('t', 'lm35'), nodeJ('o', 'digital_out', {'pin': 8})],
        'wires': [wireJ('t', 'celsius', 'o', 'value')],
      });
      expect(validate(p, reg, uno).errors.map((d) => d.code), contains('type_mismatch'));
    });

    test('a second wire into the same input is rejected', () {
      final p = proj({
        'board': 'arduino_uno',
        'lang': 'cpp',
        'nodes': [nodeJ('a', 'digital_in', {'pin': 2}), nodeJ('b', 'digital_in', {'pin': 3}), nodeJ('o', 'digital_out', {'pin': 8})],
        'wires': [wireJ('a', 'value', 'o', 'value'), wireJ('b', 'value', 'o', 'value')],
      });
      expect(validate(p, reg, uno).errors.map((d) => d.code), contains('input_multi_wire'));
    });
  });

  test('template resolver refuses unknown placeholders', () {
    expect(() => resolveTemplate('x {{nope}}', {}), throwsA(isA<TemplateError>()));
  });

  test('project round-trips through JSON', () {
    final p = proj({'board': 'arduino_uno', 'lang': 'cpp', 'nodes': [nodeJ('b', 'blink')]});
    final again = Project.fromJson(jsonDecode(jsonEncode(p.toJson())) as Map<String, dynamic>);
    expect(again.nodes.single.block, 'blink');
  });
}
