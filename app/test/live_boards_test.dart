import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:microblock_app/data/assets.dart';
import 'package:microblock_app/state/app_state.dart';
import 'package:microblock_app/ui/live_boards.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Two boards run together: a value sent by board A on channel TEMP reaches board B,
// and the live panel shows both boards and the channel while the simulator runs.

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('two boards exchange a link value and the live panel shows it', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final registry = await loadBlockRegistry(rootBundle);
    final uno = await loadBoard(rootBundle, 'arduino_uno');
    final esp = await loadBoard(rootBundle, 'esp32_devkit_v1');
    final s = AppState(registry: registry, board: uno, prefs: prefs, boards: [uno, esp]);

    // Board A (Uno): constant 7 sent on TEMP.
    s.addBlock('constant');
    final c = s.nodes.last.id;
    s.setParam(c, 'value', 7);
    s.addBlock('link_value_tx');
    final tx = s.nodes.last.id;
    s.setParam(tx, 'channel', 'TEMP');
    s.startWire(c, 'value');
    s.finishWireTo(tx, 'in');
    final slotA = s.slots[0].id;

    // Board B (ESP32): receives TEMP.
    s.addBoard(esp.id);
    s.addBlock('link_value_rx');
    final rx = s.nodes.last.id;
    s.setParam(rx, 'channel', 'TEMP');
    final slotB = s.slots[1].id;

    s.simReset();
    s.simRun(50);
    expect(s.simError, isNull);
    expect(s.multi, isNotNull);
    expect(s.multi!.sims[slotA]!.linkOut['TEMP'], 7);
    expect(s.multi!.sims[slotB]!.linkIn['TEMP'], 7);
    expect(s.multi!.sims[slotB]!.outputs[rx]?['value'], 7);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(child: LiveBoardsPanel(state: s)),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('channel_TEMP')), findsOneWidget);
    expect(find.textContaining('7.00'), findsWidgets);
    expect(find.byKey(ValueKey('board_$slotB')), findsOneWidget);
  });
}
