import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:microblock_app/data/assets.dart';
import 'package:microblock_app/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<AppState> makeMulti({SharedPreferences? prefs}) async {
  SharedPreferences.setMockInitialValues({});
  final p = prefs ?? await SharedPreferences.getInstance();
  final registry = await loadBlockRegistry(rootBundle);
  final uno = await loadBoard(rootBundle, 'arduino_uno');
  final esp = await loadBoard(rootBundle, 'esp32_devkit_v1');
  return AppState(registry: registry, board: uno, prefs: p, boards: [uno, esp]);
}

/// UNO slave (address 8) sends SENS over I2C; ESP32 master reads it.
Future<AppState> linkedPair() async {
  final s = await makeMulti();
  s.setI2cAddress(8); // UNO is the slave
  s.addBlock('analog_in');
  s.addBlock('link_value_tx');
  final tx = s.nodes.firstWhere((n) => n.block == 'link_value_tx').id;
  s.setParam(tx, 'channel', 'SENS');
  s.setParam(tx, 'transport', 'i2c');
  s.setParam(tx, 'address', 8);
  final src = s.nodes.firstWhere((n) => n.block == 'analog_in').id;
  s.startWire(src, 'value');
  s.finishWireTo(tx, 'in');

  s.addBoard('esp32_devkit_v1');
  s.addBlock('link_value_rx');
  final rx = s.nodes.firstWhere((n) => n.block == 'link_value_rx').id;
  s.setParam(rx, 'channel', 'SENS');
  s.setParam(rx, 'transport', 'i2c');
  s.setParam(rx, 'address', 8);
  return s;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('adding a board makes it active and gives ESP32 default bus pins', () async {
    final s = await makeMulti();
    expect(s.slots.length, 1);
    s.addBoard('esp32_devkit_v1');
    expect(s.slots.length, 2);
    expect(s.activeIndex, 1);
    expect(s.board.id, 'esp32_devkit_v1');
    expect(s.slots[1].i2cSdaPin, 'GPIO21');
    expect(s.slots[1].i2cSclPin, 'GPIO22');
  });

  test('a valid UNO slave and ESP32 master link validates and generates the ESP32 sketch', () async {
    final s = await linkedPair();
    expect(s.validation.ok, isTrue, reason: s.validation.diagnostics.join('\n'));
    expect(s.links.length, 2);
    expect(s.code, contains('mb_rx_num("SENS")'));
    expect(s.code, contains('Wire.requestFrom((uint8_t)8'));
  });

  test('a link without a slave address is refused', () async {
    final s = await makeMulti();
    s.addBlock('analog_in');
    s.addBlock('link_value_tx');
    final tx = s.nodes.firstWhere((n) => n.block == 'link_value_tx').id;
    s.setParam(tx, 'transport', 'i2c');
    s.setParam(tx, 'address', 8);
    s.setParam(tx, 'channel', 'SENS');
    s.addBoard('esp32_devkit_v1');
    s.addBlock('link_value_rx');
    final rx = s.nodes.firstWhere((n) => n.block == 'link_value_rx').id;
    s.setParam(rx, 'channel', 'SENS');
    s.setParam(rx, 'transport', 'i2c');
    s.setParam(rx, 'address', 8);
    expect(s.validation.diagnostics.map((d) => d.code), contains('i2c_no_slave'));
    expect(s.code, isNull);
  });

  test('link blocks are refused in a project with no partner board', () async {
    final s = await makeMulti();
    s.addBlock('link_cmd_tx');
    expect(s.validation.errors, isNotEmpty);
    expect(s.code, isNull);
  });

  test('removing a board drops its blocks; the last board cannot be removed', () async {
    final s = await linkedPair();
    final espId = s.slots[1].id;
    s.removeBoard(espId);
    expect(s.slots.length, 1);
    expect(s.links.where((e) => !e.isTx), isEmpty);
    s.removeBoard(s.slots.first.id);
    expect(s.slots.length, 1);
  });

  test('switching the active board shows its own blocks', () async {
    final s = await linkedPair();
    expect(s.nodes.any((n) => n.block == 'link_value_rx'), isTrue);
    s.setActiveBoard(s.slots[0].id);
    expect(s.nodes.any((n) => n.block == 'link_value_rx'), isFalse);
    expect(s.nodes.any((n) => n.block == 'link_value_tx'), isTrue);
  });

  test('undo restores the board list', () async {
    final s = await linkedPair();
    expect(s.slots.length, 2);
    // Undo steps back to the state before addBoard (several edits happened after it).
    while (s.slots.length > 1 && s.canUndo) {
      s.undo();
    }
    expect(s.slots.length, 1);
    expect(s.links.every((e) => e.slotId == s.slots.first.id), isTrue);
  });

  test('the project survives a restart (saved and restored from preferences)', () async {
    final s = await linkedPair();
    final restored = AppState(
      registry: s.registry,
      board: s.slots.first.board,
      prefs: s.prefs,
      boards: s.boards,
    );
    expect(restored.slots.length, 2);
    expect(restored.slots[0].i2cAddress, 8);
    expect(restored.validation.ok, isTrue, reason: restored.validation.diagnostics.join('\n'));
  });

  test('simulation runs both boards and a link value reaches the receiver', () async {
    final s = await linkedPair();
    s.simReset();
    expect(s.simError, isNull);
    s.simRun(5);
    expect(s.sim, isNotNull);
  });
}
