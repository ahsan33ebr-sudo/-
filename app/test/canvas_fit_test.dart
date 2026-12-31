import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:microblock_app/app.dart';
import 'package:microblock_app/data/assets.dart';
import 'package:microblock_app/state/app_state.dart';
import 'package:microblock_app/ui/canvas.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Canvas usability: a block moves when dragged anywhere on its card (not only the header),
// and the "fit all blocks" button brings every block into view.

Future<AppState> _state() async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final registry = await loadBlockRegistry(rootBundle);
  final board = await loadBoard(rootBundle, 'arduino_uno');
  return AppState(registry: registry, board: board, prefs: prefs);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('"fit all blocks" brings every block inside the canvas', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    final s = await _state();
    s.addBlock('constant');
    final a = s.nodes.last.id;
    s.addBlock('digital_out');
    final b = s.nodes.last.id;
    // Far apart, past the visible area.
    s.moveBy(a, const Offset(1400, 900));
    s.moveBy(b, const Offset(-30, 1200));
    await tester.pumpWidget(MicroBlockApp(state: s, examples: const []));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip(s.strings('fitView')));
    await tester.pumpAndSettle();

    final canvas = tester.getRect(find.byType(BlockCanvas));
    for (final id in [a, b]) {
      final r = tester.getRect(find.byKey(ValueKey('hdr_$id')));
      expect(canvas.contains(r.topLeft) && canvas.contains(r.bottomRight), isTrue,
          reason: 'block $id is outside the canvas after fit: $r in $canvas');
    }
  });
}
