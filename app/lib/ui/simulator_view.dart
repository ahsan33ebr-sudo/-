import 'dart:async';

import 'package:flutter/material.dart';
import 'package:microblock_engine/microblock_engine.dart';

import '../state/app_state.dart';
import '../strings.dart';
import 'live_boards.dart';

/// Pin number of a node (its own parameter, or the block default).
int? pinOf(AppState s, Node node) {
  final def = s.registry.get(node.block);
  if (def == null) return null;
  final v = node.params.containsKey('pin') ? node.params['pin'] : null;
  if (v is num) return v.toInt();
  for (final p in def.params) {
    if (p.name == 'pin' && p.defaultValue is num) return (p.defaultValue as num).toInt();
  }
  return null;
}

/// Simulator panel: virtual inputs, virtual outputs, block values and a scope.
class SimulatorView extends StatefulWidget {
  const SimulatorView({super.key, required this.state});
  final AppState state;

  @override
  State<SimulatorView> createState() => _SimulatorViewState();
}

class _SimulatorViewState extends State<SimulatorView> {
  Timer? _timer;
  String? _channel;

  AppState get s => widget.state;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _play() {
    if (s.sim == null) s.simReset();
    if (s.sim == null) return;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 100), (_) => s.simRun(100));
    s.simSetPlaying(true);
  }

  void _pause() {
    _timer?.cancel();
    _timer = null;
    s.simSetPlaying(false);
  }

  void _reset() {
    _pause();
    s.simReset();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([s, s.simTick]),
      builder: (context, _) {
        final t = s.strings;
        final sim = s.sim;
        return Directionality(
          textDirection: s.isFa ? TextDirection.rtl : TextDirection.ltr,
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: s.simPlaying ? _pause : _play,
                    icon: Icon(s.simPlaying ? Icons.pause : Icons.play_arrow),
                    label: Text(s.simPlaying ? t('simPause') : t('simPlay')),
                  ),
                  OutlinedButton.icon(
                    onPressed: () {
                      _pause();
                      if (s.sim == null) s.simReset();
                      s.simRun(100);
                    },
                    icon: const Icon(Icons.skip_next),
                    label: Text(t('simStep')),
                  ),
                  OutlinedButton.icon(
                    onPressed: _reset,
                    icon: const Icon(Icons.restart_alt),
                    label: Text(t('simReset')),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              LiveBoardsPanel(state: s),
              const Divider(),
              if (s.simError != null || sim == null && !s.validation.ok)
                Text(
                  '${t('simNotReady')}\n${s.simError ?? ''}',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              if (sim != null) Text('${t('simTime')}: ${sim.timeMs}'),
              const Divider(),
              Text(t('simInputs'), style: Theme.of(context).textTheme.titleSmall),
              for (final node in s.nodes) ..._inputControls(node),
              const Divider(),
              Text(t('simOutputs'), style: Theme.of(context).textTheme.titleSmall),
              if (sim != null)
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    for (final e in sim.pinLevels.entries)
                      Chip(
                        avatar: CircleAvatar(
                          radius: 7,
                          backgroundColor: e.value ? Colors.amber : Colors.grey.shade400,
                        ),
                        label: Text('${t('simLed')} ${e.key}: ${e.value ? 'ON' : 'OFF'}'),
                      ),
                    for (final e in sim.pwmDuty.entries)
                      Chip(label: Text('${t('simPwm')} ${e.key}: ${e.value.toStringAsFixed(0)}%')),
                  ],
                ),
              const Divider(),
              Text(t('simValues'), style: Theme.of(context).textTheme.titleSmall),
              if (sim != null)
                for (final node in s.nodes)
                  for (final e in (sim.outputs[node.id] ?? {}).entries)
                    Text('${node.id}.${e.key} = ${_fmt(e.value)}'),
              const Divider(),
              Text(t('simScope'), style: Theme.of(context).textTheme.titleSmall),
              _scope(t, sim),
            ],
          ),
        );
      },
    );
  }

  static String _fmt(Object v) {
    if (v is bool) return v ? 'true' : 'false';
    if (v is num) return v.toStringAsFixed(2);
    return '$v';
  }

  List<Widget> _inputControls(Node node) {
    final def = s.registry.get(node.block);
    final pin = pinOf(s, node);
    if (def == null || pin == null) return const [];
    final t = s.strings;
    if (def.id == 'digital_in') {
      return [
        SwitchListTile(
          dense: true,
          title: Text('${t('simDigitalPin')} $pin'),
          value: s.simInputs.digital[pin] ?? false,
          onChanged: (v) => s.simSetDigital(pin, v),
        ),
      ];
    }
    if (def.id == 'analog_in' || def.id == 'lm35') {
      final v = s.simInputs.analog[pin] ?? 0;
      return [
        ListTile(
          dense: true,
          title: Text('${t('simAnalogPin')} $pin: ${v.toStringAsFixed(0)}'),
          subtitle: Slider(
            min: 0,
            max: 1023,
            divisions: 1023,
            value: v.clamp(0, 1023).toDouble(),
            onChanged: (x) => s.simSetAnalog(pin, x),
          ),
        ),
      ];
    }
    return const [];
  }

  Widget _scope(Strings t, Simulator? sim) {
    if (sim == null || sim.scope.isEmpty) return Text(t('simNoChannel'));
    final keys = sim.scope.keys.toList()..sort();
    final channel = keys.contains(_channel) ? _channel! : keys.first;
    final samples = sim.scope[channel]!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text('${t('simChannel')}: '),
            DropdownButton<String>(
              value: channel,
              items: [for (final k in keys) DropdownMenuItem(value: k, child: Text(k))],
              onChanged: (v) => setState(() => _channel = v),
            ),
          ],
        ),
        SizedBox(
          height: 120,
          child: CustomPaint(
            painter: _ScopePainter(samples, Theme.of(context).colorScheme.primary),
            child: const SizedBox.expand(),
          ),
        ),
      ],
    );
  }
}

class _ScopePainter extends CustomPainter {
  _ScopePainter(this.samples, this.color);
  final List<ScopeSample> samples;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final border = Paint()
      ..color = color.withValues(alpha: 0.3)
      ..style = PaintingStyle.stroke;
    canvas.drawRect(Offset.zero & size, border);
    if (samples.length < 2) return;
    var lo = samples.first.value, hi = samples.first.value;
    for (final p in samples) {
      if (p.value < lo) lo = p.value;
      if (p.value > hi) hi = p.value;
    }
    if (hi == lo) {
      hi = lo + 1;
    }
    final t0 = samples.first.timeMs, t1 = samples.last.timeMs;
    final span = (t1 - t0) == 0 ? 1 : (t1 - t0);
    final path = Path();
    for (var i = 0; i < samples.length; i++) {
      final x = (samples[i].timeMs - t0) / span * size.width;
      final y = size.height - (samples[i].value - lo) / (hi - lo) * (size.height - 8) - 4;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(covariant _ScopePainter old) => old.samples != samples || old.color != color;
}
