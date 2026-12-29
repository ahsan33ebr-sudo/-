import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:microblock_app/data/assets.dart';
import 'package:microblock_app/state/app_state.dart';
import 'package:microblock_app/ui/simulator_view.dart';
import 'package:microblock_engine/microblock_engine.dart';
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

  test('simRun advances the simulator and records the blink scope', () async {
    final s = await makeState();
    s.addBlock('blink');
    s.simReset();
    expect(s.sim, isNotNull, reason: s.simError);
    s.simRun(1000);
    expect(s.sim!.timeMs, 1000);
    expect(s.sim!.scope.keys, contains('blink1.state'));
  });

  test('a project change discards the old simulator', () async {
    final s = await makeState();
    s.simReset();
    s.addBlock('digital_out');
    expect(s.sim, isNull);
    s.simRun(10);
    expect(s.sim, isNotNull);
    expect(s.sim!.timeMs, 10);
  });

  test('virtual digital input drives the virtual LED through a wire', () async {
    final s = await makeState();
    s.addBlock('digital_in');
    s.addBlock('digital_out');
    final din = s.nodes.firstWhere((n) => n.block == 'digital_in').id;
    final dout = s.nodes.firstWhere((n) => n.block == 'digital_out').id;
    s.startWire(din, 'value');
    s.finishWireTo(dout, 'value');
    s.simSetDigital(2, true);
    s.simReset();
    s.simRun(1);
    expect(s.sim!.pinLevels[13], isTrue);
  });

  test('invalid project reports the error instead of crashing', () async {
    final s = await makeState();
    s.addBlock('math');
    s.addBlock('math');
    final a = s.nodes[0].id, b = s.nodes[1].id;
    s.startWire(a, 'out');
    s.finishWireTo(b, 'a');
    s.startWire(b, 'out');
    s.finishWireTo(a, 'a');
    s.simReset();
    expect(s.sim, isNull);
    expect(s.simError, isNotNull);
  });

  testWidgets('simulator panel renders with a running simulation', (tester) async {
    tester.view.physicalSize = const Size(1200, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final s = (await tester.runAsync(() => makeState()))!;
    s.addBlock('blink');
    s.simReset();
    s.simRun(1200);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SimulatorView(state: s))));
    await tester.pump();
    expect(find.textContaining('blink1.state'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
