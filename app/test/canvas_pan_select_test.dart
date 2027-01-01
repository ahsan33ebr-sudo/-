import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:microblock_app/app.dart';
import 'package:microblock_app/ui/canvas_controls.dart';

import 'support/phone_test_helpers.dart';

// Reproduction of the user's report: after the view is moved (joystick pan, zoom),
// a block must still be selectable and wirable. One test per file.

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('phone: after joystick pan, the block can still be selected and wired', (tester) async {
    phoneSize(tester);
    final s = await stateFor(fa: false);
    s.addBlock('constant');
    final src = s.nodes.last.id;
    s.addBlock('digital_out');
    final sink = s.nodes.last.id;
    s.moveBy(src, const Offset(20, 20) - s.positionOf(src));
    s.moveBy(sink, const Offset(20, 200) - s.positionOf(sink));
    await tester.pumpWidget(MicroBlockApp(state: s, examples: const []));
    await settle(tester);

    // Push the joystick sideways for a moment, then let go.
    final joy = find.byKey(const ValueKey('canvas_joystick'));
    final g = await tester.startGesture(tester.getCenter(joy));
    await tester.pump();
    await g.moveBy(const Offset(-28, 0)); // sideways: both blocks stay on screen
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await g.up();
    await settle(tester);

    final hdr = find.byKey(ValueKey('hdr_$sink'));
    await tester.tap(hdr, warnIfMissed: false);
    await settle(tester);
    expect(s.selectedId, sink, reason: 'block not selectable after joystick pan');

    await tester.tap(find.byKey(ValueKey('out_${src}_value')), warnIfMissed: false);
    await settle(tester);
    expect(s.pendingFrom?.node, src, reason: 'output not usable after pan');
    await tester.tap(find.byKey(ValueKey('in_${sink}_value')), warnIfMissed: false);
    await settle(tester);
    expect(s.wires.any((w) => w.fromNode == src && w.toNode == sink), isTrue,
        reason: 'wire not created after pan');
  });
}
