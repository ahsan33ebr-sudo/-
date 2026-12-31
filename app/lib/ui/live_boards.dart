import 'package:flutter/material.dart';
import 'package:microblock_engine/microblock_engine.dart';

import '../state/app_state.dart';

/// All boards at once while the simulator runs: each board's pins and link values,
/// and every link channel with the board that sends it and the boards that receive it.
/// Tapping a board makes it the active board, so its inputs can be changed in the panel below.
class LiveBoardsPanel extends StatelessWidget {
  const LiveBoardsPanel({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([state, state.simTick]),
      builder: (context, _) {
        final t = state.strings;
        final scheme = Theme.of(context).colorScheme;
        final multi = state.multi;
        final slots = state.slots;

        // Channel -> sender board names and the values they send (from every board's linkOut).
        final sent = <String, List<String>>{};
        final received = <String, List<String>>{};
        for (final slot in slots) {
          final sim = multi?.sims[slot.id];
          if (sim == null) continue;
          final name = _boardName(state, slot);
          for (final e in sim.linkOut.entries) {
            sent.putIfAbsent(e.key, () => []).add('$name = ${_fmt(e.value)}');
          }
          for (final e in sim.linkIn.entries) {
            received.putIfAbsent(e.key, () => []).add('$name = ${_fmt(e.value)}');
          }
        }
        final channels = {...sent.keys, ...received.keys}.toList()..sort();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(t('liveBoards'), style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 4),
            Text(t('tapToEdit'), style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 6),
            for (final slot in slots)
              _BoardTile(
                state: state,
                slot: slot,
                sim: multi?.sims[slot.id],
                active: slot.id == slots[state.activeIndex].id,
                scheme: scheme,
              ),
            const SizedBox(height: 6),
            Text(t('linkChannels'), style: Theme.of(context).textTheme.titleSmall),
            if (channels.isEmpty)
              Text(t('noLinkTraffic'), style: Theme.of(context).textTheme.bodySmall)
            else
              for (final ch in channels)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text(
                    '$ch: ${t('linkSent')} [${(sent[ch] ?? const []).join(', ')}]  '
                    '→ ${t('linkReceived')} [${(received[ch] ?? const []).join(', ')}]',
                    key: ValueKey('channel_$ch'),
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                  ),
                ),
          ],
        );
      },
    );
  }

  static String _boardName(AppState s, BoardSlotState slot) => s.isFa ? slot.board.nameFa : slot.board.nameEn;

  static String _fmt(Object v) {
    if (v is bool) return v ? 'true' : 'false';
    if (v is num) return v.toStringAsFixed(2);
    return '$v';
  }
}

class _BoardTile extends StatelessWidget {
  const _BoardTile({
    required this.state,
    required this.slot,
    required this.sim,
    required this.active,
    required this.scheme,
  });

  final AppState state;
  final BoardSlotState slot;
  final Simulator? sim;
  final bool active;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    final t = state.strings;
    final pins = sim == null
        ? const <String>[]
        : [
            for (final e in sim!.pinLevels.entries) 'pin ${e.key}: ${e.value ? 'ON' : 'OFF'}',
            for (final e in sim!.pwmDuty.entries) 'pwm ${e.key}: ${e.value.toStringAsFixed(0)}%',
          ];
    final link = sim == null
        ? const <String>[]
        : [
            for (final e in sim!.linkOut.entries) '↑ ${e.key} = ${LiveBoardsPanel._fmt(e.value)}',
            for (final e in sim!.linkIn.entries) '↓ ${e.key} = ${LiveBoardsPanel._fmt(e.value)}',
          ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: InkWell(
        key: ValueKey('board_${slot.id}'),
        borderRadius: BorderRadius.circular(10),
        onTap: () => state.setActiveBoard(slot.id),
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: active ? scheme.primary : scheme.outlineVariant, width: active ? 2 : 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      LiveBoardsPanel._boardName(state, slot),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Chip(
                    visualDensity: VisualDensity.compact,
                    label: Text(sim == null ? t('boardIdle') : t('boardRunning')),
                  ),
                ],
              ),
              if (pins.isNotEmpty || link.isNotEmpty)
                Text(
                  [...pins, ...link].join('   '),
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
