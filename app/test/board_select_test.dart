import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:microblock_app/data/assets.dart';
import 'package:microblock_app/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

const blinkUno = '{"board":"arduino_uno","lang":"cpp","nodes":[{"id":"b","block":"blink","params":{"pin":13}}],"wires":[]}';

Future<AppState> makeState({String? defaultJson = blinkUno}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final registry = await loadBlockRegistry(rootBundle);
  final boards = await loadBoards(rootBundle);
  final board = boards.firstWhere((b) => b.id == 'arduino_uno');
  return AppState(registry: registry, board: board, boards: boards, prefs: prefs, defaultProjectJson: defaultJson);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('all board packages are loaded from the assets', () async {
    final boards = await loadBoards(rootBundle);
    expect(boards.map((b) => b.id).toList(), containsAll(['arduino_uno', 'arduino_nano', 'arduino_mega']));
  });

  test('switching to Mega keeps a valid pin and validates', () async {
    final s = await makeState();
    s.setBoard('arduino_mega');
    expect(s.board.id, 'arduino_mega');
    expect(s.project.boardId, 'arduino_mega');
    expect(s.boardChanges, isEmpty);
    expect(s.validation.ok, isTrue, reason: s.validation.diagnostics.join('\n'));
  });

  test('a pin missing on the new board is re-assigned and listed', () async {
    final s = await makeState(defaultJson: '{"board":"arduino_mega","lang":"cpp","nodes":[{"id":"b","block":"blink","params":{"pin":44}}],"wires":[]}');
    expect(s.board.id, 'arduino_mega'); // the project's own board is used on restore
    s.setBoard('arduino_nano');
    expect(s.boardChanges.single.nodeId, 'b');
    expect(s.boardChanges.single.from, 44);
    expect(s.validation.ok, isTrue, reason: s.validation.diagnostics.join('\n'));
  });

  test('undo returns to the previous board', () async {
    final s = await makeState();
    s.setBoard('arduino_nano');
    expect(s.board.id, 'arduino_nano');
    s.undo();
    expect(s.board.id, 'arduino_uno');
    expect(s.project.boardId, 'arduino_uno');
  });

  test('an unknown board id is ignored', () async {
    final s = await makeState();
    s.setBoard('no_such_board');
    expect(s.board.id, 'arduino_uno');
  });
}
