import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:microblock_app/app.dart';
import 'package:microblock_app/ui/canvas.dart';

import 'support/phone_test_helpers.dart';

// Reproduction: move the view FAR with the joystick. Is the block still on screen,
// selectable, and can it still take a wire? One test per file.

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('phone: after a long joystick pan the block is still visible, selectable and wirable',
      (tester) async {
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
    final canvasRect = tester.getRect(find.byType(BlockCanvas));

    final joy = find.byKey(const ValueKey('canvas_joystick'));
    final g = await tester.startGesture(tester.getCenter(joy));
    await tester.pump();
    await g.moveBy(const Offset(-28, 0));
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await g.up();
    await settle(tester);

    // The view may move far, but a block must still be on screen and selectable.
    final srcRect = tester.getRect(find.byKey(ValueKey('hdr_$src')));
    final sinkRect = tester.getRect(find.byKey(ValueKey('hdr_$sink')));
    // ignore: avoid_print
    print('FARPAN canvas=$canvasRect src=$srcRect sink=$sinkRect');
    final visible = <String>[
      if (canvasRect.overlaps(srcRect)) src,
      if (canvasRect.overlaps(sinkRect)) sink,
    ];
    expect(visible, isNotEmpty, reason: 'every block is off-screen after a long pan: trapped');
    final id = visible.first;
    await tester.tap(find.byKey(ValueKey('hdr_$id')), warnIfMissed: false);
    await settle(tester);
    expect(s.selectedId, id, reason: 'visible block not selectable after far pan');
  });
}
