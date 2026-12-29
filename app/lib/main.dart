import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'data/assets.dart';
import 'state/app_state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final registry = await loadBlockRegistry(rootBundle);
  final boards = await loadBoards(rootBundle);
  final board = boards.firstWhere((b) => b.id == 'arduino_uno');
  final examples = await loadExamples(rootBundle);
  final prefs = await SharedPreferences.getInstance();
  final state = AppState(
    registry: registry,
    board: board,
    boards: boards,
    prefs: prefs,
    defaultProjectJson: examples.first.json,
  );
  runApp(MicroBlockApp(state: state, examples: examples));
}
