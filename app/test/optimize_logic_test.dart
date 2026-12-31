import 'package:flutter_test/flutter_test.dart';

import 'support/phone_test_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('simplify removes redundant blocks, checks them by simulation, and undo restores them', () async {
    final s = await stateFor();
    s.loadProjectJson(reducibleJson());
    final before = s.nodes.length;
    expect(before, 7);

    final out = s.optimizeActive();

    expect(out.applied, isTrue);
    expect(out.equivalence!.equivalent, isTrue);
    expect(s.nodes.length, 4);
    expect(s.validation.ok, isTrue);
    expect(s.canUndo, isTrue);

    s.undo();
    expect(s.nodes.length, before);
  });

  test('simplify on a project with nothing to remove changes nothing and pushes no undo step', () async {
    final s = await stateFor();
    s.addBlock('blink');
    final undoBefore = s.canUndo;
    final out = s.optimizeActive();
    expect(out.applied, isFalse);
    expect(out.result.changed, isFalse);
    expect(s.nodes.length, 1);
    expect(s.canUndo, undoBefore);
  });
}
