import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:microblock_engine/microblock_engine.dart';

import '../state/app_state.dart';
import 'block_style.dart';
import 'joystick.dart';

/// Touch canvas: pan and pinch-zoom on the background, drag cards, tap ports to wire.
/// Always left-to-right, even in Persian mode.
class BlockCanvas extends StatefulWidget {
  const BlockCanvas({super.key, required this.state});
  final AppState state;

  @override
  State<BlockCanvas> createState() => _BlockCanvasState();
}

class _BlockCanvasState extends State<BlockCanvas> {
  Offset _pan = const Offset(12, 12);
  double _zoom = 1.0;
  double _baseZoom = 1.0;

  // Low enough to fit blocks spread over a large canvas on a small screen.
  static const _minZoom = 0.2;
  static const _maxZoom = 2.0;
  static const _pad = 16.0;

  /// Size of the visible canvas area (set on each layout).
  Size _viewSize = Size.zero;

  /// Block drawn last (on top) so it can always be tapped; set when a block is touched.
  String? _frontId;

  /// Gap kept between blocks, and between a block and the visible edge.
  static const _gap = 6.0;

  AppState get _s => widget.state;

  @override
  void initState() {
    super.initState();
    _s.canvasCommand.addListener(_onCommand);
    _s.zoomRequest.addListener(_onZoomRequest);
    _s.panImpulse.addListener(_onPanImpulse);
  }

  @override
  void dispose() {
    _s.canvasCommand.removeListener(_onCommand);
    _s.zoomRequest.removeListener(_onZoomRequest);
    _s.panImpulse.removeListener(_onPanImpulse);
    super.dispose();
  }

  /// Single point where zoom changes are published for the slider.
  void _setZoom(double z) {
    _zoom = z;
    _s.zoomActual.value = _zoom;
  }

  double _heightOf(Node n) {
    final def = _s.registry.get(n.block);
    return def == null
        ? CanvasGeometry.headerHeight
        : CanvasGeometry.cardHeight(def);
  }

  bool _overlaps(Offset a, double ah, Offset b, double bh) =>
      a.dx < b.dx + CanvasGeometry.cardWidth + _gap &&
      a.dx + CanvasGeometry.cardWidth + _gap > b.dx &&
      a.dy < b.dy + bh + _gap &&
      a.dy + ah + _gap > b.dy;

  /// Moves [n] by a screen-space [delta]. The block stays inside the visible canvas,
  /// never moves into another block (it slides along the free axis), so every block
  /// stays reachable for select and wiring.
  void _dragCard(Node n, Offset delta) {
    final cur = _s.positionOf(n.id);
    final h = _heightOf(n);
    var target = cur + delta / _zoom;

    if (!_viewSize.isEmpty) {
      final left = -_pan.dx / _zoom + _gap;
      final top = -_pan.dy / _zoom + _gap;
      final right =
          (_viewSize.width - _pan.dx) / _zoom - CanvasGeometry.cardWidth - _gap;
      final bottom = (_viewSize.height - _pan.dy) / _zoom - h - _gap;
      target = Offset(
        right < left ? left : target.dx.clamp(left, right).toDouble(),
        bottom < top ? top : target.dy.clamp(top, bottom).toDouble(),
      );
    }

    bool blocked(Offset o) {
      for (final m in _s.nodes) {
        if (m.id == n.id) continue;
        final mo = _s.positionOf(m.id);
        final mh = _heightOf(m);
        // Already overlapping before the move: allow moves that do not make it worse.
        if (_overlaps(o, h, mo, mh) && !_overlaps(cur, h, mo, mh)) return true;
      }
      return false;
    }

    if (blocked(target)) {
      final onX = Offset(target.dx, cur.dy);
      final onY = Offset(cur.dx, target.dy);
      target = !blocked(onX) ? onX : (!blocked(onY) ? onY : cur);
    }
    if (target != cur) _s.moveBy(n.id, target - cur);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: LayoutBuilder(
        builder: (context, c) {
          final view = c.biggest;
          _viewSize = view;
          return ClipRect(
            // The background (grid) is a sibling BELOW the cards, not their parent. Cards
            // handle their own taps and drags; a parent scale recognizer used to steal those
            // gestures after the first drag, so blocks could no longer be selected or wired.
            child: Stack(
              children: [
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      _s.cancelWire();
                      _s.select(null);
                    },
                    onScaleStart: (_) => _baseZoom = _zoom,
                    onScaleUpdate: (d) => setState(() {
                      _setZoom((_baseZoom * d.scale).clamp(_minZoom, _maxZoom).toDouble());
                      _pan += d.focalPointDelta;
                    }),
                    child: CustomPaint(
                      painter: _GridPainter(
                        _pan,
                        _zoom,
                        scheme.outlineVariant.withValues(alpha: 0.4),
                      ),
                      size: Size.infinite,
                    ),
                  ),
                ),
                Transform(
                  alignment: Alignment.topLeft,
                  transform: Matrix4.identity()
                    ..translateByDouble(_pan.dx, _pan.dy, 0, 1)
                    ..scaleByDouble(_zoom, _zoom, 1, 1),
                  child: SizedBox(
                    width: CanvasGeometry.canvasExtent,
                    height: CanvasGeometry.canvasExtent,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned.fill(
                          child: IgnorePointer(
                            child: CustomPaint(
                              painter: _WirePainter(_s, scheme.primary),
                            ),
                          ),
                        ),
                        for (final n in _cardOrder()) _card(n, scheme),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  /// Joystick ticks: pan the camera. Pushing the stick right moves the view right.
  void _onPanImpulse() {
    final v = _s.panImpulse.value;
    if (v == Offset.zero) return;
    setState(() => _pan += Offset(-v.dx, -v.dy) * 12.0);
  }

  /// Slider drags: absolute zoom kept centred on the visible area.
  void _onZoomRequest() {
    final r = _s.zoomRequest.value;
    if (r == null) return;
    final z = r.clamp(_minZoom, _maxZoom).toDouble();
    if (z == _zoom) return;
    _zoomBy(z / _zoom, _viewSize);
  }

  /// Zoom and fit requests from the toolbar (see [CanvasControls]).
  void _onCommand() {
    final c = _s.canvasCommand.value;
    if (c == null) return;
    final view = _viewSize;
    switch (c) {
      case CanvasCommand.zoomIn:
        if (_zoom < _maxZoom) _zoomBy(1.25, view);
      case CanvasCommand.zoomOut:
        if (_zoom > _minZoom) _zoomBy(0.8, view);
      case CanvasCommand.fit:
        _fit(view);
    }
  }

  /// Zooms around the centre of the view, so the middle of the canvas stays in place.
  void _zoomBy(double factor, Size view) {
    final newZoom = (_zoom * factor).clamp(_minZoom, _maxZoom).toDouble();
    final centre = Offset(view.width / 2, view.height / 2);
    final stackPoint = (centre - _pan) / _zoom;
    setState(() {
      _setZoom(newZoom);
      _pan = centre - stackPoint * newZoom;
    });
  }

  /// Shows every block, centred, at the largest zoom (at most 1.5) that fits.
  void _fit(Size view) {
    if (_s.nodes.isEmpty || view.isEmpty) {
      setState(() {
        _setZoom(1.0);
        _pan = const Offset(12, 12);
      });
      return;
    }
    var minX = double.infinity;
    var minY = double.infinity;
    var maxX = double.negativeInfinity;
    var maxY = double.negativeInfinity;
    for (final n in _s.nodes) {
      final o = _s.positionOf(n.id);
      final def = _s.registry.get(n.block);
      final h = def == null
          ? CanvasGeometry.headerHeight
          : CanvasGeometry.cardHeight(def);
      minX = math.min(minX, o.dx);
      minY = math.min(minY, o.dy);
      maxX = math.max(maxX, o.dx + CanvasGeometry.cardWidth);
      maxY = math.max(maxY, o.dy + h);
    }
    final w = (maxX - minX) + 2 * _pad;
    final h = (maxY - minY) + 2 * _pad;
    final z = math
        .min(view.width / w, view.height / h)
        .clamp(_minZoom, 1.5)
        .toDouble();
    setState(() {
      _setZoom(z);
      _pan = Offset(
        (view.width - (maxX - minX) * z) / 2 - minX * z,
        (view.height - (maxY - minY) * z) / 2 - minY * z,
      );
    });
  }

  Widget _card(Node n, ColorScheme scheme) {
    final def = _s.registry.get(n.block);
    final origin = _s.positionOf(n.id);
    if (def == null) {
      return Positioned(
        left: origin.dx,
        top: origin.dy,
        child: GestureDetector(
          key: ValueKey('hdr_${n.id}'),
          behavior: HitTestBehavior.opaque,
          onTap: () => _s.select(n.id),
          child: Container(
            width: CanvasGeometry.cardWidth,
            padding: const EdgeInsets.all(8),
            color: scheme.errorContainer,
            child: Text('${_s.strings('blockNotFound')}: ${n.block}'),
          ),
        ),
      );
    }
    final diags = _s.diagnosticsFor(n.id);
    final hasError = diags.any((d) => d.severity == Severity.error);
    final hasWarning = diags.any((d) => d.severity == Severity.warning);
    final selected = _s.selectedId == n.id;
    final accent = categoryColor(def.category);
    final rows = def.inputs.length > def.outputs.length
        ? def.inputs.length
        : def.outputs.length;
    final pending = _s.pendingFrom;
    final name = _s.isFa ? def.nameFa : def.nameEn;

    return Positioned(
      left: origin.dx,
      top: origin.dy,
      // The whole card moves it: drag anywhere that is not a port. A tap selects it.
      // Ports have their own taps and win inside their small areas.
      child: GestureDetector(
        key: ValueKey('hdr_${n.id}'),
        behavior: HitTestBehavior.opaque,
        onTap: () {
          _frontId = n.id;
          _s.select(n.id);
        },
        onPanStart: (_) {
          _frontId = n.id;
          _s.beginMove();
        },
        onPanUpdate: (d) => _dragCard(n, d.delta),
        onPanEnd: (_) => _s.endMove(),
        child: Container(
          width: CanvasGeometry.cardWidth,
          height: CanvasGeometry.cardHeight(def),
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: hasError
                  ? scheme.error
                  : (selected ? scheme.primary : scheme.outline),
              width: hasError || selected ? 2 : 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.12),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header: keeps the block's colour, icon and name, and shows errors.
              Container(
                height: CanvasGeometry.headerHeight,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(8),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      categoryIcon(def.category),
                      size: 15,
                      color: Colors.white,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    if (hasError)
                      const Icon(Icons.error, size: 16, color: Colors.white),
                    if (!hasError && hasWarning)
                      const Icon(
                        Icons.warning_amber,
                        size: 16,
                        color: Colors.white,
                      ),
                  ],
                ),
              ),
              for (var i = 0; i < (rows == 0 ? 0 : rows); i++)
                SizedBox(
                  height: CanvasGeometry.rowHeight,
                  child: Row(
                    children: [
                      if (i < def.inputs.length)
                        _inputDot(
                          n,
                          def.inputs[i],
                          scheme,
                          _isConnected(n.id, def.inputs[i].name),
                          pending,
                        )
                      else
                        const SizedBox(width: 24),
                      Expanded(
                        child: Text(
                          i < def.inputs.length
                              ? (_s.isFa
                                    ? def.inputs[i].labelFa
                                    : def.inputs[i].labelEn)
                              : '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          i < def.outputs.length
                              ? (_s.isFa
                                    ? def.outputs[i].labelFa
                                    : def.outputs[i].labelEn)
                              : '',
                          textAlign: TextAlign.right,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                      if (i < def.outputs.length)
                        _outputDot(n, def.outputs[i], scheme, pending)
                      else
                        const SizedBox(width: 24),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Blocks in draw order: the touched block is last, so it is on top.
  List<Node> _cardOrder() {
    final list = List<Node>.of(_s.nodes);
    final f = _frontId;
    if (f != null) {
      final i = list.indexWhere((n) => n.id == f);
      if (i >= 0) list.add(list.removeAt(i));
    }
    return list;
  }

  bool _isConnected(String nodeId, String port) =>
      _s.wires.any((w) => w.toNode == nodeId && w.toPort == port);

  Widget _inputDot(
    Node n,
    Port p,
    ColorScheme scheme,
    bool connected,
    ({String node, String port})? pending,
  ) {
    return GestureDetector(
      key: ValueKey('in_${n.id}_${p.name}'),
      behavior: HitTestBehavior.opaque,
      onTap: () {
        if (_s.pendingFrom != null) {
          _s.finishWireTo(n.id, p.name);
        } else {
          _s.select(n.id);
        }
      },
      onLongPress: () => _s.removeWireInto(n.id, p.name),
      child: SizedBox(
        width: 24,
        height: CanvasGeometry.rowHeight,
        child: Center(
          child: _dot(connected ? scheme.primary : scheme.outline, false),
        ),
      ),
    );
  }

  Widget _outputDot(
    Node n,
    Port p,
    ColorScheme scheme,
    ({String node, String port})? pending,
  ) {
    final active =
        pending != null && pending.node == n.id && pending.port == p.name;
    return GestureDetector(
      key: ValueKey('out_${n.id}_${p.name}'),
      behavior: HitTestBehavior.opaque,
      onTap: () => _s.startWire(n.id, p.name),
      child: SizedBox(
        width: 24,
        height: CanvasGeometry.rowHeight,
        child: Center(
          child: _dot(active ? scheme.tertiary : scheme.primary, active),
        ),
      ),
    );
  }

  Widget _dot(Color c, bool ring) => Container(
    width: 12,
    height: 12,
    decoration: BoxDecoration(
      color: c,
      shape: BoxShape.circle,
      border: ring ? Border.all(color: Colors.black, width: 2) : null,
    ),
  );
}

class _GridPainter extends CustomPainter {
  _GridPainter(this.pan, this.zoom, this.color);
  final Offset pan;
  final double zoom;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final step = 24.0 * zoom;
    final paint = Paint()..color = color;
    final startX = pan.dx % step;
    final startY = pan.dy % step;
    for (var x = startX; x < size.width; x += step) {
      for (var y = startY; y < size.height; y += step) {
        canvas.drawCircle(Offset(x, y), 1.2, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_GridPainter old) =>
      old.pan != pan || old.zoom != zoom || old.color != color;
}

class _WirePainter extends CustomPainter {
  _WirePainter(this.s, this.color);
  final AppState s;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke;
    for (final w in s.wires) {
      final from = s.nodeById(w.fromNode);
      final to = s.nodeById(w.toNode);
      final fd = s.definitionOf(w.fromNode);
      final td = s.definitionOf(w.toNode);
      if (from == null || to == null || fd == null || td == null) continue;
      final fi = fd.outputs.indexWhere((p) => p.name == w.fromPort);
      final ti = td.inputs.indexWhere((p) => p.name == w.toPort);
      if (fi < 0 || ti < 0) continue;
      final a = CanvasGeometry.outputPort(s.positionOf(from.id), fi);
      final b = CanvasGeometry.inputPort(s.positionOf(to.id), ti);
      final path = Path()
        ..moveTo(a.dx, a.dy)
        ..cubicTo(a.dx + 60, a.dy, b.dx - 60, b.dy, b.dx, b.dy);
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_WirePainter old) => true;
}

/// Pan joystick + zoom slider + fit (and optionally full-screen). Everything that
/// drives the viewport lives here, OUTSIDE the canvas area, so the canvas itself is
/// only for blocks and dragging them.
class CanvasControls extends StatelessWidget {
  const CanvasControls({
    super.key,
    required this.state,
    this.joystickSize = 64,
    this.zoomButtons = true,
    this.fullscreenButton = false,
  });

  final AppState state;
  final double joystickSize;

  /// Show the − and + ends of the zoom slider (zoom buttons). The slider itself
  /// is always visible.
  final bool zoomButtons;
  final bool fullscreenButton;

  static const _minZoom = 0.2;
  static const _maxZoom = 2.0;

  @override
  Widget build(BuildContext context) {
    final t = state.strings;
    final scheme = Theme.of(context).colorScheme;
    Widget end(IconData icon, String tip) => SizedBox(
          width: 22,
          child: Icon(icon, size: 18, color: scheme.onSurfaceVariant),
        );
    Widget btn(String tip, IconData icon, VoidCallback? onPressed) =>
        IconButton(
          tooltip: tip,
          icon: Icon(icon),
          onPressed: onPressed,
          visualDensity: VisualDensity.compact,
          iconSize: 22,
        );
    return Row(
      mainAxisSize: MainAxisSize.min,
      textDirection: TextDirection.ltr,
      children: [
        VirtualJoystick(
          size: joystickSize,
          tooltip: t('panJoystick'),
          onVector: state.panBy,
        ),
        const SizedBox(width: 4),
        if (zoomButtons) end(Icons.zoom_out, t('zoomOut')),
        // Zoom slider: small on the left, big on the right.
        SizedBox(
          width: 100,
          child: ValueListenableBuilder<double>(
            valueListenable: state.zoomActual,
            builder: (context, zoom, _) => SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 3,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 9),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
              ),
              child: Slider(
                key: const ValueKey('zoom_slider'),
                value: zoom.clamp(_minZoom, _maxZoom),
                min: _minZoom,
                max: _maxZoom,
                onChanged: state.requestZoom,
              ),
            ),
          ),
        ),
        if (zoomButtons) end(Icons.zoom_in, t('zoomIn')),
        btn(
          t('fitView'),
          Icons.fit_screen,
          () => state.canvasDo(CanvasCommand.fit),
        ),
        if (fullscreenButton)
          btn(
            state.canvasFull ? t('exitFullCanvas') : t('fullCanvas'),
            state.canvasFull ? Icons.fullscreen_exit : Icons.fullscreen,
            state.toggleCanvasFull,
          ),
      ],
    );
  }
}
