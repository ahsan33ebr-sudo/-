// Builds the ESP32 (I2C master) + Arduino UNO (I2C slave) two-way demo: two sketches plus README.
// Usage (from packages/engine): dart run tools/multiboard_demo.dart <output_dir>
import 'dart:io';

import 'package:microblock_engine/microblock_engine.dart';

Map<String, dynamic> nodeJ(String id, String block, [Map<String, dynamic>? params]) =>
    {'id': id, 'block': block, if (params != null) 'params': params};
Map<String, dynamic> wireJ(String fn, String fp, String tn, String tp) =>
    {'from': [fn, fp], 'to': [tn, tp]};

/// Two-way I2C link. ESP32 is the master (GPIO21/22). UNO is the slave at address 8.
/// SENS goes UNO -> ESP32 (master reads the slave). SPD goes ESP32 -> UNO (master writes).
List<BoardSlot> demoSlots(BlockRegistry reg, Map<String, BoardDef> boards) {
  final esp = Project.fromJson({
    'board': 'esp32_devkit_v1',
    'lang': 'cpp',
    'nodes': [
      nodeJ('rx_sens', 'link_value_rx', {'channel': 'SENS', 'transport': 'i2c', 'address': 8}),
      nodeJ('avg', 'moving_average', {'window': 8}),
      nodeJ('tx_spd', 'link_value_tx', {'channel': 'SPD', 'transport': 'i2c', 'address': 8, 'period_ms': 100}),
      nodeJ('run_txt', 'text_const', {'text': 'RUN'}),
      nodeJ('tx_cmd', 'link_cmd_tx', {'channel': 'CMD', 'transport': 'i2c', 'address': 8, 'period_ms': 200}),
    ],
    'wires': [
      wireJ('rx_sens', 'value', 'avg', 'in'),
      wireJ('avg', 'out', 'tx_spd', 'in'),
      wireJ('run_txt', 'value', 'tx_cmd', 'in'),
    ],
  });
  final uno = Project.fromJson({
    'board': 'arduino_uno',
    'lang': 'cpp',
    'nodes': [
      nodeJ('sens', 'analog_in', {'pin': 0}),
      nodeJ('tx_sens', 'link_value_tx', {'channel': 'SENS', 'transport': 'i2c', 'address': 8, 'period_ms': 100}),
      nodeJ('rx_spd', 'link_value_rx', {'channel': 'SPD', 'transport': 'i2c', 'address': 8}),
      nodeJ('motor', 'pwm', {'pin': 9}),
      nodeJ('rx_cmd', 'link_cmd_rx', {'channel': 'CMD', 'transport': 'i2c', 'address': 8}),
      nodeJ('is_run', 'text_equals', {'value': 'RUN'}),
      nodeJ('enable', 'digital_out', {'pin': 8}),
    ],
    'wires': [
      wireJ('sens', 'value', 'tx_sens', 'in'),
      wireJ('rx_spd', 'value', 'motor', 'duty'),
      wireJ('rx_cmd', 'value', 'is_run', 'a'),
      wireJ('is_run', 'out', 'enable', 'value'),
    ],
  });
  return [
    BoardSlot(
      id: 'esp32_master',
      board: boards['esp32_devkit_v1']!,
      project: esp,
      i2cSdaPin: 'GPIO21',
      i2cSclPin: 'GPIO22',
    ),
    BoardSlot(id: 'uno_slave', board: boards['arduino_uno']!, project: uno, i2cAddress: 8),
  ];
}

void main(List<String> args) {
  final outDir = Directory(args.isEmpty ? 'multiboard_demo' : args.first)..createSync(recursive: true);
  final reg = BlockRegistry.fromDirectory(Directory('blocks'));
  final boards = {
    for (final f in Directory('boards').listSync().whereType<File>().where((f) => f.path.endsWith('.json')))
      BoardDef.fromJson(decodeObject(f.readAsStringSync())).id: BoardDef.fromJson(decodeObject(f.readAsStringSync())),
  };
  final slots = demoSlots(reg, boards);
  final codes = generateMultiCode(slots, reg);
  for (final e in codes.entries) {
    File('${outDir.path}/${e.key}.ino').writeAsStringSync(e.value);
  }
  File('${outDir.path}/README.txt').writeAsStringSync(readme());
  stdout.writeln('wrote ${codes.length} sketches to ${outDir.path}');
}

String readme() => '''
MicroBlock - ESP32 + Arduino UNO multi-board demo (two-way I2C)
========================================================

Files
-----
esp32_master.ino  ESP32 (I2C master): reads SENS from the UNO, smooths it, writes SPD every 100 ms, and sends the command "RUN" every 200 ms.


Wiring (I2C, both boards)
-------------------------
  ESP32 GPIO21 (SDA) <-> UNO A4 (SDA)
  ESP32 GPIO22 (SCL) <-> UNO A5 (SCL)
  GND must be common.
  Level shift: ESP32 is 3.3 V, UNO is 5 V. I2C pull-ups must go to 3.3 V on the ESP32 side
  (use a level shifter for SDA and SCL).

Upload
------
Arduino IDE: put each .ino in a folder with the same name, then upload it to its board.
Board: ESP32 Dev Module / Arduino UNO.

Notes
-----
- Frames are text lines "CHANNEL|value". Channel names: A-Z and 0-9, up to 8 characters.
- I2C sends at most 28 bytes per transfer; the slave appends bytes to a line buffer.
- UART links are refused on UNO, Nano, Mega, ESP8266 and on ESP32 GPIO1/GPIO3 (USB serial pins).
- I2C pair rule: one master and one slave. The slave answers the master's reads (requestFrom) from an outgoing buffer.
- The master polls the slave every 50 ms, so values arrive with that delay plus the send period.
- Generated sketches include a small link runtime. Do not edit it by hand; change the blocks instead.
''';
