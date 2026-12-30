import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:microblock_app/app.dart';
import 'package:microblock_app/data/assets.dart';
import 'package:microblock_app/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<AppState> _state() async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final registry = await loadBlockRegistry(rootBundle);
  final board = await loadBoard(rootBundle, 'arduino_uno');
  return AppState(registry: registry, board: board, prefs: prefs);
}

void _phoneSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 1600); // 400x800 logical, a phone
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('tapping a block on a phone opens the Inspector with its settings', (tester) async {
    _phoneSize(tester);
    final s = await _state();
    s.addBlock('digital_out');
    s.select(null); // nothing selected yet

    await tester.pumpWidget(MicroBlockApp(state: s, examples: const []));
    await tester.pumpAndSettle();

    final def = s.definitionOf(s.nodes.first.id)!;
    final name = s.isFa ? def.nameFa : def.nameEn;
    await tester.tap(find.text(name).first);
    await tester.pumpAndSettle();

    expect(s.selectedId, isNotNull);
    expect(find.textContaining('ID: '), findsOneWidget);
  });
}
