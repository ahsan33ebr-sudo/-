import 'package:flutter/material.dart';
import 'package:microblock_engine/microblock_engine.dart';

import '../state/app_state.dart';
import 'block_style.dart';

/// Searchable list of all blocks grouped by category. Tap to add to the canvas.
class PalettePanel extends StatefulWidget {
  const PalettePanel({super.key, required this.state, this.onPicked});
  final AppState state;

  /// Called after a block was added (the phone bottom sheet closes on it).
  final VoidCallback? onPicked;

  @override
  State<PalettePanel> createState() => _PalettePanelState();
}

class _PalettePanelState extends State<PalettePanel> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    final t = s.strings;
    final q = _query.trim().toLowerCase();
    final blocks = s.registry.all.where((d) {
      if (q.isEmpty) return true;
      return d.nameFa.toLowerCase().contains(q) ||
          d.nameEn.toLowerCase().contains(q) ||
          d.id.contains(q) ||
          d.category.contains(q);
    }).toList()
      ..sort((a, b) => a.category.compareTo(b.category));

    final groups = <String, List<BlockDefinition>>{};
    for (final b in blocks) {
      groups.putIfAbsent(b.category, () => []).add(b);
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: TextField(
            decoration: InputDecoration(
              isDense: true,
              prefixIcon: const Icon(Icons.search),
              hintText: t('search'),
              border: const OutlineInputBorder(),
            ),
            onChanged: (v) => setState(() => _query = v),
          ),
        ),
        Expanded(
          child: ListView(
            children: [
              for (final entry in groups.entries) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 2),
                  child: Text(
                    t('cat_${entry.key}') == 'cat_${entry.key}' ? entry.key : t('cat_${entry.key}'),
                    style: TextStyle(color: categoryColor(entry.key), fontWeight: FontWeight.bold),
                  ),
                ),
                for (final def in entry.value)
                  ListTile(
                    dense: true,
                    leading: CircleAvatar(
                      radius: 14,
                      backgroundColor: categoryColor(def.category),
                      child: Icon(categoryIcon(def.category), size: 16, color: Colors.white),
                    ),
                    title: Text(s.isFa ? def.nameFa : def.nameEn),
                    subtitle: Text(
                      s.isFa ? def.descFa : def.descEn,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: const Icon(Icons.add_circle_outline),
                    onTap: () {
                      s.addBlock(def.id);
                      widget.onPicked?.call();
                    },
                  ),
              ],
              if (groups.isEmpty)
                const Padding(padding: EdgeInsets.all(16), child: Text('—')),
            ],
          ),
        ),
      ],
    );
  }
}
