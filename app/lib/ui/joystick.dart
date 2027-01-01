import 'dart:async';

import 'package:flutter/material.dart';

/// A small on-screen joystick for panning the canvas.
///
/// [onVector] fires ~25 times per second while the stick is held outside its
/// dead zone, with a normalized camera direction (x, y in -1..1). Releasing
/// the stick stops the pan and the knob springs back to the centre.
class VirtualJoystick extends StatefulWidget {
  const VirtualJoystick({
    super.key,
    required this.onVector,
    this.size = 64,
    this.tooltip,
  });

  /// Emitted at 40 ms intervals while the stick is deflected.
  final void Function(Offset direction) onVector;
  final double size;
  final String? tooltip;

  @override
  State<VirtualJoystick> createState() => _VirtualJoystickState();
}

class _VirtualJoystickState extends State<VirtualJoystick> {
  static const _deadZone = 0.18;

  Offset _knob = Offset.zero; // -1..1 within the pad
  Timer? _timer;

  double get _travel => (widget.size - 26) / 2;

  void _update(Offset local) {
    final c = Offset(widget.size / 2, widget.size / 2);
    var v = (local - c) / _travel;
    if (v.distance > 1.0) v = v / v.distance;
    setState(() => _knob = v);
  }

  void _startLoop() {
    _timer ??= Timer.periodic(const Duration(milliseconds: 40), (_) {
      final v = _knob;
      if (v.distance > _deadZone) widget.onVector(v);
    });
  }

  void _stopLoop() {
    _timer?.cancel();
    _timer = null;
  }

  @override
  void dispose() {
    _stopLoop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final knobSize = widget.size * 0.4;
    final stick = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanStart: (d) {
        _update(d.localPosition);
        _startLoop();
      },
      onPanUpdate: (d) => _update(d.localPosition),
      onPanEnd: (_) => setState(() {
        _knob = Offset.zero;
        _stopLoop();
      }),
      onPanCancel: () => setState(() {
        _knob = Offset.zero;
        _stopLoop();
      }),
      child: Container(
        key: const ValueKey('pan_joystick'),
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: scheme.surfaceContainerHighest,
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Cross-hair guides
            Container(width: 1.5, height: widget.size * 0.72, color: scheme.outlineVariant.withValues(alpha: 0.5)),
            Container(width: widget.size * 0.72, height: 1.5, color: scheme.outlineVariant.withValues(alpha: 0.5)),
            Transform.translate(
              offset: Offset(_knob.dx * _travel, _knob.dy * _travel),
              child: Container(
                width: knobSize,
                height: knobSize,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: scheme.primary,
                  boxShadow: const [
                    BoxShadow(color: Colors.black26, blurRadius: 3, offset: Offset(0, 1)),
                  ],
                ),
                child: Icon(Icons.open_with, size: knobSize * 0.62, color: scheme.onPrimary),
              ),
            ),
          ],
        ),
      ),
    );
    final tip = widget.tooltip;
    return tip == null ? stick : Tooltip(message: tip, child: stick);
  }
}
