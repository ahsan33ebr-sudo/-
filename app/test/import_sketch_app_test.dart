import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:microblock_app/data/assets.dart';
import 'package:microblock_app/state/app_state.dart';
import 'package:microblock_app/ui/project_dialogs.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Import Arduino code: paste, convert, see what became blocks and what did not, open it.

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('paste a sketch, convert, and open it as a project', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final registry = await loadBlockRegistry(rootBundle);
    final board = await loadBoard(rootBundle, 'arduino_uno');
    final s = AppState(registry: registry, board: board, prefs: prefs);
    s.addBlock('constant'); // a current project, so the import saves it first

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (ctx) => Center(
            child: ElevatedButton(
              onPressed: () => showImportDialog(ctx, s),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const ValueKey('import_code')), '''
void setup() { pinMode(13, OUTPUT); pinMode(2, INPUT_PULLUP); }
void loop() {
  int b = digitalRead(2);
  digitalWrite(13, HIGH);
  delay(100);
}
''');
    await tester.tap(find.byKey(const ValueKey('import_convert')));
    await tester.pumpAndSettle();
    expect(find.textContaining('delay()'), findsOneWidget, reason: 'the skipped delay line must be listed');

    await tester.ensureVisible(find.byKey(const ValueKey('import_open')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('import_open')));
    await tester.pumpAndSettle();
    expect(s.nodes.map((n) => n.block).toSet(), {'digital_in', 'digital_out'});
    // The project it replaced was saved first.
    expect(s.library.list(), isNotEmpty);
  });
}
