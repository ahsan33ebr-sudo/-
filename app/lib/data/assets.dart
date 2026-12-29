import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:microblock_engine/microblock_engine.dart';

/// A ready-made project shipped with the app.
class ExampleProject {
  ExampleProject({required this.file, required this.nameFa, required this.nameEn, required this.json});
  final String file;
  final String nameFa;
  final String nameEn;
  final String json;
}

Future<BlockRegistry> loadBlockRegistry(AssetBundle bundle) async {
  final index = jsonDecode(await bundle.loadString('assets/blocks/index.json')) as List;
  final sources = <String>[];
  for (final f in index) {
    sources.add(await bundle.loadString('assets/blocks/$f'));
  }
  return BlockRegistry.fromJsonStrings(sources);
}

Future<List<BoardDef>> loadBoards(AssetBundle bundle) async {
  final index = jsonDecode(await bundle.loadString('assets/boards/index.json')) as List;
  final out = <BoardDef>[];
  for (final f in index) {
    final text = await bundle.loadString('assets/boards/$f');
    out.add(BoardDef.fromJson(jsonDecode(text) as Map<String, dynamic>));
  }
  return out;
}

Future<BoardDef> loadBoard(AssetBundle bundle, String boardId) async {
  final text = await bundle.loadString('assets/boards/$boardId.json');
  return BoardDef.fromJson(jsonDecode(text) as Map<String, dynamic>);
}

Future<List<ExampleProject>> loadExamples(AssetBundle bundle) async {
  final index = jsonDecode(await bundle.loadString('assets/projects/index.json')) as List;
  final out = <ExampleProject>[];
  for (final e in index) {
    final m = e as Map<String, dynamic>;
    final file = m['file'] as String;
    out.add(ExampleProject(
      file: file,
      nameFa: m['name_fa'] as String,
      nameEn: m['name_en'] as String,
      json: await bundle.loadString('assets/projects/$file'),
    ));
  }
  return out;
}
