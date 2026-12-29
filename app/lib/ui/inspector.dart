import 'package:flutter/material.dart';
import 'package:microblock_engine/microblock_engine.dart';

import '../state/app_state.dart';
import 'block_style.dart';

/// Settings of the selected block: parameters, guide (?), delete.
class InspectorPanel extends StatelessWidget {
  const InspectorPanel({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final t = state.strings;
    final id = state.selectedId;
    final node = id == null ? null : state.nodeById(id);
    final def = id == null ? null : state.definitionOf(id);
    if (node == null || def == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(t('noSelection'), textAlign: TextAlign.center),
        ),
      );
    }
    final diags = state.diagnosticsFor(node.id);
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Row(
          children: [
            CircleAvatar(
              radius: 14,
              backgroundColor: categoryColor(def.category),
              child: Icon(categoryIcon(def.category), size: 16, color: Colors.white),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                state.isFa ? def.nameFa : def.nameEn,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            IconButton(
              tooltip: t('guide'),
              icon: const Icon(Icons.help_outline),
              onPressed: () => _showGuide(context, def),
            ),
            IconButton(
              tooltip: t('delete'),
              icon: const Icon(Icons.delete_outline),
              onPressed: () => state.removeNode(node.id),
            ),
          ],
        ),
        Text('ID: ${node.id}', style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 8),
        for (final d in diags)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              state.isFa ? d.messageFa : d.messageEn,
              style: TextStyle(
                color: d.severity == Severity.error ? Theme.of(context).colorScheme.error : Colors.orange.shade800,
              ),
            ),
          ),
        const Divider(),
        for (final p in def.params)
          _ParamEditor(
            key: ValueKey('${node.id}.${p.name}.${state.paramValue(node, p)}'),
            state: state,
            node: node,
            param: p,
          ),
      ],
    );
  }

  void _showGuide(BuildContext context, BlockDefinition def) {
    final s = state;
    final g = s.isFa ? def.guide.fa : def.guide.en;
    final t = s.strings;
    final rows = <(String, String)>[
      (t('purpose'), g.purpose),
      (t('inputs'), g.inputs),
      (t('outputs'), g.outputs),
      (t('params'), g.params),
      (t('formula'), g.formula),
      (t('wiring'), g.wiring),
      (t('example'), g.example),
      (t('errors'), g.errors),
    ];
    showDialog<void>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: s.isFa ? TextDirection.rtl : TextDirection.ltr,
        child: AlertDialog(
          title: Text('${t('guideTitle')}: ${s.isFa ? def.nameFa : def.nameEn}'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: g.purpose.isEmpty
                  ? Text(t('noGuide'))
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final r in rows)
                          if (r.$2.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(r.$1, style: const TextStyle(fontWeight: FontWeight.bold)),
                                  Text(r.$2),
                                ],
                              ),
                            ),
                      ],
                    ),
            ),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(t('close')))],
        ),
      ),
    );
  }
}

String _toLatinDigits(String s) {
  const fa = '۰۱۲۳۴۵۶۷۸۹';
  final b = StringBuffer();
  for (final ch in s.split('')) {
    final i = fa.indexOf(ch);
    b.write(i >= 0 ? '$i' : ch);
  }
  return b.toString().replaceAll('٫', '.').replaceAll(',', '.');
}

class _ParamEditor extends StatefulWidget {
  const _ParamEditor({super.key, required this.state, required this.node, required this.param});
  final AppState state;
  final Node node;
  final Param param;

  @override
  State<_ParamEditor> createState() => _ParamEditorState();
}

class _ParamEditorState extends State<_ParamEditor> {
  String? _error;

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    final p = widget.param;
    final label = s.isFa ? p.labelFa : p.labelEn;
    final value = s.paramValue(widget.node, p);
    final t = s.strings;

    Widget control;
    switch (p.kind) {
      case 'pin':
        final kind = PinKindX.fromJson(p.pinType ?? 'digital');
        final pins = s.board.pins.where((bp) => bp.kinds.contains(kind)).toList();
        final current = value is num ? value.toInt() : null;
        control = DropdownButtonFormField<int>(
          isExpanded: true,
          initialValue: pins.any((bp) => bp.code == current) ? current : null,
          decoration: InputDecoration(labelText: label, isDense: true),
          hint: Text(t('pinUnset')),
          items: [
            for (final bp in pins) DropdownMenuItem(value: bp.code, child: Text(bp.name)),
          ],
          onChanged: (v) {
            if (v != null) s.setParam(widget.node.id, p.name, v);
          },
        );
      case 'enum':
        final options = p.options ?? const <EnumOption>[];
        control = DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: options.any((o) => o.value == value) ? value as String : null,
          decoration: InputDecoration(labelText: label, isDense: true),
          items: [
            for (final o in options)
              DropdownMenuItem(value: o.value, child: Text(s.isFa ? o.labelFa : o.labelEn)),
          ],
          onChanged: (v) {
            if (v != null) s.setParam(widget.node.id, p.name, v);
          },
        );
      case 'list':
      case 'expr':
      case 'exprlist':
      case 'string':
        final text = value is List ? value.join(', ') : '$value';
        control = TextFormField(
          initialValue: text,
          decoration: InputDecoration(
            labelText: label,
            helperText: t('listHelp'),
            errorText: _error,
            isDense: true,
          ),
          onFieldSubmitted: (raw) {
            final clean = _toLatinDigits(raw.trim());
            final ok = switch (p.kind) {
              'expr' => clean.isNotEmpty,
              'string' => true,
              'exprlist' => splitExprs(clean).isNotEmpty,
              _ => parseList(clean) != null,
            };
            if (!ok) {
              setState(() => _error = t('value'));
              return;
            }
            setState(() => _error = null);
            s.setParam(widget.node.id, p.name, p.kind == 'string' ? raw : clean);
          },
        );
      case 'bool':
        control = SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text(label),
          value: value == true,
          onChanged: (v) => s.setParam(widget.node.id, p.name, v),
        );
      default:
        control = TextFormField(
          initialValue: value is num ? '$value' : '$value',
          keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
          decoration: InputDecoration(
            labelText: label,
            suffixText: p.unit,
            helperText: p.min != null || p.max != null ? '${p.min ?? '-∞'} … ${p.max ?? '∞'}' : null,
            errorText: _error,
            isDense: true,
          ),
          onFieldSubmitted: (text) {
            final parsed = double.tryParse(_toLatinDigits(text.trim()));
            if (parsed == null || (p.kind == 'int' && parsed != parsed.roundToDouble())) {
              setState(() => _error = t('value'));
              return;
            }
            setState(() => _error = null);
            s.setParam(widget.node.id, p.name, p.kind == 'int' ? parsed.toInt() : parsed);
          },
        );
    }
    return Padding(padding: const EdgeInsets.only(bottom: 10), child: control);
  }
}
