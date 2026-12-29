/// Loads block definitions from JSON (one block per file, or a list of JSON strings).
library;

import 'dart:convert';
import 'dart:io';

import 'model.dart';

class BlockRegistry {
  final Map<String, BlockDefinition> _blocks;
  BlockRegistry._(this._blocks);

  factory BlockRegistry.fromJsonStrings(Iterable<String> sources) {
    final map = <String, BlockDefinition>{};
    for (final s in sources) {
      final def = defFromJsonString(s);
      if (map.containsKey(def.id)) {
        throw StateError('Duplicate block id: ${def.id}');
      }
      map[def.id] = def;
    }
    return BlockRegistry._(map);
  }

  /// Loads every `*.json` file in [dir].
  factory BlockRegistry.fromDirectory(Directory dir) {
    final files = dir.listSync().whereType<File>().where((f) => f.path.endsWith('.json')).toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    return BlockRegistry.fromJsonStrings(files.map((f) => f.readAsStringSync()));
  }

  BlockDefinition? get(String id) => _blocks[id];
  Iterable<BlockDefinition> get all => _blocks.values;
  int get length => _blocks.length;
}

/// Decodes a JSON string into a generic map (helper for board files).
Map<String, dynamic> decodeObject(String s) => jsonDecode(s) as Map<String, dynamic>;
