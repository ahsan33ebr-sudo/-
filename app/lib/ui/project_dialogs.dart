import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:microblock_engine/microblock_engine.dart';

import '../state/app_state.dart';

/// Saved projects: save the current one, open, rename, delete, or start a new empty one.
/// The current project is saved to the library before it is replaced, so nothing is lost.
Future<void> showProjectsDialog(BuildContext context, AppState state) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => _ProjectsDialog(state: state),
  );
}

class _ProjectsDialog extends StatefulWidget {
  const _ProjectsDialog({required this.state});
  final AppState state;

  @override
  State<_ProjectsDialog> createState() => _ProjectsDialogState();
}

class _ProjectsDialogState extends State<_ProjectsDialog> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  String _stamp(DateTime d) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
  }

  void _save() {
    final s = widget.state;
    final name = _name.text.trim().isEmpty ? _stamp(DateTime.now()) : _name.text.trim();
    s.library.save(name, s.projectJson());
    _name.clear();
    setState(() {});
  }

  void _open(String json) {
    widget.state.loadProjectJson(json);
    Navigator.pop(context);
  }

  void _new() {
    final s = widget.state;
    if (s.nodes.isNotEmpty) {
      s.library.save('${s.strings('beforeNew')} ${_stamp(DateTime.now())}', s.projectJson());
    }
    s.newProject();
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    final t = s.strings;
    final items = s.library.list();
    return Directionality(
      textDirection: s.isFa ? TextDirection.rtl : TextDirection.ltr,
      child: AlertDialog(
        title: Text(t('projectsTitle')),
        content: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _name,
                decoration: InputDecoration(labelText: t('projectName'), isDense: true),
                onSubmitted: (_) => _save(),
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: _save,
                icon: const Icon(Icons.save),
                label: Text(t('saveProject')),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _new,
                icon: const Icon(Icons.add_box_outlined),
                label: Text(t('newProject')),
              ),
              const Divider(height: 24),
              if (items.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(t('noSavedProjects')),
                ),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 340),
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final e in items)
                      ListTile(
                        key: ValueKey('saved_${e.id}'),
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(e.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text('${t('savedAt')}${_stamp(e.savedAt)}'),
                        onTap: () => _open(e.json),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: t('renameProject'),
                              icon: const Icon(Icons.edit, size: 18),
                              onPressed: () async {
                                final name = await _askName(context, e.name);
                                if (name != null) {
                                  s.library.rename(e.id, name);
                                  setState(() {});
                                }
                              },
                            ),
                            IconButton(
                              tooltip: t('deleteProject'),
                              icon: const Icon(Icons.delete_outline, size: 18),
                              onPressed: () {
                                s.library.delete(e.id);
                                setState(() {});
                              },
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(t('close'))),
        ],
      ),
    );
  }

  Future<String?> _askName(BuildContext context, String current) {
    final c = TextEditingController(text: current);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: TextField(controller: c, autofocus: true, decoration: InputDecoration(labelText: widget.state.strings('projectName'))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(widget.state.strings('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(widget.state.strings('renameProject'))),
        ],
      ),
    ).whenComplete(c.dispose);
  }
}

/// Converts pasted Arduino code into blocks. Shows what became blocks and what did not
/// (with line numbers), then opens the result as a new project.
Future<void> showImportDialog(BuildContext context, AppState state) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => _ImportDialog(state: state),
  );
}

class _ImportDialog extends StatefulWidget {
  const _ImportDialog({required this.state});
  final AppState state;

  @override
  State<_ImportDialog> createState() => _ImportDialogState();
}

class _ImportDialogState extends State<_ImportDialog> {
  final _code = TextEditingController();
  SketchImportResult? _result;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _convert() {
    setState(() => _result = widget.state.importSketch(_code.text));
  }

  void _open() {
    final s = widget.state;
    final r = _result;
    if (r == null) return;
    if (s.nodes.isNotEmpty) {
      s.library.save('${s.strings('beforeImport')} ${DateTime.now().toIso8601String().substring(0, 16)}', s.projectJson());
    }
    final messenger = ScaffoldMessenger.maybeOf(context);
    final message = s.strings('importKeepBefore');
    s.loadProjectJson(jsonEncode(r.project.toJson()));
    Navigator.pop(context);
    messenger?.showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    final t = s.strings;
    final r = _result;
    final small = Theme.of(context).textTheme.bodySmall;
    return Directionality(
      textDirection: s.isFa ? TextDirection.rtl : TextDirection.ltr,
      child: AlertDialog(
        title: Text(t('importTitle')),
        content: SizedBox(
          width: 380,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  key: const ValueKey('import_code'),
                  controller: _code,
                  minLines: 6,
                  maxLines: 10,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                  decoration: InputDecoration(hintText: t('importHint'), border: const OutlineInputBorder()),
                ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  key: const ValueKey('import_convert'),
                  onPressed: _convert,
                  icon: const Icon(Icons.transform),
                  label: Text(t('importConvert')),
                ),
                if (r != null) ...[
                  const Divider(height: 24),
                  if (r.project.nodes.isEmpty) Text(t('importNothing')),
                  if (r.project.nodes.isNotEmpty) ...[
                    Text('${t('importConverted')}: ${r.project.nodes.length}',
                        style: Theme.of(context).textTheme.titleSmall),
                    for (final line in r.converted) Text('• $line', style: small),
                  ],
                  if (r.skipped.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text('${t('importSkipped')}: ${r.skipped.length}',
                        style: Theme.of(context).textTheme.titleSmall),
                    for (final sk in r.skipped)
                      Text('${sk.line}: ${sk.text}\n   ${sk.reason}', style: small),
                  ],
                  if (r.problems.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(t('importProblems'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
                    for (final p in r.problems) Text(p, style: small),
                  ],
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    key: const ValueKey('import_open'),
                    onPressed: r.project.nodes.isEmpty ? null : _open,
                    icon: const Icon(Icons.open_in_new),
                    label: Text(t('importOpen')),
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(t('close'))),
        ],
      ),
    );
  }
}
