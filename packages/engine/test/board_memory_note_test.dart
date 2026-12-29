import 'dart:io';

import 'package:microblock_engine/microblock_engine.dart';
import 'package:test/test.dart';

void main() {
  test('Raspberry Pi boards carry both memory notes; others may have none', () {
    for (final id in ['rpi4', 'rpi5', 'rpi4_mcp3008', 'rpi5_mcp3008']) {
      final b = BoardDef.fromJson(decodeObject(File('boards/$id.json').readAsStringSync()));
      expect(b.memoryNote, isNotNull, reason: id);
      expect(b.memoryNoteFa, isNotNull, reason: id);
      expect(b.memoryNoteFa, contains('کارت SD'), reason: id);
    }
    final uno = BoardDef.fromJson(decodeObject(File('boards/arduino_uno.json').readAsStringSync()));
    expect(uno.memoryNoteFa, isNull);
  });
}
