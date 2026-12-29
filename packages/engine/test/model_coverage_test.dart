import 'dart:convert';
import 'dart:io';

import 'package:microblock_engine/microblock_engine.dart';
import 'package:test/test.dart';

// Covers the model helpers that the rest of the suite does not reach:
// language labels and fallback, data-type mapping per target language,
// and the block definition JSON round trip.

void main() {
  group('languages', () {
    test('known names map to their enum value', () {
      expect(LangX.fromJson('python'), Lang.python);
      expect(LangX.fromJson('micropython'), Lang.micropython);
    });

    test('an unknown name falls back to C++ instead of failing', () {
      expect(LangX.fromJson('rust'), Lang.cpp);
    });

    test('every language has a readable label', () {
      expect(Lang.cpp.label, 'C++');
      expect(Lang.micropython.label, 'MicroPython');
      expect(Lang.python.label, 'Python');
      expect(Lang.csharp.label, 'C#');
    });
  });

  group('data types', () {
    test('canonical names and short aliases resolve to the same type', () {
      expect(DataTypeX.fromJson('boolT'), DataType.boolT);
      expect(DataTypeX.fromJson('bool'), DataType.boolT);
    });

    test('an unknown data type is an error, never a silent fallback', () {
      expect(() => DataTypeX.fromJson('complex'), throwsFormatException);
    });

    test('each type maps to a C++, Python and C# type name', () {
      expect(DataType.boolT.cpp, 'bool');
      expect(DataType.boolT.py, 'bool');
      expect(DataType.boolT.cs, 'bool');

      expect(DataType.intT.cpp, 'int');
      expect(DataType.intT.py, 'int');
      expect(DataType.intT.cs, 'int');

      expect(DataType.floatT.cpp, 'float');
      expect(DataType.floatT.py, 'float');
      expect(DataType.floatT.cs, 'float');

      expect(DataType.doubleT.cpp, 'double');
      expect(DataType.doubleT.py, 'float');
      expect(DataType.doubleT.cs, 'double');

      expect(DataType.stringT.cpp, 'String');
      expect(DataType.stringT.py, 'str');
      expect(DataType.stringT.cs, 'string');

      expect(DataType.anyT.cpp, 'double');
      expect(DataType.anyT.py, 'float');
      expect(DataType.anyT.cs, 'double');
    });
  });

  group('block definitions', () {
    final reg = BlockRegistry.fromDirectory(Directory('blocks'));
    final blink = reg.get('blink')!;

    test('label returns the Persian or English name by locale', () {
      expect(blink.label('fa'), blink.nameFa);
      expect(blink.label('en'), blink.nameEn);
    });

    test('a block definition survives a JSON round trip', () {
      final again = defFromJsonString(jsonEncode(blink.toJson()));
      expect(again.id, blink.id);
      expect(again.nameEn, blink.nameEn);
      expect(again.boards, blink.boards);
      expect(again.supportsLang(Lang.cpp), blink.supportsLang(Lang.cpp));
    });
  });
}
