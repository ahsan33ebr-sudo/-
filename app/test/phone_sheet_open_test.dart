import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:microblock_app/app.dart';
import 'package:microblock_app/ui/palette.dart';

import 'support/phone_test_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('on a phone, Add block opens the block list', (tester) async {
    phoneSize(tester);
    final s = await stateFor(fa: false);

    await tester.pumpWidget(MicroBlockApp(state: s, examples: const []));
    await settle(tester);

    await tester.tap(find.byIcon(Icons.add).first);
    await settle(tester);
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.byType(PalettePanel), findsOneWidget);
    Navigator.of(tester.element(find.byType(PalettePanel))).pop();
    await settle(tester);
    expect(find.byType(BottomSheet), findsNothing);
  });
}
