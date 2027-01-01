import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:microblock_engine/microblock_engine.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../strings.dart';
import 'library.dart';

/// Geometry shared by the canvas painters and the block cards (world coordinates).
class CanvasGeometry {
  /// Side of the square canvas. Hit testing only reaches children inside this square,
  /// so a block origin must stay inside it (see [clampOrigin]).
  static const canvasExtent = 3000.0;
  static const cardWidth = 200.0;
  static const headerHeight = 30.0;
  static const rowHeight = 24.0;

  static double cardHeight(BlockDefinition def) {
    final rows = def.inputs.length > def.outputs.length
        ? def.inputs.length
        : def.outputs.length;
    return headerHeight + (rows == 0 ? 12 : rows * rowHeight) + 8;
  }

  /// Keeps a card origin inside the canvas. A card dragged above or left of the
  /// origin would sit outside the hit-test area, so it could no longer be selected or wired.
  static Offset clampOrigin(Offset o) => Offset(
    o.dx.clamp(0.0, canvasExtent - cardWidth),
    o.dy.clamp(0.0, canvasExtent - cardWidth),
  );

  /// Centre of the dot drawn in row [index] (dots sit 12 px inside the card edge).
  static const dotInset = 12.0;

  static Offset inputPort(Offset nodeOrigin, int index) => Offset(
    nodeOrigin.dx + dotInset,
    nodeOrigin.dy + headerHeight + index * rowHeight + rowHeight / 2,
  );

  static Offset outputPort(Offset nodeOrigin, int index) => Offset(
    nodeOrigin.dx + cardWidth - dotInset,
    nodeOrigin.dy + headerHeight + index * rowHeight + rowHeight / 2,
  );
}

/// One board in the project: its own blocks, wires, layout, bus pins and simulator inputs.
class BoardSlotState {
  BoardSlotState({
    required this.id,
    required this.board,
    List<Node>? nodes,
    List<Wire>? wires,
    Map<String, Offset>? layout,
    this.uartRxPin,
    this.uartTxPin,
    this.i2cSdaPin,
    this.i2cSclPin,
    this.i2cAddress,
    SimInputs? inputs,
  }) : nodes = nodes ?? [],
       wires = wires ?? [],
       layout = layout ?? {},
       inputs = inputs ?? SimInputs();

  final String id;
  BoardDef board;
  List<Node> nodes;
  List<Wire> wires;
  Map<String, Offset> layout;
  String? uartRxPin;
  String? uartTxPin;
  String? i2cSdaPin;
  String? i2cSclPin;

  /// I2C slave address. Null means this board is the I2C master on its bus.
  int? i2cAddress;
  final SimInputs inputs;

  Project get project => Project(
    boardId: board.id,
    lang: Lang.cpp,
    nodes: List.of(nodes),
    wires: List.of(wires),
  );

  BoardSlot toEngine() => BoardSlot(
    id: id,
    board: board,
    project: project,
    uartRxPin: uartRxPin,
    uartTxPin: uartTxPin,
    i2cSdaPin: i2cSdaPin,
    i2cSclPin: i2cSclPin,
    i2cAddress: i2cAddress,
  );
}

/// Project editing state: boards, nodes, wires, layout, undo/redo, validation, code and autosave.
enum CanvasCommand { zoomIn, zoomOut, fit }

class AppState extends ChangeNotifier {
  AppState({
    required this.registry,
    required BoardDef board,
    required this.prefs,
    String? defaultProjectJson,
    List<BoardDef>? boards,
  }) : boards = List.unmodifiable(boards ?? [board]) {
    _slots.add(BoardSlotState(id: board.id, board: board));
    final saved = prefs.getString(prefKey);
    var restored = false;
    if (saved != null) {
      try {
        _load(saved);
        restored = true;
      } catch (_) {
        restored = false;
      }
    }
    if (!restored && defaultProjectJson != null) {
      _load(defaultProjectJson);
    }
    isFa = prefs.getBool(prefLang) ?? true;
    dark = prefs.getBool(prefDark) ?? false;
    _revalidate();
  }

  final BlockRegistry registry;
  final List<BoardDef> boards;
  final SharedPreferences prefs;
  final List<BoardSlotState> _slots = [];
  int _active = 0;
  List<PinChange> _boardChanges = [];
  List<({String node, String param})> _boardUnresolved = [];

  BoardSlotState get _cur => _slots[_active];

  /// The active board's package.
  BoardDef get board => _cur.board;

  /// Every board in the project, in order.
  List<BoardSlotState> get slots => List.unmodifiable(_slots);
  int get activeIndex => _active;

  /// Pins that were moved when the board last changed (empty when nothing moved).
  List<PinChange> get boardChanges => List.unmodifiable(_boardChanges);

  /// Pin parameters that could not be moved to the new board (no free pin of that kind).
  List<({String node, String param})> get boardUnresolved =>
      List.unmodifiable(_boardUnresolved);

  static const prefKey = 'microblock.project.v1';
  static const prefLang = 'microblock.lang_fa';
  static const prefDark = 'microblock.dark';

  final List<String> _undo = [];
  final List<String> _redo = [];
  String? _selectedId;
  ({String node, String port})? _pendingFrom;
  ValidationResult _validation = ValidationResult([]);
  String? _code;

  bool isFa = true;
  bool dark = false;

  Strings get strings => Strings(isFa);
  List<Node> get nodes => List.unmodifiable(_cur.nodes);
  List<Wire> get wires => List.unmodifiable(_cur.wires);
  String? get selectedId => _selectedId;
  ({String node, String port})? get pendingFrom => _pendingFrom;
  ValidationResult get validation => _validation;
  String? get code => _code;
  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;
  Offset positionOf(String id) => _cur.layout[id] ?? Offset.zero;

  /// Link endpoints of every board, for the Boards tab.
  List<LinkEnd> get links => [
    for (final s in _slots) ...linkEnds(s.toEngine(), registry),
  ];

  Project get project => _cur.project;

  Node? nodeById(String id) {
    for (final n in _cur.nodes) {
      if (n.id == id) return n;
    }
    return null;
  }

  BlockDefinition? definitionOf(String id) {
    final n = nodeById(id);
    return n == null ? null : registry.get(n.block);
  }

  List<Diagnostic> diagnosticsFor(String nodeId) =>
      _validation.diagnostics.where((d) => d.nodeId == nodeId).toList();

  /// The value a parameter currently has (stored value or the block default).
  dynamic paramValue(Node node, Param p) =>
      node.params.containsKey(p.name) ? node.params[p.name] : p.defaultValue;

  // ---- persistence & history -------------------------------------------------

  String _serialize() => jsonEncode({
    'active': _active,
    'slots': [
      for (final s in _slots)
        {
          'id': s.id,
          'board': s.board.id,
          'project': s.project.toJson(),
          'layout': {
            for (final e in s.layout.entries) e.key: [e.value.dx, e.value.dy],
          },
          if (s.uartRxPin != null) 'uart_rx': s.uartRxPin,
          if (s.uartTxPin != null) 'uart_tx': s.uartTxPin,
          if (s.i2cSdaPin != null) 'i2c_sda': s.i2cSdaPin,
          if (s.i2cSclPin != null) 'i2c_scl': s.i2cSclPin,
          if (s.i2cAddress != null) 'i2c_address': s.i2cAddress,
        },
    ],
  });

  void _load(String json) {
    final m = jsonDecode(json) as Map<String, dynamic>;
    final old = {for (final s in _slots) s.id: s};
    final loaded = <BoardSlotState>[];
    if (m.containsKey('slots')) {
      // Multi-board format.
      for (final raw in m['slots'] as List) {
        final s = raw as Map<String, dynamic>;
        final def = boards.where((b) => b.id == s['board']).firstOrNull;
        if (def == null) continue;
        loaded.add(_slotFromJson(s, def, old[s['id'] as String]?.inputs));
      }
      if (loaded.isEmpty) throw StateError('no boards in project');
      _active = ((m['active'] as num?)?.toInt() ?? 0).clamp(
        0,
        loaded.length - 1,
      );
    } else {
      // Single-project format (examples, older saves). Becomes one board.
      final projectMap = m.containsKey('project')
          ? m['project'] as Map<String, dynamic>
          : m;
      final p = Project.fromJson(projectMap);
      final def =
          boards.where((b) => b.id == p.boardId).firstOrNull ?? _cur.board;
      loaded.add(
        _slotFromJson(
          {
            'id': def.id,
            'board': def.id,
            'project': p.toJson(),
            'layout': m['layout'] ?? const {},
          },
          def,
          old[def.id]?.inputs,
        ),
      );
      _active = 0;
    }
    _slots
      ..clear()
      ..addAll(loaded);
    _selectedId = null;
    _pendingFrom = null;
  }

  BoardSlotState _slotFromJson(
    Map<String, dynamic> s,
    BoardDef def,
    SimInputs? inputs,
  ) {
    final p = Project.fromJson(s['project'] as Map<String, dynamic>);
    final lay = (s['layout'] as Map?) ?? const {};
    final layout = <String, Offset>{};
    for (var i = 0; i < p.nodes.length; i++) {
      final v = lay[p.nodes[i].id];
      layout[p.nodes[i].id] = v is List
          ? CanvasGeometry.clampOrigin(
              Offset((v[0] as num).toDouble(), (v[1] as num).toDouble()),
            )
          : _slot(i);
    }
    return BoardSlotState(
      id: s['id'] as String,
      board: def,
      nodes: List.of(p.nodes),
      wires: List.of(p.wires),
      layout: layout,
      uartRxPin: s['uart_rx'] as String?,
      uartTxPin: s['uart_tx'] as String?,
      i2cSdaPin: s['i2c_sda'] as String?,
      i2cSclPin: s['i2c_scl'] as String?,
      i2cAddress: (s['i2c_address'] as num?)?.toInt(),
      inputs: inputs,
    );
  }

  static Offset _slot(int i) =>
      Offset(40 + (i % 3) * 250.0, 40 + (i ~/ 3) * 200.0);

  void _pushUndo() {
    _undo.add(_serialize());
    if (_undo.length > 100) _undo.removeAt(0);
    _redo.clear();
  }

  // ---- simulator -----------------------------------------------------------------
  MultiSimulator? _multi;

  /// Simulators of all boards, or null before the first run / after a change.
  MultiSimulator? get multi => _multi;

  /// Ticks on every simulation step batch; only the simulator panel rebuilds on it.
  final ValueNotifier<int> simTick = ValueNotifier<int>(0);
  String? _simError;
  bool simPlaying = false;

  /// Inputs of the active board (each board has its own).
  SimInputs get simInputs => _cur.inputs;

  Simulator? get sim => _multi?.sims[_cur.id];
  String? get simError => _simError;

  MultiSimulator _buildMulti() => MultiSimulator({
    for (final s in _slots)
      s.id: Simulator.create(
        s.project,
        registry,
        s.board,
        inputs: s.inputs,
        allowMultiBoardLinks: true,
      ),
  });

  /// Rebuilds the simulators from the current project; null when the project does not validate.
  void simReset() {
    _simError = null;
    _multi = null;
    try {
      _multi = _buildMulti();
    } on SimulationError catch (e) {
      _simError = e.message;
    }
    notifyListeners();
  }

  /// Advances the simulation by [ms] (builds the simulators first if needed).
  void simRun(int ms) {
    _multi ??= _buildMultiOrNull();
    final m = _multi;
    if (m != null) {
      for (var i = 0; i < ms; i++) {
        m.step(1);
      }
    }
    // Only the simulator panel listens to this. Notifying app-wide listeners
    // 20 times a second rebuilt the whole screen and made the phone UI lag.
    simTick.value++;
  }

  MultiSimulator? _buildMultiOrNull() {
    try {
      return _buildMulti();
    } on SimulationError catch (e) {
      _simError = e.message;
      return null;
    }
  }

  void simSetPlaying(bool v) {
    simPlaying = v;
    notifyListeners();
  }

  void simSetDigital(int pin, bool v) {
    simInputs.digital[pin] = v;
    notifyListeners();
  }

  void simSetAnalog(int pin, double counts) {
    simInputs.analog[pin] = counts;
    notifyListeners();
  }

  void _changed() {
    _multi = null;
    _revalidate();
    prefs.setString(prefKey, _serialize());
    notifyListeners();
  }

  void _revalidate() {
    _validation = ValidationResult(
      validateMulti([for (final s in _slots) s.toEngine()], registry),
    );
    _code = null;
    if (!_validation.ok) return;
    try {
      _code = generateBoardCode(_cur.toEngine(), registry);
    } catch (_) {
      _code = null;
    }
  }

  void undo() {
    if (_undo.isEmpty) return;
    _redo.add(_serialize());
    _load(_undo.removeLast());
    _changed();
  }

  void redo() {
    if (_redo.isEmpty) return;
    _undo.add(_serialize());
    _load(_redo.removeLast());
    _changed();
  }

  // ---- boards ----------------------------------------------------------------------

  /// Adds a board to the project and makes it active. ESP32 gets default bus pins.
  void addBoard(String boardId) {
    final def = boards.where((b) => b.id == boardId).firstOrNull;
    if (def == null) return;
    _pushUndo();
    var n = 1;
    var id = '${boardId}_$n';
    while (_slots.any((s) => s.id == id)) {
      n++;
      id = '${boardId}_$n';
    }
    final s = BoardSlotState(id: id, board: def);
    if (def.id == 'esp32_devkit_v1') {
      s
        ..uartRxPin = 'GPIO25'
        ..uartTxPin = 'GPIO4'
        ..i2cSdaPin = 'GPIO21'
        ..i2cSclPin = 'GPIO22';
    }
    _slots.add(s);
    _active = _slots.length - 1;
    _selectedId = null;
    _pendingFrom = null;
    _changed();
  }

  /// Removes a board (its blocks and wires go with it). The last board cannot be removed.
  void removeBoard(String id) {
    if (_slots.length <= 1) return;
    final i = _slots.indexWhere((s) => s.id == id);
    if (i < 0) return;
    _pushUndo();
    _slots.removeAt(i);
    if (_active >= _slots.length) _active = _slots.length - 1;
    _selectedId = null;
    _pendingFrom = null;
    _changed();
  }

  /// Makes another board active. Not an edit, so it is not undoable.
  void setActiveBoard(String id) {
    final i = _slots.indexWhere((s) => s.id == id);
    if (i < 0 || i == _active) return;
    _active = i;
    _selectedId = null;
    _pendingFrom = null;
    notifyListeners();
  }

  /// Sets a bus pin of the active board: role is uartRx, uartTx, i2cSda or i2cScl.
  void setBusPin(String role, String? pin) {
    _pushUndo();
    switch (role) {
      case 'uartRx':
        _cur.uartRxPin = pin;
      case 'uartTx':
        _cur.uartTxPin = pin;
      case 'i2cSda':
        _cur.i2cSdaPin = pin;
      case 'i2cScl':
        _cur.i2cSclPin = pin;
      default:
        return;
    }
    _changed();
  }

  /// Sets the I2C slave address of the active board. Null makes it an I2C master.
  void setI2cAddress(int? address) {
    if (address != null && (address < 1 || address > 127)) return;
    _pushUndo();
    _cur.i2cAddress = address;
    _changed();
  }

  // ---- selection & wiring ----------------------------------------------------

  /// Bumped whenever a block is selected, so the phone layout can show the Inspector.
  final ValueNotifier<int> selectTick = ValueNotifier<int>(0);

  /// Zoom / fit requests from buttons outside the canvas; the canvas applies them.
  final ValueNotifier<CanvasCommand?> canvasCommand =
      ValueNotifier<CanvasCommand?>(null);

  /// Sends [c] to the canvas once (the value is cleared right after, so the same command can repeat).
  void canvasDo(CanvasCommand c) {
    canvasCommand.value = c;
    canvasCommand.value = null;
  }

  /// Absolute zoom request from the slider; the canvas consumes and applies it.
  final ValueNotifier<double?> zoomRequest = ValueNotifier<double?>(null);

  /// The zoom the canvas is actually at, published for the slider to display.
  final ValueNotifier<double> zoomActual = ValueNotifier<double>(1.0);

  /// Normalized camera direction (-1..1 per axis) streamed ~25 Hz while the
  /// joystick is held. The canvas pans by this camera vector; +x moves the view right.
  final ValueNotifier<Offset> panImpulse = ValueNotifier<Offset>(Offset.zero);

  /// Requests an absolute zoom level (clamped by the canvas).
  void requestZoom(double z) => zoomRequest.value = z;

  /// One tick of the virtual pan joystick.
  void panBy(Offset direction) => panImpulse.value = direction;

  void select(String? id) {
    _selectedId = id;
    if (id != null) selectTick.value++;
    notifyListeners();
  }

  void startWire(String nodeId, String port) {
    final same =
        _pendingFrom != null &&
        _pendingFrom!.node == nodeId &&
        _pendingFrom!.port == port;
    _pendingFrom = same ? null : (node: nodeId, port: port);
    notifyListeners();
  }

  void cancelWire() {
    _pendingFrom = null;
    notifyListeners();
  }

  /// Completes a wire from the pending output to [toNode].[toPort].
  void finishWireTo(String toNode, String toPort) {
    final from = _pendingFrom;
    if (from == null) return;
    _pushUndo();
    _cur.wires.removeWhere((w) => w.toNode == toNode && w.toPort == toPort);
    _cur.wires.add(
      Wire(
        fromNode: from.node,
        fromPort: from.port,
        toNode: toNode,
        toPort: toPort,
      ),
    );
    _pendingFrom = null;
    _changed();
  }

  void removeWireInto(String toNode, String toPort) {
    if (!_cur.wires.any((w) => w.toNode == toNode && w.toPort == toPort))
      return;
    _pushUndo();
    _cur.wires.removeWhere((w) => w.toNode == toNode && w.toPort == toPort);
    _changed();
  }

  // ---- blocks ----------------------------------------------------------------------

  String _nextId(String block) {
    var i = 1;
    while (_cur.nodes.any((n) => n.id == '$block$i')) {
      i++;
    }
    return '$block$i';
  }

  Set<String> _usedPinNames({String? exceptNode}) {
    final used = <String>{};
    for (final n in _cur.nodes) {
      if (n.id == exceptNode) continue;
      final def = registry.get(n.block);
      if (def == null) continue;
      for (final p in def.params) {
        if (p.kind != 'pin') continue;
        final v = paramValue(n, p);
        if (v is! num) continue;
        final bp = board.findPin(
          PinKindX.fromJson(p.pinType ?? 'digital'),
          v.toInt(),
        );
        if (bp != null) used.add(bp.name);
      }
    }
    return used;
  }

  /// First free board pin of the given capability (skips UART pins).
  int? _freePin(PinKind kind) {
    final used = _usedPinNames();
    for (final bp in board.pins) {
      if (!bp.kinds.contains(kind) || used.contains(bp.name)) continue;
      if (bp.kinds.contains(PinKind.uart)) continue;
      return bp.code;
    }
    return null;
  }

  void addBlock(String blockId) {
    final def = registry.get(blockId);
    if (def == null) return;
    _pushUndo();
    final id = _nextId(blockId);
    final params = <String, dynamic>{};
    for (final p in def.params) {
      if (p.kind == 'pin') {
        final kind = PinKindX.fromJson(p.pinType ?? 'digital');
        final used = _usedPinNames();
        final preferred = p.defaultValue is num
            ? board.findPin(kind, (p.defaultValue as num).toInt())
            : null;
        final chosen = preferred != null && !used.contains(preferred.name)
            ? preferred.code
            : _freePin(kind);
        if (chosen != null) params[p.name] = chosen;
      }
    }
    _cur.nodes.add(Node(id: id, block: blockId, params: params));
    _cur.layout[id] = Offset(
      60 + (_cur.nodes.length % 4) * 40.0,
      60 + (_cur.nodes.length % 6) * 30.0,
    );
    _selectedId = id;
    _changed();
  }

  void setParam(String nodeId, String name, dynamic value) {
    final i = _cur.nodes.indexWhere((n) => n.id == nodeId);
    if (i < 0) return;
    final n = _cur.nodes[i];
    _pushUndo();
    _cur.nodes[i] = Node(
      id: n.id,
      block: n.block,
      params: Map<String, dynamic>.from(n.params)..[name] = value,
    );
    _changed();
  }

  /// Switches the active board to another package and re-assigns pins that the new board does not have.
  void setBoard(String id) {
    if (id == _cur.board.id) return;
    final target = boards.where((b) => b.id == id);
    if (target.isEmpty) return;
    final r = remapPins(project, registry, target.first);
    _pushUndo();
    _cur.board = target.first;
    _cur.nodes = List.of(r.project.nodes);
    _boardChanges = r.changes;
    _boardUnresolved = r.unresolved;
    _changed();
  }

  void removeNode(String id) {
    if (!_cur.nodes.any((n) => n.id == id)) return;
    _pushUndo();
    _cur.nodes.removeWhere((n) => n.id == id);
    _cur.wires.removeWhere((w) => w.fromNode == id || w.toNode == id);
    _cur.layout.remove(id);
    _selectedId = null;
    _pendingFrom = null;
    _changed();
  }

  /// Call once when a block drag starts (creates one undo step for the whole drag).
  void beginMove() => _pushUndo();

  void moveBy(String id, Offset delta) {
    if (!_cur.layout.containsKey(id)) return;
    _cur.layout[id] = CanvasGeometry.clampOrigin(_cur.layout[id]! + delta);
    notifyListeners();
  }

  void endMove() => _changed();

  void loadProjectJson(String json) {
    _pushUndo();
    _load(json);
    _changed();
  }

  /// Replaces the project with an empty one on the active board (undoable).
  void newProject() {
    _pushUndo();
    final def = _cur.board;
    _slots
      ..clear()
      ..add(BoardSlotState(id: def.id, board: def));
    _active = 0;
    _selectedId = null;
    _pendingFrom = null;
    _changed();
  }

  /// Project library: named saved projects (see [ProjectLibrary]).
  late final ProjectLibrary library = ProjectLibrary(prefs);

  /// The whole project as text, as stored by the library and autosave.
  String projectJson() => _serialize();

  /// Converts Arduino sketch text into blocks for the active board. Nothing is changed
  /// until the caller loads the result with [loadProjectJson].
  SketchImportResult importSketch(String code) =>
      importArduinoSketch(code, registry, board);

  /// Phone: the canvas takes the whole screen (tabs hidden) until toggled back.
  bool canvasFull = false;
  void toggleCanvasFull() {
    canvasFull = !canvasFull;
    notifyListeners();
  }

  // ---- block-count optimiser -----------------------------------------------------

  /// Stimulus for the before/after comparison: analog ramps and digital toggles.
  static void _optimizeStimulus(int t, SimInputs inp) {
    for (var pin = 0; pin < 6; pin++) {
      inp.analog[pin] = ((t ~/ 50) * 37 + pin * 111) % 1024;
    }
    for (var pin = 0; pin < 14; pin++) {
      inp.digital[pin] = ((t ~/ 500) + pin) % 2 == 0;
    }
  }

  /// Reduces the blocks of the active board (see optimizer.dart). The reduced
  /// project is applied only if the simulator shows the same behaviour; the
  /// change is one undo step.
  OptimizeOutcome optimizeActive() {
    final p = _cur.project;
    final r = optimizeProject(p, registry, board);
    if (!r.changed) return OptimizeOutcome(r, null, false);
    final eq = checkEquivalence(
      p,
      r.after,
      registry,
      board,
      durationMs: 3000,
      drive: _optimizeStimulus,
    );
    if (!eq.equivalent) return OptimizeOutcome(r, eq, false);
    _pushUndo();
    _cur.nodes = List.of(r.after.nodes);
    _cur.wires = List.of(r.after.wires);
    _cur.layout.removeWhere((id, _) => !_cur.nodes.any((n) => n.id == id));
    _selectedId = null;
    _pendingFrom = null;
    _changed();
    return OptimizeOutcome(r, eq, true);
  }

  // ---- settings --------------------------------------------------------------

  void toggleLanguage() {
    isFa = !isFa;
    prefs.setBool(prefLang, isFa);
    notifyListeners();
  }

  void toggleTheme() {
    dark = !dark;
    prefs.setBool(prefDark, dark);
    notifyListeners();
  }
}

/// Outcome of [AppState.optimizeActive]: the optimiser result, the simulation
/// check (null when there was nothing to check) and whether it was applied.
class OptimizeOutcome {
  final OptimizeResult result;
  final EquivalenceReport? equivalence;
  final bool applied;
  const OptimizeOutcome(this.result, this.equivalence, this.applied);
}
