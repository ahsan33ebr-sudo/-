/// Usage: dart run bin/mbmatrix.dart <outDir> <boardId> [<boardId> ...]
/// For every smoke project in ../../projects/smoke: re-assigns its pins to each board (remapPins),
/// validates, and writes <outDir>/<board>/<name>.ino plus a manifest line per project.
/// Compilation is done by the caller (tool_block_matrix.py) so each board's FQBN is used.
import 'dart:convert';
import 'dart:io';

import 'package:microblock_engine/microblock_engine.dart';

void main(List<String> args) {
  if (args.length < 2) {
    stderr.writeln('usage: mbmatrix <outDir> <boardId> ...');
    exit(64);
  }
  final outDir = args[0];
  final root = Platform.script.resolve('../').toFilePath();
  final reg = BlockRegistry.fromDirectory(Directory('${root}blocks'));
  final files = Directory('${root}../../projects/smoke').listSync().whereType<File>().where((f) => f.path.endsWith('.json')).toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  final manifest = <Map<String, dynamic>>[];
  for (final boardId in args.sublist(1)) {
    final board = BoardDef.fromJson(decodeObject(File('${root}boards/$boardId.json').readAsStringSync()));
    for (final f in files) {
      final name = f.uri.pathSegments.last.replaceAll('.json', '');
      final src = Project.fromJson(jsonDecode(f.readAsStringSync()) as Map<String, dynamic>);
      final re = remapPins(src, reg, board);
      final r = validate(re.project, reg, board);
      final entry = <String, dynamic>{
        'board': boardId,
        'name': name,
        'remapped': re.changes.length,
        'unresolved': re.unresolved.length,
        'valid': r.ok,
        'errors': [for (final e in r.errors) e.code],
        'code': null,
      };
      if (r.ok) {
        try {
          final code = generateCpp(buildIR(re.project, reg, board));
          final dir = Directory('$outDir/$boardId/$name')..createSync(recursive: true);
          File('${dir.path}/$name.ino').writeAsStringSync(code);
          entry['code'] = '${dir.path}/$name.ino';
        } catch (e) {
          entry['errors'] = ['codegen: $e'];
        }
      }
      manifest.add(entry);
    }
  }
  File('$outDir/manifest.json').writeAsStringSync(const JsonEncoder.withIndent(' ').convert(manifest));
  stdout.writeln('wrote ${manifest.length} entries');
}
