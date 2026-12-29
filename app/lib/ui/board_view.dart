import 'package:flutter/material.dart';

import '../platform/download.dart';
import '../state/app_state.dart';

/// Board package info, upload limits and the (computer-side) upload steps.
class BoardView extends StatelessWidget {
  const BoardView({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final t = state.strings;
    final b = state.board;
    final fa = state.isFa;
    final code = state.code;
    String kb(int bytes) => '${(bytes / 1024).toStringAsFixed(bytes % 1024 == 0 ? 0 : 1)} KB';
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Text(t('chooseBoard'), style: const TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        DropdownButton<String>(
          value: b.id,
          isExpanded: true,
          items: [
            for (final x in state.boards)
              DropdownMenuItem(value: x.id, child: Text(fa ? x.nameFa : x.nameEn)),
          ],
          onChanged: (v) {
            if (v != null) state.setBoard(v);
          },
        ),
        const SizedBox(height: 8),
        if (state.boardChanges.isNotEmpty) ...[
          Text(t('pinsMoved')),
          for (final c in state.boardChanges)
            Text('${c.nodeId}.${c.param}: ${c.from} → ${c.to}'),
          const SizedBox(height: 8),
        ],
        if (state.boardUnresolved.isNotEmpty) ...[
          Text(t('pinsUnresolved'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
          for (final u in state.boardUnresolved) Text('${u.node}.${u.param}'),
          const SizedBox(height: 8),
        ],
        Text(fa ? b.nameFa : b.nameEn, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        _row(t('mcu'), b.mcu),
        _row(t('flash'), b.flashBytes == null ? '-' : kb(b.flashBytes!)),
        _row(t('ram'), b.ramBytes == null ? ((state.isFa ? b.memoryNoteFa : b.memoryNote) ?? '-') : kb(b.ramBytes!)),
        _row(t('uploadMethod'), '${b.uploadMethod} (${b.uploadTool})'),
        _row(t('phoneUpload'), b.phoneUploadable ? t('phoneYes') : t('phoneNo')),
        const SizedBox(height: 8),
        Text(fa ? b.phoneNoteFa : b.phoneNoteEn),
        const SizedBox(height: 12),
        Text(t('uploadSteps'), style: const TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        Text(t('step1')),
        Text(t('step2')),
        Text(t('step3')),
        const SizedBox(height: 12),
        FilledButton.icon(
          icon: const Icon(Icons.download),
          label: Text(t('download')),
          onPressed: code == null ? null : () => downloadTextFile('microblock.ino', code),
        ),
        const SizedBox(height: 8),
        Text(t('hardwareNote'), style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }

  Widget _row(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            Expanded(flex: 4, child: Text(k)),
            Expanded(flex: 5, child: Text(v, style: const TextStyle(fontWeight: FontWeight.w600))),
          ],
        ),
      );
}
