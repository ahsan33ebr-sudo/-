/// Usage: dart run bin/mbgen.dart <project.json> <out.ino>
/// Validates a project against the block/board packages and writes C++ (or Python, for lang "python") code.
import 'dart:convert';
import 'dart:io';

import 'package:microblock_engine/microblock_engine.dart';

void main(List<String> args) {
  if (args.length != 2) {
    stderr.writeln('usage: mbgen <project.json> <out.ino>');
    exit(64);
  }
  final root = Platform.script.resolve('../').toFilePath();
  final reg = BlockRegistry.fromDirectory(Directory('${root}blocks'));
  final boardFile = File('${root}boards/${Project.fromJson(jsonDecode(File(args[0]).readAsStringSync()) as Map<String, dynamic>).boardId}.json');
  final board = BoardDef.fromJson(decodeObject(boardFile.readAsStringSync()));
  final project = Project.fromJson(jsonDecode(File(args[0]).readAsStringSync()) as Map<String, dynamic>);

  final result = validate(project, reg, board);
  for (final d in result.diagnostics) {
    stdout.writeln(d);
  }
  if (!result.ok) {
    stderr.writeln('Validation failed: ${result.errors.length} error(s). No code written.');
    exit(1);
  }
  final ir = buildIR(project, reg, board);
  File(args[1])
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(ir.lang == Lang.python ? generatePython(ir) : generateCpp(ir));
  stdout.writeln('Wrote ${args[1]}');
}
