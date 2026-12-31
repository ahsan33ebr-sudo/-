import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:microblock_app/app.dart';
import 'package:microblock_app/ui/canvas.dart';

import 'support/phone_test_helpers.dart';

// Regression: on a phone, a block that has been dragged must still be selectable
// and must still take an input wire and give an output wire.
// One test per file: several testWidgets in one file hang when the test process shuts down.

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('phone: drag a block, then select it, then wire its input and output', (tester) async {
    phoneSize(tester);
    final s = await stateFor(fa: false);
    s.addBlock('constant'); // source, output 'value'
    final src = s.nodes.last.id;
    s.addBlock('gain'); // middle block: input 'in', output 'out'
    final mid = s.nodes.last.id;
    s.addBlock('digital_out'); // sink, input 'value'
    final sink = s.nodes.last.id;
    // Put the blocks at known spots inside the visible phone canvas, so each one has its own tap target.
    void placeAt(String id, Offset target) => s.moveBy(id, target - s.positionOf(id));
    placeAt(src, const Offset(20, 20));
    placeAt(mid, const Offset(20, 130));
    placeAt(sink, const Offset(20, 240));

    await tester.pumpWidget(MicroBlockApp(state: s, examples: const []));
    await settle(tester);

    // 1) Drag the middle block.
    final before = s.positionOf(mid);
    await tester.drag(find.byKey(ValueKey('hdr_$mid')), const Offset(30, 24));
    await settle(tester);
    expect((s.positionOf(mid) - before).distance, greaterThan(10), reason: 'block did not move');

    // 2) Select it by tapping.
    await tester.tap(find.byKey(ValueKey('hdr_$mid')));
    await settle(tester);
    expect(s.selectedId, mid, reason: 'block not selectable after a drag');

    // 3) Its input takes a wire from the source.
    await tester.tap(find.byKey(ValueKey('out_${src}_value')));
    await settle(tester);
    expect(s.pendingFrom?.node, src, reason: 'source output not usable');
    await tester.tap(find.byKey(ValueKey('in_${mid}_in')));
    await settle(tester);
    expect(s.wires.any((w) => w.fromNode == src && w.toNode == mid), isTrue,
        reason: 'input of the dragged block does not take a wire');

    // 4) Its output gives a wire to the sink.
    await tester.tap(find.byKey(ValueKey('out_${mid}_out')));
    await settle(tester);
    expect(s.pendingFrom?.node, mid, reason: 'output of the dragged block not usable');
    await tester.tap(find.byKey(ValueKey('in_${sink}_value')));
    await settle(tester);
    expect(s.wires.any((w) => w.fromNode == mid && w.toNode == sink), isTrue,
        reason: 'output of the dragged block does not give a wire');
    expect(find.byType(BlockCanvas), findsOneWidget);
  });
}
