import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:microblock_app/data/assets.dart';
import 'package:microblock_app/state/app_state.dart';
import 'package:microblock_app/app.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('tapping the toolbar Undo icon reverts an added block', (tester) async {
    tester.view.physicalSize = const Size(1600, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final registry = await loadBlockRegistry(rootBundle);
    final board = await loadBoard(rootBundle, 'arduino_uno');
    final s = AppState(registry: registry, board: board, prefs: prefs);
    s.addBlock('digital_out');
    expect(s.isFa, isTrue);
    expect(s.canUndo, isTrue);
    final before = s.nodes.length;

    await tester.pumpWidget(MicroBlockApp(state: s, examples: const []));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.undo));
    await tester.pumpAndSettle();

    expect(s.nodes.length, before - 1);
    expect(s.canRedo, isTrue);
  });
}
