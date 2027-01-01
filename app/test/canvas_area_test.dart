import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:microblock_app/app.dart';
import 'package:microblock_app/ui/canvas.dart';

import 'support/phone_test_helpers.dart';

// The canvas keeps all of its area on a phone; zoom, fit and full-screen live outside it.
// One test per file: several testWidgets in one file hang at shutdown.

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('phone: canvas uses its full area, toolbar is outside the canvas', (tester) async {
    phoneSize(tester);
    final s = await stateFor(fa: false);
    s.addBlock('constant');
    await tester.pumpWidget(MicroBlockApp(state: s, examples: const []));
    await settle(tester);

    final canvas = tester.getRect(find.byType(BlockCanvas));
    expect(canvas.height, greaterThan(355), reason: 'canvas lost space (got ${canvas.height})');
    expect(
      find.descendant(of: find.byType(BlockCanvas), matching: find.byType(CanvasControls)),
      findsNothing,
      reason: 'viewport controls must not cover the canvas',
    );
    expect(find.byType(CanvasControls), findsOneWidget);

    // Fit works from the toolbar outside the canvas.
    await tester.tap(find.byIcon(Icons.fit_screen));
    await settle(tester);
    expect(tester.takeException(), isNull);
  });
}
