import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:microblock_app/ui/palette.dart';

import 'support/phone_test_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'picking a block in the list adds it and reports back (the sheet then closes)',
    (tester) async {
      phoneSize(tester);
      final s = await stateFor(fa: false);
      var picked = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PalettePanel(state: s, onPicked: () => picked++),
          ),
        ),
      );
      await settle(tester);

      // The first tile is always built (the list is lazy).
      await tester.tap(find.byType(ListTile).first);
      await settle(tester);

      expect(s.nodes.length, 1);
      expect(s.nodes.single.block, isNotEmpty);
      expect(picked, 1);
    },
  );
}
