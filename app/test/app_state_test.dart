import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:microblock_app/data/assets.dart';
import 'package:microblock_app/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<AppState> makeState({String? defaultJson}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final registry = await loadBlockRegistry(rootBundle);
  final board = await loadBoard(rootBundle, 'arduino_uno');
  return AppState(registry: registry, board: board, prefs: prefs, defaultProjectJson: defaultJson);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('adding Blink uses its default pin 13 and validates', () async {
    final s = await makeState();
    s.addBlock('blink');
    expect(s.nodes.single.params['pin'], 13);
    expect(s.validation.ok, isTrue, reason: s.validation.diagnostics.join('\n'));
    expect(s.code, contains('pinMode(13, OUTPUT);'));
  });

  test('second Digital Out avoids the pin already used', () async {
    final s = await makeState();
    s.addBlock('digital_out');
    s.addBlock('digital_out');
    final pins = s.nodes.map((n) => n.params['pin']).toSet();
    expect(pins.length, 2);
    expect(s.validation.errors.where((d) => d.code == 'pin_duplicate'), isEmpty);
  });

  test('undo and redo restore the project', () async {
    final s = await makeState();
    s.addBlock('blink');
    s.addBlock('digital_out');
    expect(s.nodes.length, 2);
    s.undo();
    expect(s.nodes.length, 1);
    s.redo();
    expect(s.nodes.length, 2);
  });

  test('wiring LM35 into Comparison clears the missing-input error', () async {
    final s = await makeState();
    s.addBlock('comparison');
    s.addBlock('lm35');
    final lm = s.nodes.firstWhere((n) => n.block == 'lm35').id;
    final cmp = s.nodes.firstWhere((n) => n.block == 'comparison').id;
    expect(s.validation.errors.map((d) => d.code), contains('input_missing'));
    s.startWire(lm, 'celsius');
    s.finishWireTo(cmp, 'a');
    expect(s.wires.single.fromNode, lm);
    expect(s.validation.errors.map((d) => d.code), isNot(contains('input_missing')));
  });

  test('example project loads with generated code', () async {
    final examples = await loadExamples(rootBundle);
    final s = await makeState(defaultJson: examples.first.json);
    expect(s.nodes, isNotEmpty);
    expect(s.validation.ok, isTrue, reason: s.validation.diagnostics.join('\n'));
    expect(s.code, contains('void loop()'));
  });

  test('block with cycle shows an error and no code', () async {
    final s = await makeState();
    s.addBlock('math');
    s.addBlock('gain');
    s.startWire('math1', 'out');
    s.finishWireTo('gain1', 'in');
    s.startWire('gain1', 'out');
    s.finishWireTo('math1', 'a');
    expect(s.validation.errors.map((d) => d.code), contains('algebraic_loop'));
    expect(s.code, isNull);
  });

  test('undo is available after a parameter edit and restores the old value', () async {
    final s = await makeState();
    s.addBlock('blink');
    final id = s.nodes.single.id;
    s.setParam(id, 'frequency', 2);
    expect(s.nodes.single.params['frequency'], 2);
    expect(s.canUndo, isTrue);
    s.undo();
    expect(s.nodes.single.params.containsKey('frequency'), isFalse);
    expect(s.canRedo, isTrue);
  });
}
