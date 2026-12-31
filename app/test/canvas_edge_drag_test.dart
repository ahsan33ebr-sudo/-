import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:microblock_app/app.dart';
import 'package:microblock_app/data/assets.dart';
import 'package:microblock_app/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Regression: a block dragged above or left of the canvas origin could no longer
// be selected or wired, because hit testing does not reach children outside the
// canvas square. Blocks are now clamped inside the canvas.

/// Finger-like drag: many small pointer moves, as on a touch screen.
Future<void> _fingerDrag(WidgetTester tester, Finder f, Offset total, {int steps = 12}) async {
  final g = await tester.startGesture(tester.getCenter(f), pointer: 7);
  for (var i = 0; i < steps; i++) {
    await g.moveBy(total / steps.toDouble());
    await tester.pump(const Duration(milliseconds: 16));
  }
  await g.up();
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('clampOrigin keeps a block origin inside the canvas', () {
    expect(CanvasGeometry.clampOrigin(const Offset(-83, -47)), const Offset(0, 0));
    expect(CanvasGeometry.clampOrigin(const Offset(100, 90)), const Offset(100, 90));
    expect(
      CanvasGeometry.clampOrigin(const Offset(1e6, 1e6)),
      Offset(CanvasGeometry.canvasExtent - CanvasGeometry.cardWidth, CanvasGeometry.canvasExtent - CanvasGeometry.cardWidth),
    );
  });

  testWidgets('a block dragged past the top-left corner stays selectable and wirable', (tester) async {
    // Logical 400x800 phone screen at density 2.
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final registry = await loadBlockRegistry(rootBundle);
    final board = await loadBoard(rootBundle, 'arduino_uno');
    final s = AppState(registry: registry, board: board, prefs: prefs);
    s.addBlock('constant');
    final a = s.nodes.last.id;
    s.addBlock('digital_out');
    final b = s.nodes.last.id;
    s.moveBy(b, const Offset(-40, 80));
    await tester.pumpWidget(MicroBlockApp(state: s, examples: const []));
    await tester.pumpAndSettle();

    final hdrA = find.byKey(ValueKey('hdr_$a'));
    await _fingerDrag(tester, hdrA, const Offset(-200, -150));
    expect(s.positionOf(a).dx, greaterThanOrEqualTo(0));
    expect(s.positionOf(a).dy, greaterThanOrEqualTo(0));

    await tester.tap(hdrA);
    await tester.pumpAndSettle();
    expect(s.selectedId, a, reason: 'block not selectable after being dragged to the corner');

    await tester.tap(find.byKey(ValueKey('out_${a}_value')));
    await tester.pumpAndSettle();
    expect(s.pendingFrom?.node, a, reason: 'output port not usable after being dragged to the corner');
    await tester.tap(find.byKey(ValueKey('in_${b}_value')));
    await tester.pumpAndSettle();
    expect(s.wires.any((w) => w.fromNode == a && w.toNode == b), isTrue);
  });
}
