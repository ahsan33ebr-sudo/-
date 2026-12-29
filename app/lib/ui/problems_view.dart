import 'package:flutter/material.dart';
import 'package:microblock_engine/microblock_engine.dart';

import '../state/app_state.dart';

/// Validation results. Tapping a problem selects the block that caused it.
class ProblemsView extends StatelessWidget {
  const ProblemsView({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final t = state.strings;
    final ds = state.validation.diagnostics;
    if (ds.isEmpty) {
      return Center(child: Text(t('noProblems')));
    }
    final errors = state.validation.errors.length;
    final warnings = state.validation.warnings.length;
    return ListView(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Text('$errors ${t('errorsCount')} · $warnings ${t('warningsCount')}'),
        ),
        for (final d in ds)
          ListTile(
            dense: true,
            leading: Icon(
              d.severity == Severity.error ? Icons.error_outline : Icons.warning_amber,
              color: d.severity == Severity.error ? Theme.of(context).colorScheme.error : Colors.orange,
            ),
            title: Text(state.isFa ? d.messageFa : d.messageEn),
            subtitle: Text('${d.code}${d.nodeId == null ? '' : ' · ${d.nodeId}'}'),
            onTap: d.nodeId == null ? null : () => state.select(d.nodeId),
          ),
      ],
    );
  }
}
