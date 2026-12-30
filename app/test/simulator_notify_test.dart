import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:microblock_app/data/assets.dart';
import 'package:microblock_app/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

    test('simulator steps notify only the simulator listener, not app-wide listeners', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final registry = await loadBlockRegistry(rootBundle);
    final board = await loadBoard(rootBundle, 'arduino_uno');
    final s = AppState(registry: registry, board: board, prefs: prefs);
    s.addBlock('constant');
    s.simReset();

    var appRebuilds = 0;
    var simTicks = 0;
    s.addListener(() => appRebuilds++);
    s.simTick.addListener(() => simTicks++);
    for (var i = 0; i < 5; i++) {
      s.simRun(100);
    }
    expect(appRebuilds, 0, reason: 'simRun must not rebuild the whole app');
    expect(simTicks, 5);
  }, timeout: const Timeout(Duration(seconds: 60)));
}

