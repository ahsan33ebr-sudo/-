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

  Simulator sim(Project p, {SimInputs? inputs}) => Simulator.create(p, reg, uno, inputs: inputs);

  group('LCD number (HD44780, 4-bit, no library)', () {
    test('label and value on row 0 from column 0, padded to 16 characters', () {
      final inputs = SimInputs(analog: {0: 3.3});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('lcd', 'lcd_num', {'row': 0, 'col': 0, 'label': 'V: ', 'decimals': 2}),
      ], [w('a', 'value', 'lcd', 'value')]);
      final s = sim(p, inputs: inputs);
      s.run(10);
      expect(s.lcdRow('lcd', 0), 'V: 3.30         ');
      expect(s.lcdRow('lcd', 0)!.length, 16);
    });

    test('row 1 and a column offset leave the other row untouched', () {
      final p = mk([n('lcd', 'lcd_num', {'row': 1, 'col': 4, 'label': 'T=', 'decimals': 1, 'value_default': 25})]);
      final s = sim(p);
      s.run(10);
      expect(s.lcdRow('lcd', 1), '    T=25.0      ');
      expect(s.lcdRow('lcd', 0), '                ');
    });

    test('text that does not fit is cut at the right edge', () {
      final p = mk([n('lcd', 'lcd_num', {'row': 0, 'col': 10, 'label': 'ABCDEFGHIJKLMNOP', 'decimals': 0})]);
      final s = sim(p);
      s.run(10);
      expect(s.lcdRow('lcd', 0), '          ABCDEF');
    });

    test('a value change is shown on the next update', () {
      final inputs = SimInputs(analog: {0: 1.0});
      final p = mk([
        n('a', 'analog_in', {'pin': 0}),
        n('lcd', 'lcd_num', {'row': 0, 'col': 0, 'label': 'x', 'decimals': 0}),
      ], [w('a', 'value', 'lcd', 'value')]);
      final s = sim(p, inputs: inputs);
      s.run(10);
      expect(s.lcdRow('lcd', 0)!.startsWith('x1'), true);
      inputs.analog[0] = 42.0;
      s.run(10);
      expect(s.lcdRow('lcd', 0)!.startsWith('x42'), true);
    });

    test('generated code has the HD44780 init, the pin writes and the number conversion', () {
      final code = generateCpp(buildIR(mk([
        n('lcd', 'lcd_num', {'rs': 12, 'en': 11, 'd4': 5, 'd5': 4, 'd6': 3, 'd7': 2, 'row': 0, 'col': 0, 'label': 'V: ', 'decimals': 2}),
      ]), reg, uno));
      expect(code, contains('void lcd_init()'));
      expect(code, contains('pinMode(12, OUTPUT);'));
      expect(code, contains('dtostrf('));
      expect(code, contains('snprintf(line_, sizeof(line_), "%s%s", "V: ", buf_);'));
      expect(code, contains('lcd_at(0, 0, line_, (16 - 0));'));
    });

    test('validation: a non-ASCII label is an error', () {
      final p = mk([n('lcd', 'lcd_num', {'label': 'ولتاژ: '})]);
      expect(validate(p, reg, uno).errors.map((d) => d.code), contains('lcd_text'));
    });
  });
}
