import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:microblock_app/app.dart';

import 'support/phone_test_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the overflow menu holds examples, language and theme', (
    tester,
  ) async {
    phoneSize(tester);
    final s = await stateFor(fa: false);
    final examples = examplesFor();

    await tester.pumpWidget(MicroBlockApp(state: s, examples: examples));
    await settle(tester);

    await tester.tap(find.byIcon(Icons.more_vert));
    await settle(tester);
    expect(find.byIcon(Icons.translate), findsOneWidget);
    expect(find.text('Ready projects'), findsOneWidget);
    expect(find.text('Simplify'), findsWidgets);
  });
}
