import 'package:flutter/material.dart';

import '../data/assets.dart';
import '../state/app_state.dart';
import 'board_view.dart';
import 'boards_view.dart';
import 'canvas.dart';
import 'code_view.dart';
import 'inspector.dart';
import 'palette.dart';
import 'problems_view.dart';
import 'simulator_view.dart';

/// Main screen. Wide screens: palette | canvas | tabs. Phones: canvas above, tabs below.
class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.state, required this.examples});
  final AppState state;
  final List<ExampleProject> examples;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final t = state.strings;
        return Directionality(
          textDirection: state.isFa ? TextDirection.rtl : TextDirection.ltr,
          child: Scaffold(
            appBar: AppBar(
              title: Text(t('appTitle')),
              actions: [
                IconButton(
                  tooltip: t('undo'),
                  icon: const Icon(Icons.undo),
                  onPressed: state.canUndo ? state.undo : null,
                ),
                IconButton(
                  tooltip: t('redo'),
                  icon: const Icon(Icons.redo),
                  onPressed: state.canRedo ? state.redo : null,
                ),
                PopupMenuButton<ExampleProject>(
                  tooltip: t('examples'),
                  icon: const Icon(Icons.folder_open),
                  onSelected: (e) => state.loadProjectJson(e.json),
                  itemBuilder: (_) => [
                    for (final e in examples)
                      PopupMenuItem(value: e, child: Text(state.isFa ? e.nameFa : e.nameEn)),
                  ],
                ),
                IconButton(
                  tooltip: t('language'),
                  icon: const Icon(Icons.translate),
                  onPressed: state.toggleLanguage,
                ),
                IconButton(
                  tooltip: t('theme'),
                  icon: Icon(state.dark ? Icons.light_mode : Icons.dark_mode),
                  onPressed: state.toggleTheme,
                ),
              ],
            ),
            body: LayoutBuilder(
              builder: (context, c) => c.maxWidth >= 900 ? _wide(context) : _narrow(context),
            ),
          ),
        );
      },
    );
  }

  Widget _canvasWithHint(BuildContext context) {
    final t = state.strings;
    final scheme = Theme.of(context).colorScheme;
    final pending = state.pendingFrom != null;
    return Stack(
      children: [
        Positioned.fill(child: BlockCanvas(state: state)),
        if (state.nodes.isEmpty)
          Positioned.fill(
            child: IgnorePointer(
              child: Center(child: Text(t('emptyProject'), textAlign: TextAlign.center)),
            ),
          ),
        Positioned(
          left: 8,
          right: 8,
          bottom: 8,
          child: Material(
            color: scheme.surfaceContainerHighest.withValues(alpha: 0.95),
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      pending ? t('pendingWire') : t('wireHint'),
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  if (pending)
                    TextButton(onPressed: state.cancelWire, child: Text(t('cancel'))),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _wide(BuildContext context) {
    return Row(
      children: [
        SizedBox(width: 260, child: PalettePanel(state: state)),
        const VerticalDivider(width: 1),
        Expanded(child: _canvasWithHint(context)),
        const VerticalDivider(width: 1),
        SizedBox(width: 380, child: _tabs(context, includePalette: false)),
      ],
    );
  }

  Widget _narrow(BuildContext context) {
    return Column(
      children: [
        Expanded(flex: 5, child: _canvasWithHint(context)),
        const Divider(height: 1),
        Expanded(flex: 6, child: _tabs(context, includePalette: true)),
      ],
    );
  }

  Widget _tabs(BuildContext context, {required bool includePalette}) {
    final t = state.strings;
    final tabs = <(String, Widget)>[
      if (includePalette) (t('palette'), PalettePanel(state: state)),
      (t('inspector'), InspectorPanel(state: state)),
      (t('code'), CodeView(state: state)),
      (t('simulator'), SimulatorView(state: state)),
      ('${t('problems')} (${state.validation.errors.length})', ProblemsView(state: state)),
      (t('boards'), BoardsView(state: state)),
      (t('board'), BoardView(state: state)),
    ];
    return DefaultTabController(
      length: tabs.length,
      child: Column(
        children: [
          TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [for (final tb in tabs) Tab(text: tb.$1)],
          ),
          Expanded(child: TabBarView(children: [for (final tb in tabs) tb.$2])),
        ],
      ),
    );
  }
}
