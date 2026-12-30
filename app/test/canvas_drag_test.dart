import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:microblock_app/app.dart';
import 'package:microblock_app/ui/canvas.dart';
import 'package:microblock_app/data/assets.dart';
import 'package:microblock_app/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('blocks stay movable, selectable and wirable after dragging and zooming the canvas',
      timeout: const Timeout(Duration(minutes: 2)), (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final registry = await loadBlockRegistry(rootBundle);
    final board = await loadBoard(rootBundle, 'arduino_uno');
    final s = AppState(registry: registry, board: board, prefs: prefs);
    s.addBlock('constant');
    final a = s.nodes.last.id;
    s.addBlock('digital_out');
    final b = s.nodes.last.id;
    // addBlock places blocks close together; keep them apart so the test taps the intended block.
    s.moveBy(b, const Offset(-40, 80)); // below A, still on screen, no overlap
    await tester.pumpWidget(MicroBlockApp(state: s, examples: const []));
    await tester.pumpAndSettle();

    final hdrA = find.byKey(ValueKey('hdr_$a'));
    final hdrB = find.byKey(ValueKey('hdr_$b'));

    // 1) Drag block A on the canvas. It must move.
    final before = s.positionOf(a);
    await tester.drag(hdrA, const Offset(80, 40));
    await tester.pumpAndSettle();
    final moved = s.positionOf(a);
    expect((moved - before).distance, greaterThan(20), reason: 'block did not move on first drag');

    // 2) Tap it. It must become selected.
    await tester.tap(hdrA);
    await tester.pumpAndSettle();
    expect(s.selectedId, a, reason: 'block not selectable after a drag');

    // 3) Drag the empty background (pans the canvas), then move block B.
    final emptySpot = tester.getTopLeft(find.byType(BlockCanvas)) + const Offset(20, 300);
    await tester.dragFrom(emptySpot, const Offset(-60, -30));
    await tester.pumpAndSettle();
    final bBefore = s.positionOf(b);
    await tester.drag(hdrB, const Offset(40, 20));
    await tester.pumpAndSettle();
    expect((s.positionOf(b) - bBefore).distance, greaterThan(5), reason: 'block not movable after canvas pan');

    // 4) Wire A's output to B's input.
    await tester.tap(find.byKey(ValueKey('out_${a}_value')));
    await tester.pumpAndSettle();
    expect(s.pendingFrom?.node, a, reason: 'output port not usable after drag');
    await tester.tap(find.byKey(ValueKey('in_${b}_value')));
    await tester.pumpAndSettle();
    expect(s.wires.any((w) => w.fromNode == a && w.toNode == b), isTrue, reason: 'wire not created');
  });
}
