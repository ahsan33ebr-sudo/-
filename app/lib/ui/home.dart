import 'package:flutter/material.dart';

import '../data/assets.dart';
import '../state/app_state.dart';
import '../strings.dart';
import 'board_view.dart';
import 'boards_view.dart';
import 'canvas.dart';
import 'code_view.dart';
import 'inspector.dart';
import 'palette.dart';
import 'problems_view.dart';
import 'project_dialogs.dart';
import 'simulator_view.dart';

/// Items of the overflow menu in the app bar.
enum _Menu { optimize, projects, importCode, examples, language, theme }

/// Main screen. Wide screens: palette | canvas | tabs.
/// Phones: canvas, a bottom action bar (add block / simplify), then tabs.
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
                PopupMenuButton<_Menu>(
                  tooltip: t('menu'),
                  icon: const Icon(Icons.more_vert),
                  onSelected: (m) => _onMenu(context, m),
                  itemBuilder: (_) => [
                    _menuItem(
                      _Menu.optimize,
                      Icons.auto_fix_high,
                      t('optimize'),
                    ),
                    _menuItem(_Menu.projects, Icons.save_alt, t('projects')),
                    _menuItem(_Menu.importCode, Icons.code, t('importCode')),
                    _menuItem(_Menu.examples, Icons.folder_open, t('examples')),
                    _menuItem(_Menu.language, Icons.translate, t('language')),
                    _menuItem(
                      _Menu.theme,
                      state.dark ? Icons.light_mode : Icons.dark_mode,
                      t('theme'),
                    ),
                  ],
                ),
              ],
            ),
            body: LayoutBuilder(
              builder: (context, c) =>
                  c.maxWidth >= 900 ? _wide(context) : _narrow(context),
            ),
          ),
        );
      },
    );
  }

  PopupMenuItem<_Menu> _menuItem(_Menu value, IconData icon, String label) =>
      PopupMenuItem<_Menu>(
        value: value,
        child: Row(
          children: [
            Icon(icon, size: 20),
            const SizedBox(width: 12),
            Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
          ],
        ),
      );

  void _onMenu(BuildContext context, _Menu m) {
    switch (m) {
      case _Menu.optimize:
        _runOptimize(context);
      case _Menu.projects:
        showProjectsDialog(context, state);
      case _Menu.importCode:
        showImportDialog(context, state);
      case _Menu.examples:
        _showExamples(context);
      case _Menu.language:
        state.toggleLanguage();
      case _Menu.theme:
        state.toggleTheme();
    }
  }

  void _showExamples(BuildContext context) {
    final t = state.strings;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('examples')),
        content: SizedBox(
          width: 320,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final e in examples)
                ListTile(
                  title: Text(state.isFa ? e.nameFa : e.nameEn),
                  onTap: () {
                    Navigator.pop(ctx);
                    state.loadProjectJson(e.json);
                  },
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(t('close')),
          ),
        ],
      ),
    );
  }

  /// Runs the block-count optimiser and reports what it did.
  void _runOptimize(BuildContext context) {
    final outcome = state.optimizeActive();
    final t = state.strings;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('optimizeTitle')),
        content: SingleChildScrollView(child: _optimizeReport(t, outcome)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(t('close')),
          ),
        ],
      ),
    );
  }

  Widget _optimizeReport(Strings t, OptimizeOutcome o) {
    final r = o.result;
    final eq = o.equivalence;
    final small = const TextStyle(fontSize: 12);
    if (o.applied) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            t('optimizeDone'),
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text('${t('blocksLabel')}: ${r.blocksBefore} → ${r.blocksAfter}'),
          if (r.codeBytesBefore > 0)
            Text(
              '${t('codeLabel')}: ${r.codeBytesBefore} → ${r.codeBytesAfter}',
            ),
          Text(t('equivalentOk'), style: small),
          const Divider(),
          for (final s in r.steps)
            Text('• ${t('step_${s.pass}')}: ${s.nodeId}', style: small),
        ],
      );
    }
    if (!r.accepted) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t('optimizeRejected')),
          if (r.rejectReason != null) Text(r.rejectReason!, style: small),
        ],
      );
    }
    if (eq != null && !eq.equivalent) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t('optimizeNotEquivalent')),
          for (final m in eq.mismatches.take(3)) Text(m, style: small),
        ],
      );
    }
    return Text(t('optimizeNone'));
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
              child: Center(
                child: Text(t('emptyProject'), textAlign: TextAlign.center),
              ),
            ),
          ),
        // Status line: never takes touches, so it cannot hide ports or block drags.
        Positioned(
          left: 8,
          right: 8,
          bottom: 8,
          child: IgnorePointer(
            child: Material(
              color: scheme.surfaceContainerHighest.withValues(alpha: 0.95),
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                child: Text(
                  pending ? t('pendingWire') : t('wireHint'),
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ),
          ),
        ),
        // Cancel is the only touch target, and only while a wire is pending.
        if (pending)
          Positioned(
            right: 8,
            bottom: 44,
            child: Material(
              color: scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(8),
              elevation: 2,
              child: TextButton(
                onPressed: state.cancelWire,
                child: Text(t('cancel')),
              ),
            ),
          ),
      ],
    );
  }

  Widget _wide(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 260,
          child: Column(
            children: [
              CanvasControls(state: state, joystickSize: 54),
              Expanded(child: PalettePanel(state: state)),
            ],
          ),
        ),
        const VerticalDivider(width: 1),
        Expanded(child: _canvasWithHint(context)),
        const VerticalDivider(width: 1),
        SizedBox(width: 380, child: _TabArea(state: state)),
      ],
    );
  }

  Widget _narrow(BuildContext context) {
    // Full-screen canvas hides the tabs, so the board has the whole screen to work in.
    if (state.canvasFull) {
      return Column(
        children: [
          Expanded(child: _canvasWithHint(context)),
          _phoneActions(context),
        ],
      );
    }
    return Column(
      children: [
        Expanded(flex: 7, child: _canvasWithHint(context)),
        _phoneActions(context),
        const Divider(height: 1),
        Expanded(flex: 4, child: _TabArea(state: state)),
      ],
    );
  }

  /// Big, thumb-sized actions for phones. The canvas keeps all its height; everything
  /// that drives the viewport either lives in the block toolbar row or above it.
  Widget _phoneActions(BuildContext context) {
    final t = state.strings;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => _showPalette(context),
                  icon: const Icon(Icons.add),
                  label: Text(t('addBlock'), overflow: TextOverflow.ellipsis),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _runOptimize(context),
                  icon: const Icon(Icons.auto_fix_high),
                  label: Text(t('optimize'), overflow: TextOverflow.ellipsis),
                ),
              ),
              IconButton(
                tooltip: state.canvasFull ? t('exitFullCanvas') : t('fullCanvas'),
                icon: Icon(
                  state.canvasFull ? Icons.fullscreen_exit : Icons.fullscreen,
                ),
                onPressed: state.toggleCanvasFull,
              ),
            ],
          ),
          const SizedBox(height: 2),
          // Viewport controls (pan joystick, zoom slider, fit) — below the canvas,
          // never on it. The canvas itself holds only blocks and block dragging.
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: CanvasControls(state: state, joystickSize: 52),
          ),
        ],
      ),
    );
  }

  /// Block list in a bottom sheet; closes after a block is added.
  void _showPalette(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => SizedBox(
        height: MediaQuery.sizeOf(ctx).height * 0.8,
        child: PalettePanel(state: state, onPicked: () => Navigator.pop(ctx)),
      ),
    );
  }
}

/// The tab strip below (or beside) the canvas. Selecting a block on the canvas
/// switches to the Inspector, so the block's settings are visible right away.
class _TabArea extends StatefulWidget {
  const _TabArea({required this.state});
  final AppState state;

  @override
  State<_TabArea> createState() => _TabAreaState();
}

class _TabAreaState extends State<_TabArea>
    with SingleTickerProviderStateMixin {
  late final TabController _controller;

  static const _inspectorIndex = 0;
  static const _count = 6;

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
    if (_controller.index != _inspectorIndex) {
      _controller.animateTo(_inspectorIndex);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final t = state.strings;
    final tabs = <(String, IconData, Widget)>[
      (t('inspector'), Icons.tune, InspectorPanel(state: state)),
      (t('code'), Icons.code, CodeView(state: state)),
      (t('simulator'), Icons.play_circle_outline, SimulatorView(state: state)),
      (
        '${t('problems')} (${state.validation.errors.length})',
        Icons.error_outline,
        ProblemsView(state: state),
      ),
      (t('boards'), Icons.developer_board, BoardsView(state: state)),
      (t('board'), Icons.memory, BoardView(state: state)),
    ];
    return Column(
      children: [
        TabBar(
          controller: _controller,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: [
            for (final tb in tabs)
              Tab(icon: Icon(tb.$2, size: 18), text: tb.$1),
          ],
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
