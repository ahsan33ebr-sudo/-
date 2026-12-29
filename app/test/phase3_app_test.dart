import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:microblock_app/data/assets.dart';
import 'package:microblock_app/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<AppState> makeState() async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final registry = await loadBlockRegistry(rootBundle);
  final board = await loadBoard(rootBundle, 'arduino_uno');
  return AppState(registry: registry, board: board, prefs: prefs);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('adding a relay shows its mains/high-current safety warnings', () async {
    final s = await makeState();
    s.addBlock('relay');
    final safety = s.validation.warnings.where((d) => d.code == 'safety');
    expect(safety.length, 2);
    expect(s.validation.ok, isTrue);
  });

  test('servo generates Servo.h code and the simulator moves it', () async {
    final s = await makeState();
    s.addBlock('servo');
    expect(s.validation.ok, isTrue, reason: s.validation.diagnostics.join('\n'));
    expect(s.code, contains('#include <Servo.h>'));
    s.simReset();
    expect(s.sim, isNotNull, reason: s.simError);
    s.simRun(10);
    expect(s.sim!.servoAngle.values.single, 90.0);
  });

  test('PID block is added with its default parameters and validates', () async {
    final s = await makeState();
    s.addBlock('pid');
    expect(s.validation.ok, isTrue, reason: s.validation.diagnostics.join('\n'));
    expect(s.code, contains('float pid1_i = 0.0;'));
  });
}
