import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:microblock_app/app.dart';
import 'package:microblock_app/data/assets.dart';
import 'package:microblock_app/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Canvas usability: a block moves when dragged anywhere on its card (not only the header),
// and the "fit all blocks" button brings every block into view.

Future<AppState> _state() async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final registry = await loadBlockRegistry(rootBundle);
  final board = await loadBoard(rootBundle, 'arduino_uno');
  return AppState(registry: registry, board: board, prefs: prefs);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('dragging the body of a card (not its header) moves the block', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    final s = await _state();
    s.addBlock('constant');
    final a = s.nodes.last.id;
    await tester.pumpWidget(MicroBlockApp(state: s, examples: const []));
    await tester.pumpAndSettle();

    final card = find.byKey(ValueKey('hdr_$a'));
    final before = s.positionOf(a);
    // The card is 62 px tall; its centre is 31 px down. +12 px is the label row, not a port.
    final start = tester.getCenter(card) + const Offset(0, 12);
    final g = await tester.startGesture(start, pointer: 3);
    for (var i = 0; i < 10; i++) {
      await g.moveBy(const Offset(9, 6));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await g.up();
    await tester.pumpAndSettle();
    expect((s.positionOf(a) - before).distance, greaterThan(40), reason: 'card body did not drag the block');
  });
}
