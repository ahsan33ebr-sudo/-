import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:microblock_engine/microblock_engine.dart';

import '../state/app_state.dart';
import 'block_style.dart';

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

  AppState get _s => widget.state;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final wide = MediaQuery.sizeOf(context).width >= 900;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: LayoutBuilder(
        builder: (context, c) {
          // The toolbar sits ABOVE the canvas area, not on top of it: a floating
          // button over the canvas used to cover block ports (top-right corner),
          // so taps on a moved block's output went to the button instead.
          const toolbarH = 44.0;
          final view = Size(
            c.maxWidth,
            (c.maxHeight - toolbarH).clamp(0.0, double.infinity).toDouble(),
          );
          return Column(
            children: [
              SizedBox(height: toolbarH, child: _controls(view, wide)),
              Expanded(
                child: ClipRect(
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
                            _zoom = (_baseZoom * d.scale).clamp(
                              _minZoom,
                              _maxZoom,
                            );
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
                              for (final n in _s.nodes) _card(n, scheme),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// Floating buttons: zoom in / out, fit all blocks in view, and (phones) full-screen canvas.
  Widget _controls(Size view, bool wide) {
    final t = _s.strings;
    Widget btn(String tip, IconData icon, VoidCallback? onPressed) =>
        IconButton(
          tooltip: tip,
          icon: Icon(icon),
          onPressed: onPressed,
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
        );
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          btn(
            t('zoomIn'),
            Icons.zoom_in,
            _zoom >= _maxZoom ? null : () => _zoomBy(1.25, view),
          ),
          btn(
            t('zoomOut'),
            Icons.zoom_out,
            _zoom <= _minZoom ? null : () => _zoomBy(0.8, view),
          ),
          btn(t('fitView'), Icons.fit_screen, () => _fit(view)),
          if (!wide)
            btn(
              _s.canvasFull ? t('exitFullCanvas') : t('fullCanvas'),
              _s.canvasFull ? Icons.fullscreen_exit : Icons.fullscreen,
              _s.toggleCanvasFull,
            ),
        ],
      ),
    );
  }

  /// Zooms around the centre of the view, so the middle of the canvas stays in place.
  void _zoomBy(double factor, Size view) {
    final newZoom = (_zoom * factor).clamp(_minZoom, _maxZoom).toDouble();
    final centre = Offset(view.width / 2, view.height / 2);
    final stackPoint = (centre - _pan) / _zoom;
    setState(() {
      _zoom = newZoom;
      _pan = centre - stackPoint * newZoom;
    });
  }

  /// Shows every block, centred, at the largest zoom (at most 1.5) that fits.
  void _fit(Size view) {
    if (_s.nodes.isEmpty || view.isEmpty) {
      setState(() {
        _zoom = 1.0;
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
      _zoom = z;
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
        onTap: () => _s.select(n.id),
        onPanStart: (_) => _s.beginMove(),
        onPanUpdate: (d) => _s.moveBy(n.id, d.delta / _zoom),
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
