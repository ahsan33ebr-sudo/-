import 'package:flutter/material.dart';
import 'package:microblock_engine/microblock_engine.dart';

import '../state/app_state.dart';

/// Multi-board project: the boards, the bus pins and I2C address of each, and the links between them.
class BoardsView extends StatelessWidget {
  const BoardsView({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final t = state.strings;
    final fa = state.isFa;
    final slots = state.slots;
    final active = slots[state.activeIndex];
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Text(t('boardsTitle'), style: const TextStyle(fontWeight: FontWeight.bold)),
        for (var i = 0; i < slots.length; i++)
          ListTile(
            dense: true,
            selected: i == state.activeIndex,
            leading: Icon(i == state.activeIndex ? Icons.radio_button_checked : Icons.radio_button_off),
            title: Text(fa ? slots[i].board.nameFa : slots[i].board.nameEn),
            subtitle: Text(slots[i].id),
            onTap: () => state.setActiveBoard(slots[i].id),
            trailing: slots.length > 1
                ? IconButton(
                    tooltip: t('removeBoard'),
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => state.removeBoard(slots[i].id),
                  )
                : null,
          ),
        const SizedBox(height: 4),
        DropdownButton<String>(
          hint: Text(t('addBoard')),
          isExpanded: true,
          value: null,
          items: [
            for (final b in state.boards) DropdownMenuItem(value: b.id, child: Text(fa ? b.nameFa : b.nameEn)),
          ],
          onChanged: (v) {
            if (v != null) state.addBoard(v);
          },
        ),
        const Divider(height: 24),
        Text('${t('activeBoard')}: ${fa ? active.board.nameFa : active.board.nameEn}',
            style: const TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        Text(t('busPins')),
        _pinRow(t('uartRx'), 'uartRx', PinKind.uart, active.uartRxPin),
        _pinRow(t('uartTx'), 'uartTx', PinKind.uart, active.uartTxPin),
        _pinRow(t('i2cSda'), 'i2cSda', PinKind.i2c, active.i2cSdaPin),
        _pinRow(t('i2cScl'), 'i2cScl', PinKind.i2c, active.i2cSclPin),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Expanded(flex: 4, child: Text(t('i2cAddress'))),
              Expanded(
                flex: 5,
                child: TextFormField(
                  key: ValueKey('addr-${active.id}'),
                  initialValue: active.i2cAddress?.toString() ?? '',
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(isDense: true, border: OutlineInputBorder()),
                  onFieldSubmitted: (v) {
                    final text = v.trim();
                    if (text.isEmpty) {
                      state.setI2cAddress(null);
                    } else {
                      final n = int.tryParse(text);
                      if (n != null) state.setI2cAddress(n);
                    }
                  },
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 24),
        Text(t('linksTitle'), style: const TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        ..._links(context),
      ],
    );
  }

  List<Widget> _links(BuildContext context) {
    final t = state.strings;
    final all = state.links;
    if (all.isEmpty) return [Text(t('noLinks'))];
    final channels = <String>{for (final e in all) e.channel};
    final out = <Widget>[];
    for (final ch in channels) {
      final ends = all.where((e) => e.channel == ch).toList();
      final tx = ends.where((e) => e.isTx).toList();
      final rx = ends.where((e) => !e.isTx).toList();
      final from = tx.isEmpty ? '?' : _boardName(tx.first.slotId);
      final to = rx.isEmpty ? '?' : rx.map((e) => _boardName(e.slotId)).toSet().join(', ');
      final transport = ends.first.transport;
      final addr = transport == 'i2c' ? ' · 0x${ends.first.address.toRadixString(16).toUpperCase()}' : '';
      final problem = tx.length != 1 || rx.isEmpty;
      out.add(ListTile(
        dense: true,
        leading: Icon(problem ? Icons.error_outline : Icons.link,
            color: problem ? Theme.of(context).colorScheme.error : null),
        title: Text('$ch · $transport$addr'),
        subtitle: Text('$from → $to  (${t('linkRole')})'),
      ));
    }
    return out;
  }

  String _boardName(String slotId) {
    final s = state.slots.where((x) => x.id == slotId).firstOrNull;
    if (s == null) return slotId;
    return state.isFa ? s.board.nameFa : s.board.nameEn;
  }

  Widget _pinRow(String label, String role, PinKind kind, String? value) {
    final pins = state.board.pins.where((p) => p.kinds.contains(kind)).map((p) => p.name).toList();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(flex: 4, child: Text(label)),
          Expanded(
            flex: 5,
            child: DropdownButton<String?>(
              value: pins.contains(value) ? value : null,
              isExpanded: true,
              items: [
                const DropdownMenuItem<String?>(value: null, child: Text('—')),
                for (final n in pins) DropdownMenuItem<String?>(value: n, child: Text(n)),
              ],
              onChanged: (v) => state.setBusPin(role, v),
            ),
          ),
        ],
      ),
    );
  }
}
