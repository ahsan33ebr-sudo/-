import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:microblock_app/data/assets.dart';
import 'package:microblock_app/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Project library: saved projects survive a restart, can be reopened, renamed and deleted.
// "New project" starts empty, and undo brings the previous project back.
// One test per file: several testWidgets in one file hang when the test process shuts down.

Future<AppState> _state(SharedPreferences prefs) async {
  final registry = await loadBlockRegistry(rootBundle);
  final board = await loadBoard(rootBundle, 'arduino_uno');
  return AppState(registry: registry, board: board, prefs: prefs);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('library: save, reopen after restart, new project, rename, delete, undo', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final s = await _state(prefs);
    s.addBlock('constant');
    final nodeId = s.nodes.single.id;

    final saved = s.library.save('My sensor', s.projectJson());
    expect(s.library.list().map((e) => e.name), ['My sensor']);

    // A restart (new AppState on the same storage) still sees the saved project.
    final again = await _state(prefs);
    expect(again.library.list().single.name, 'My sensor');

    // New project starts empty; the saved one can be opened again.
    again.newProject();
    expect(again.nodes, isEmpty);
    again.loadProjectJson(again.library.list().single.json);
    expect(again.nodes.map((n) => n.id), [nodeId]);

    again.library.rename(saved.id, 'Renamed');
    expect(again.library.list().single.name, 'Renamed');

    again.library.delete(saved.id);
    expect(again.library.list(), isEmpty);

    // Undo after a new project brings the previous project back.
    again.newProject();
    expect(again.nodes, isEmpty);
    again.undo();
    expect(again.nodes.length, 1);
  });
}
