import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:microblock_app/app.dart';

import 'support/phone_test_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the simplify dialog reports the block count and the steps', (
    tester,
  ) async {
    phoneSize(tester);
    final s = await stateFor(fa: false);
    s.loadProjectJson(reducibleJson());
    final examples = examplesFor();

    await tester.pumpWidget(MicroBlockApp(state: s, examples: examples));
    await settle(tester);

    await tester.tap(find.byIcon(Icons.auto_fix_high));
    await settle(tester);

    expect(find.text('Simplify blocks'), findsOneWidget);
    expect(find.textContaining('Blocks: 7 → 4'), findsOneWidget);
    expect(find.textContaining('Duplicate block merged'), findsOneWidget);
    expect(find.textContaining('Neutral block'), findsOneWidget);
    expect(find.textContaining('Block with no effect removed'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await settle(tester);
    expect(find.text('Simplify blocks'), findsNothing);
  });
}
