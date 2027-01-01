import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:microblock_app/app.dart';
import 'package:microblock_app/ui/canvas.dart';
import 'package:microblock_app/ui/canvas_controls.dart';

import 'support/phone_test_helpers.dart';

// The canvas is for blocks only: it keeps all its space, the joystick pans the view,
// the arrows zoom, and dragging the empty background does not move the view.
// One test per file: several testWidgets in one file hang at shutdown.

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('phone: canvas has its full area; joystick pans; zoom arrows zoom; background does not pan',
      (tester) async {
    phoneSize(tester);
    final s = await stateFor(fa: false);
    s.addBlock('constant');
    final id = s.nodes.single.id;
    s.moveBy(id, const Offset(100, 100) - s.positionOf(id));
    await tester.pumpWidget(MicroBlockApp(state: s, examples: const []));
    await settle(tester);

    final canvas = tester.getRect(find.byType(BlockCanvas));
    expect(canvas.height, greaterThan(340), reason: 'canvas lost space (got ${canvas.height})');
    expect(
      find.descendant(of: find.byType(BlockCanvas), matching: find.byType(CanvasDock)),
      findsNothing,
      reason: 'controls must not sit on the canvas',
    );
    expect(find.byType(CanvasDock), findsOneWidget);

    final hdr = find.byKey(ValueKey('hdr_$id'));

    // Background drag must not move the view.
    final before = tester.getTopLeft(hdr);
    await tester.dragFrom(canvas.topLeft + const Offset(20, 120), const Offset(-80, -40));
    await settle(tester);
    expect(tester.getTopLeft(hdr), before, reason: 'background drag panned the canvas');

    // Joystick pushed right: the view moves right, so the block moves left on screen.
    final joy = find.byKey(const ValueKey('canvas_joystick'));
    final c = tester.getCenter(joy);
    final gesture = await tester.startGesture(c);
    await tester.pump();
    await gesture.moveBy(const Offset(28, 0));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await gesture.up();
    await settle(tester);
    expect(tester.getTopLeft(hdr).dx, lessThan(before.dx - 20), reason: 'joystick did not pan the view');
    expect(s.canvasJoy.value, Offset.zero, reason: 'joystick not released');

    // Zoom in (right arrow) makes the block bigger on screen.
    final w0 = tester.getRect(hdr).width;
    await tester.tap(find.byIcon(Icons.chevron_right));
    await settle(tester);
    expect(tester.getRect(hdr).width, greaterThan(w0), reason: 'zoom in did not work');

    // Fit from the dock.
    await tester.tap(find.byIcon(Icons.fit_screen));
    await settle(tester);
    expect(tester.takeException(), isNull);
  });
}
