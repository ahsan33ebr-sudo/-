import 'package:flutter/material.dart';

import '../state/app_state.dart';

/// Controls for the canvas. They live OUTSIDE the canvas area, so the canvas keeps
/// all of its space and only blocks are on it.
///
/// [CanvasDock] = joystick (pans the view) + zoom arrows + fit-all.
class CanvasDock extends StatelessWidget {
  const CanvasDock({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final t = state.strings;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        PanJoystick(state: state),
        ZoomArrows(state: state),
        IconButton(
          tooltip: t('fitView'),
          icon: const Icon(Icons.fit_screen),
          onPressed: () => state.canvasDo(CanvasCommand.fit),
        ),
      ],
    );
  }
}

/// A round stick. Push it and the view moves in that direction; let go and it stops.
class PanJoystick extends StatelessWidget {
  const PanJoystick({super.key, required this.state, this.size = 64});

  final AppState state;
  final double size;

  void _set(Offset local) {
    final centre = Offset(size / 2, size / 2);
    var v = (local - centre) / (size / 2);
    final m = v.distance;
    if (m > 1) v = v / m;
    state.canvasJoy.value = v;
  }

  void _release() => state.canvasJoy.value = Offset.zero;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: state.strings('joystick'),
      child: GestureDetector(
        key: const ValueKey('canvas_joystick'),
        behavior: HitTestBehavior.opaque,
        onPanStart: (d) => _set(d.localPosition),
        onPanUpdate: (d) => _set(d.localPosition),
        onPanEnd: (_) => _release(),
        onPanCancel: _release,
        child: ValueListenableBuilder<Offset>(
          valueListenable: state.canvasJoy,
          builder: (context, v, _) => CustomPaint(
            size: Size(size, size),
            painter: _JoyPainter(
              knob: v * (size / 2 - 14),
              ring: scheme.outline,
              fill: scheme.surfaceContainerHighest,
              knobColor: scheme.primary,
            ),
          ),
        ),
      ),
    );
  }
}

class _JoyPainter extends CustomPainter {
  _JoyPainter({
    required this.knob,
    required this.ring,
    required this.fill,
    required this.knobColor,
  });

  final Offset knob;
  final Color ring;
  final Color fill;
  final Color knobColor;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    canvas.drawCircle(c, r, Paint()..color = fill);
    canvas.drawCircle(
      c,
      r - 1,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = ring,
    );
    canvas.drawCircle(c + knob, 14, Paint()..color = knobColor);
  }

  @override
  bool shouldRepaint(_JoyPainter old) =>
      old.knob != knob ||
      old.fill != fill ||
      old.ring != ring ||
      old.knobColor != knobColor;
}

/// "A" (small) ◀ ▶ "A" (big): the left arrow zooms out, the right arrow zooms in.
class ZoomArrows extends StatelessWidget {
  const ZoomArrows({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final t = state.strings;
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('A', style: TextStyle(fontSize: 11, color: color)),
          IconButton(
            tooltip: t('zoomOut'),
            icon: const Icon(Icons.chevron_left),
            onPressed: () => state.canvasDo(CanvasCommand.zoomOut),
          ),
          IconButton(
            tooltip: t('zoomIn'),
            icon: const Icon(Icons.chevron_right),
            onPressed: () => state.canvasDo(CanvasCommand.zoomIn),
          ),
          Text('A', style: TextStyle(fontSize: 22, color: color)),
        ],
      ),
    );
  }
}
