import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../platform/download.dart';
import '../state/app_state.dart';

/// Lines that belong to a block: its `// @block <id>` marker and the statements after it.
Set<int> blockLines(List<String> lines, String? blockId) {
  if (blockId == null) return {};
  final marker = '// @block $blockId';
  final out = <int>{};
  for (var i = 0; i < lines.length; i++) {
    if (lines[i].trim() != marker) continue;
    out.add(i);
    for (var j = i + 1; j < lines.length; j++) {
      final l = lines[j];
      if (l.trim().startsWith('// @block') || l.startsWith('void ') || l.startsWith('}')) break;
      out.add(j);
    }
  }
  return out;
}

/// Generated C++ with the selected block highlighted. Always left-to-right.
class CodeView extends StatelessWidget {
  const CodeView({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final t = state.strings;
    final code = state.code;
    if (code == null) {
      final errors = state.validation.errors;
      return Padding(
        padding: const EdgeInsets.all(12),
        child: ListView(
          children: [
            Text(
              state.nodes.isEmpty ? t('emptyProject') : t('codeUnavailable'),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            for (final e in errors.take(20))
              Text('• ${state.isFa ? e.messageFa : e.messageEn}'),
          ],
        ),
      );
    }
    final lines = code.split('\n');
    final hl = blockLines(lines, state.selectedId);
    final color = Theme.of(context).colorScheme.primary.withValues(alpha: 0.18);
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton.icon(
                icon: const Icon(Icons.copy, size: 18),
                label: Text(t('copy')),
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: code));
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('copied'))));
                  }
                },
              ),
              TextButton.icon(
                icon: const Icon(Icons.download, size: 18),
                label: Text(t('download')),
                onPressed: () => downloadTextFile('microblock.ino', code),
              ),
            ],
          ),
          Expanded(
            child: Container(
              width: double.infinity,
              color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF111418) : const Color(0xFFF5F5F5),
              child: SingleChildScrollView(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.all(8),
                  child: IntrinsicWidth(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (var i = 0; i < lines.length; i++)
                          Container(
                            color: hl.contains(i) ? color : null,
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Text(
                              lines[i].isEmpty ? ' ' : lines[i],
                              style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5, height: 1.35),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
