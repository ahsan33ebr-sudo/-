import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:microblock_app/app.dart';

import 'support/phone_test_helpers.dart';

// Regression: on a phone, drag one block to many positions (twice), and after each
// move check that it can still be selected, and that its output and input take wires.
// One test per file: several testWidgets in one file hang at shutdown.

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('after dragging a block anywhere (twice), select and wire still work', (tester) async {
    phoneSize(tester);
    final failures = <String>[];
    // Drag destinations (screen-relative drag offsets from the block header centre).
    // Deterministic spread of drags: 40 pairs of moves of the same block, both on screen.
    final rnd = math.Random(7);
    final drags = <List<Offset>>[
      for (var i = 0; i < 40; i++)
        [
          Offset(rnd.nextInt(321) - 160.0, rnd.nextInt(401) - 200.0),
          Offset(rnd.nextInt(321) - 160.0, rnd.nextInt(401) - 200.0),
        ],
    ];
    for (final pair in drags) {
      final s = await stateFor(fa: false);
      s.addBlock('constant');
      final src = s.nodes.last.id;
      s.addBlock('gain');
      final mid = s.nodes.last.id;
      s.addBlock('digital_out');
      final sink = s.nodes.last.id;
      s.moveBy(src, const Offset(20, 20) - s.positionOf(src));
      s.moveBy(mid, const Offset(20, 130) - s.positionOf(mid));
      s.moveBy(sink, const Offset(20, 240) - s.positionOf(sink));
      await tester.pumpWidget(MicroBlockApp(state: s, examples: const []));
      await settle(tester);

      final hdr = find.byKey(ValueKey('hdr_$mid'));
      for (final d in pair) {
        await tester.drag(hdr, d);
        await settle(tester);
      }
      final tag = 'drags $pair pos=${s.positionOf(mid)}';

      await tester.tap(hdr, warnIfMissed: false);
      await settle(tester);
      if (s.selectedId != mid) failures.add('$tag: select failed');

      await tester.tap(find.byKey(ValueKey('out_${mid}_out')), warnIfMissed: false);
      await settle(tester);
      if (s.pendingFrom?.node != mid) failures.add('$tag: output tap failed');
      await tester.tap(find.byKey(ValueKey('in_${sink}_value')), warnIfMissed: false);
      await settle(tester);
      if (!s.wires.any((w) => w.fromNode == mid && w.toNode == sink)) failures.add('$tag: output->sink wire failed');

      await tester.tap(find.byKey(ValueKey('in_${mid}_in')), warnIfMissed: false);
      await settle(tester);
      await tester.tap(find.byKey(ValueKey('out_${src}_value')), warnIfMissed: false);
      await settle(tester);
      await tester.tap(find.byKey(ValueKey('in_${mid}_in')), warnIfMissed: false);
      await settle(tester);
      if (!s.wires.any((w) => w.fromNode == src && w.toNode == mid)) failures.add('$tag: src->input wire failed');
    }
    expect(failures, isEmpty);
  });
}
