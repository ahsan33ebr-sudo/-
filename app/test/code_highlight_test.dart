import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:microblock_app/data/assets.dart';
import 'package:microblock_app/state/app_state.dart';
import 'package:microblock_app/ui/code_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('selecting a block highlights only its own generated lines', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final registry = await loadBlockRegistry(rootBundle);
    final board = await loadBoard(rootBundle, 'arduino_uno');
    final examples = await loadExamples(rootBundle);
    final s = AppState(registry: registry, board: board, prefs: prefs, defaultProjectJson: examples.first.json);
    s.addBlock('digital_out');
    final code = s.code!;
    final lines = code.split('\n');
    final blink = s.nodes.first.id;

    final hl = blockLines(lines, blink);
    expect(hl, isNotEmpty);
    for (final i in hl) {
      final line = lines[i];
      final owned = line.contains('// @block $blink') || !line.trim().startsWith('// @block');
      expect(owned, isTrue, reason: 'line $i belongs to another block: $line');
    }
    final other = s.nodes.last.id;
    expect(s.nodes.length, 2);
    expect(other == blink, isFalse);
    final hlOther = blockLines(lines, other);
    expect(hlOther.intersection(hl), isEmpty);
    expect(blockLines(lines, null), isEmpty);
  });
}
