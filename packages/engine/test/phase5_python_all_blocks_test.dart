import 'dart:io';

import 'package:microblock_engine/microblock_engine.dart';
import 'package:test/test.dart';

// Sweep over every block that has a Python template, on each Raspberry Pi package.
// Each block is placed alone with default parameters and no wires. The check is that
// validation passes (or reports only unwired-input errors), that the generated Python
// has no unresolved placeholders, and that it passes py_compile. Not hardware-tested.

final List<String> pinRejected = [];

const List<String> piBoards = ['rpi4', 'rpi5', 'rpi4_mcp3008', 'rpi5_mcp3008'];

void main() {
  tearDownAll(() => stdout.writeln('pin-config rejected (expected, not generator bug): ${pinRejected.length}\n  ${pinRejected.join('\n  ')}'));
  final reg = BlockRegistry.fromDirectory(Directory('blocks'));
  final boards = <String, BoardDef>{
    for (final id in piBoards)
      id: BoardDef.fromJson(decodeObject(File('sbc_staging/$id.json').readAsStringSync())),
  };

  final defs = reg.all.toList()..sort((a, b) => a.id.compareTo(b.id));
  for (final block in defs) {
    final name = block.id;
    if (block.code[Lang.python] == null) continue;
    if (block.id.startsWith('link_')) continue; // multi-board only; covered by multiboard_python_test.dart
    for (final boardId in piBoards) {
      if (!block.supportsBoard(boardId)) continue;
      test('$name on $boardId: validates and generates compilable Python', () async {
        final project = Project.fromJson({
          'board': boardId,
          'lang': 'python',
          'nodes': [
            {'id': 'n1', 'block': name},
          ],
          'wires': <Map<String, dynamic>>[],
        });
        final board = boards[boardId]!;
        final r = validate(project, reg, board);
        final hard = r.errors.where((e) => e.code != 'input_missing').toList();
        if (hard.any((e) => e.code == 'pin_invalid')) {
          // Default pin is not valid on this board (for example no ADC on a bare Pi).
          // The validator refuses it; that is the intended behaviour, not a generator bug.
          pinRejected.add('$name@$boardId');
          return;
        }
        expect(hard, isEmpty, reason: r.diagnostics.join('\n'));
        final code = generatePython(buildIR(project, reg, board));
        expect(code, isNot(contains('{{')));
        final dir = await Directory.systemTemp.createTemp('mb_py_all_');
        try {
          final f = File('${dir.path}/program.py')..writeAsStringSync(code);
          final pc = await Process.run('python3', ['-m', 'py_compile', f.path]);
          expect(pc.exitCode, 0, reason: '${pc.stdout}\n${pc.stderr}');
        } finally {
          await dir.delete(recursive: true);
        }
      });
    }
  }

  // Blocks the default pins do not fit on a bare Pi. Same checks, with a Pi PWM pin (BCM 18)
  // and, for the analog blocks, the MCP3008 variant. Not hardware-tested.
  final explicit = <(String, String, Map<String, dynamic>)>[
    ('pwm', 'rpi4', {'pin': 18}),
    ('pwm', 'rpi5', {'pin': 18}),
    ('dc_motor', 'rpi4', {'pwm_pin': 18, 'dir_pin': 23}),
    ('dc_motor', 'rpi5', {'pwm_pin': 18, 'dir_pin': 23}),
    ('ldr', 'rpi4_mcp3008', {}),
    ('ldr', 'rpi5_mcp3008', {}),
    ('ntc', 'rpi4_mcp3008', {}),
    ('ntc', 'rpi5_mcp3008', {}),
  ];
  for (final (name, boardId, params) in explicit) {
    test('$name on $boardId with explicit pins: validates and generates compilable Python', () async {
      final project = Project.fromJson({
        'board': boardId,
        'lang': 'python',
        'nodes': [
          {'id': 'n1', 'block': name, if (params.isNotEmpty) 'params': params},
        ],
        'wires': <Map<String, dynamic>>[],
      });
      final board = boards[boardId]!;
      final r = validate(project, reg, board);
      final hard = r.errors.where((e) => e.code != 'input_missing').toList();
      expect(hard, isEmpty, reason: r.diagnostics.join('\n'));
      final code = generatePython(buildIR(project, reg, board));
      expect(code, isNot(contains('{{')));
      final dir = await Directory.systemTemp.createTemp('mb_py_all_');
      try {
        final f = File('${dir.path}/program.py')..writeAsStringSync(code);
        final pc = await Process.run('python3', ['-m', 'py_compile', f.path]);
        expect(pc.exitCode, 0, reason: '${pc.stdout}\n${pc.stderr}');
      } finally {
        await dir.delete(recursive: true);
      }
    });
  }
}
