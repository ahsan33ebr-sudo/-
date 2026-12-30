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
    return _TabArea(state: state, includePalette: includePalette);
  }
}

/// The tab strip below (or beside) the canvas. Selecting a block on the canvas
/// switches to the Inspector, so the block's settings are visible right away.
class _TabArea extends StatefulWidget {
  const _TabArea({required this.state, required this.includePalette});
  final AppState state;
  final bool includePalette;

  @override
  State<_TabArea> createState() => _TabAreaState();
}

class _TabAreaState extends State<_TabArea> with SingleTickerProviderStateMixin {
  late final TabController _controller;

  /// Palette (optional) comes first, then Inspector.
  int get _inspectorIndex => widget.includePalette ? 1 : 0;
  int get _count => widget.includePalette ? 7 : 6;

  @override
  void initState() {
    super.initState();
    _controller = TabController(length: _count, vsync: this);
    widget.state.selectTick.addListener(_onSelect);
  }

  @override
  void dispose() {
    widget.state.selectTick.removeListener(_onSelect);
    _controller.dispose();
    super.dispose();
  }

  void _onSelect() {
    if (!mounted) return;
    if (_controller.index != _inspectorIndex) _controller.animateTo(_inspectorIndex);
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final t = state.strings;
    final tabs = <(String, IconData, Widget)>[
      if (widget.includePalette) (t('palette'), Icons.widgets_outlined, PalettePanel(state: state)),
      (t('inspector'), Icons.tune, InspectorPanel(state: state)),
      (t('code'), Icons.code, CodeView(state: state)),
      (t('simulator'), Icons.play_circle_outline, SimulatorView(state: state)),
      ('${t('problems')} (${state.validation.errors.length})', Icons.error_outline, ProblemsView(state: state)),
      (t('boards'), Icons.developer_board, BoardsView(state: state)),
      (t('board'), Icons.memory, BoardView(state: state)),
    ];
    return Column(
      children: [
        TabBar(
          controller: _controller,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: [for (final tb in tabs) Tab(icon: Icon(tb.$2, size: 18), text: tb.$1)],
        ),
        Expanded(
          child: TabBarView(
            controller: _controller,
            children: [for (final tb in tabs) tb.$3],
          ),
        ),
      ],
    );
  }
}
