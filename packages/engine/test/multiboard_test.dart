import 'dart:io';

import 'package:microblock_engine/microblock_engine.dart';
import 'package:test/test.dart';

import '../tools/multiboard_demo.dart' show demoSlots, nodeJ, wireJ;

void main() {
  final reg = BlockRegistry.fromDirectory(Directory('blocks'));
  final boards = {
    for (final f in Directory('boards').listSync().whereType<File>().where((f) => f.path.endsWith('.json')))
      BoardDef.fromJson(decodeObject(f.readAsStringSync())).id: BoardDef.fromJson(decodeObject(f.readAsStringSync())),
  };

  List<String> codes(List<Diagnostic> d) => [for (final x in d) x.code];

  group('multi-board validation', () {
    test('demo project is valid and produces two sketches', () {
      final slots = demoSlots(reg, boards);
      final errs = validateMulti(slots, reg).where((d) => d.severity == Severity.error);
      expect(errs, isEmpty);
      final out = generateMultiCode(slots, reg);
      expect(out.keys, containsAll(['esp32_master', 'uno_slave']));
      expect(out['esp32_master'], contains('mb_tx_i2c("SPD"'));
      expect(out['esp32_master'], contains('mb_tx_i2c("CMD", run_txt_value, 8)'));
      expect(out['esp32_master'], contains('mb_rx_num("SENS")'));
      expect(out['esp32_master'], contains('Wire.requestFrom((uint8_t)8'));
      expect(out['esp32_master'], contains('Wire.begin(MB_I2C_SDA, MB_I2C_SCL);'));
      expect(out['esp32_master'], contains('void setup() {\n  mb_begin();'));
      expect(out['uno_slave'], contains('mb_tx_i2c("SENS"'));
      expect(out['uno_slave'], contains('mb_rx_num("SPD")'));
      expect(out['uno_slave'], contains('mb_rx_str("CMD")'));
      expect(out['uno_slave'], contains('is_run_out = (String(rx_cmd_value) == String("RUN"));'));
      expect(out['uno_slave'], contains('Wire.begin(8);'));
      expect(out['uno_slave'], contains('Wire.onReceive(mb_on_i2c);'));
      expect(out['uno_slave'], contains('Wire.onRequest(mb_on_req);'));
      expect(out['uno_slave'], contains('mb_poll();'));
    });

    test('channel without receiver is refused', () {
      final slots = demoSlots(reg, boards);
      final uno = slots[1].project;
      final cut = Project.fromJson({
        'board': 'arduino_uno',
        'lang': 'cpp',
        'nodes': [for (final n in uno.nodes) if (n.id != 'rx_spd') n.toJson()],
        'wires': [for (final w in uno.wires) if (w.toNode != 'motor') w.toJson()],
      });
      final bad = [slots[0], BoardSlot(id: 'uno_control', board: boards['arduino_uno']!, project: cut, i2cAddress: 8)];
      expect(codes(validateMulti(bad, reg)), contains('channel_no_receiver'));
      expect(codes(validateMulti([bad[0]], reg)), contains('channel_no_receiver'));
    });

    test('sender and receiver on the same board is refused', () {
      final p = Project.fromJson({
        'board': 'esp32_devkit_v1',
        'lang': 'cpp',
        'nodes': [
          nodeJ('c', 'constant', {'value': 1}),
          nodeJ('tx', 'link_value_tx', {'channel': 'X', 'transport': 'uart'}),
          nodeJ('rx', 'link_value_rx', {'channel': 'X', 'transport': 'uart'}),
        ],
        'wires': [wireJ('c', 'value', 'tx', 'in')],
      });
      final s = BoardSlot(id: 'a', board: boards['esp32_devkit_v1']!, project: p, uartRxPin: 'GPIO25', uartTxPin: 'GPIO4');
      expect(codes(validateMulti([s], reg)), contains('channel_same_board'));
    });

    test('mismatched transports on one channel are refused', () {
      final slots = demoSlots(reg, boards);
      final uno = slots[1].project;
      final changed = Project.fromJson({
        'board': 'arduino_uno',
        'lang': 'cpp',
        'nodes': [
          for (final n in uno.nodes)
            n.id == 'rx_spd' ? nodeJ('rx_spd', 'link_value_rx', {'channel': 'SPD', 'transport': 'uart'}) : n.toJson(),
        ],
        'wires': [for (final w in uno.wires) w.toJson()],
      });
      final bad = [slots[0], BoardSlot(id: 'uno_control', board: boards['arduino_uno']!, project: changed, i2cAddress: 8)];
      expect(codes(validateMulti(bad, reg)), contains('channel_transport'));
    });

    test('ESP32 pins must be set once per board', () {
      final slots = demoSlots(reg, boards);
      final noPins = BoardSlot(id: 'esp32_analysis', board: boards['esp32_devkit_v1']!, project: slots[0].project);
      expect(codes(validateMulti([noPins, slots[1]], reg)), contains('pins_unset'));
    });

    test('UART on UNO is refused (shared with USB)', () {
      final p = Project.fromJson({
        'board': 'arduino_uno',
        'lang': 'cpp',
        'nodes': [nodeJ('rx', 'link_value_rx', {'channel': 'SPD', 'transport': 'uart'})],
        'wires': [],
      });
      expect(codes(validateMulti([BoardSlot(id: 'u', board: boards['arduino_uno']!, project: p)], reg)),
          contains('uart_usb_shared'));
    });

    test('NodeMCU with UNO over UART is refused', () {
      final tx = Project.fromJson({
        'board': 'esp8266_nodemcu',
        'lang': 'cpp',
        'nodes': [
          nodeJ('c', 'constant', {'value': 1}),
          nodeJ('tx', 'link_value_tx', {'channel': 'NM', 'transport': 'uart'}),
        ],
        'wires': [wireJ('c', 'value', 'tx', 'in')],
      });
      final rx = Project.fromJson({
        'board': 'arduino_uno',
        'lang': 'cpp',
        'nodes': [nodeJ('rx', 'link_value_rx', {'channel': 'NM', 'transport': 'uart'})],
        'wires': [],
      });
      final slots = [
        BoardSlot(id: 'nodemcu', board: boards['esp8266_nodemcu']!, project: tx),
        BoardSlot(id: 'uno', board: boards['arduino_uno']!, project: rx),
      ];
      expect(codes(validateMulti(slots, reg)), contains('uart_usb_shared'));
    });

    test('ESP32 GPIO1/GPIO3 are refused as UART pins', () {
      final p = Project.fromJson({
        'board': 'esp32_devkit_v1',
        'lang': 'cpp',
        'nodes': [nodeJ('rx', 'link_value_rx', {'channel': 'X', 'transport': 'uart'})],
        'wires': [],
      });
      final s = BoardSlot(id: 'e', board: boards['esp32_devkit_v1']!, project: p, uartRxPin: 'GPIO1', uartTxPin: 'GPIO4');
      expect(codes(validateMulti([s], reg)), contains('uart_usb_pin'));
    });
  });

  group('single-board refusal', () {
    test('a link block in a single-board project is refused', () {
      final p = Project.fromJson({
        'board': 'arduino_uno',
        'lang': 'cpp',
        'nodes': [nodeJ('c', 'constant', {'value': 1}), nodeJ('tx', 'link_value_tx', {'channel': 'X', 'transport': 'i2c', 'address': 8})],
        'wires': [wireJ('c', 'value', 'tx', 'in')],
      });
      final r = validate(p, reg, boards['arduino_uno']!);
      expect(codes(r.diagnostics), contains('link_needs_multiboard'));
      expect(r.ok, isFalse);
    });
  });

  group('multi-board simulation', () {
    test('a value sent by one board arrives at the other', () {
      final tx = Project.fromJson({
        'board': 'esp32_devkit_v1',
        'lang': 'cpp',
        'nodes': [
          nodeJ('c', 'constant', {'value': 42}),
          nodeJ('tx', 'link_value_tx', {'channel': 'SENS', 'transport': 'i2c', 'address': 8}),
        ],
        'wires': [wireJ('c', 'value', 'tx', 'in')],
      });
      final rx = Project.fromJson({
        'board': 'arduino_uno',
        'lang': 'cpp',
        'nodes': [nodeJ('rx', 'link_value_rx', {'channel': 'SENS', 'transport': 'i2c', 'address': 8})],
        'wires': [],
      });
      final slots = [
        BoardSlot(id: 'esp', board: boards['esp32_devkit_v1']!, project: tx, i2cSdaPin: 'GPIO21', i2cSclPin: 'GPIO22'),
        BoardSlot(id: 'uno', board: boards['arduino_uno']!, project: rx, i2cAddress: 8),
      ];
      expect(validateMulti(slots, reg).where((d) => d.severity == Severity.error), isEmpty);
      final sim = MultiSimulator.create(slots, reg);
      for (var i = 0; i < 3; i++) {
        sim.step(1);
      }
      expect(sim.sims['uno']!.outputs['rx']!['value'], 42);
    });

    test('a value sent by the slave arrives at the master (two-way)', () {
      final tx = Project.fromJson({
        'board': 'arduino_uno',
        'lang': 'cpp',
        'nodes': [
          nodeJ('c', 'constant', {'value': 7}),
          nodeJ('tx', 'link_value_tx', {'channel': 'SENS', 'transport': 'i2c', 'address': 8}),
        ],
        'wires': [wireJ('c', 'value', 'tx', 'in')],
      });
      final rx = Project.fromJson({
        'board': 'esp32_devkit_v1',
        'lang': 'cpp',
        'nodes': [nodeJ('rx', 'link_value_rx', {'channel': 'SENS', 'transport': 'i2c', 'address': 8})],
        'wires': [],
      });
      final slots = [
        BoardSlot(id: 'uno', board: boards['arduino_uno']!, project: tx, i2cAddress: 8),
        BoardSlot(id: 'esp', board: boards['esp32_devkit_v1']!, project: rx, i2cSdaPin: 'GPIO21', i2cSclPin: 'GPIO22'),
      ];
      expect(validateMulti(slots, reg).where((d) => d.severity == Severity.error), isEmpty);
      final sim = MultiSimulator.create(slots, reg);
      for (var i = 0; i < 3; i++) {
        sim.step(1); // delivery is one step behind the sender
      }
      expect(sim.sims['esp']!.outputs['rx']!['value'], 7);
    });

    test('I2C pair needs exactly one slave', () {
      Project tx() => Project.fromJson({
            'board': 'arduino_uno',
            'lang': 'cpp',
            'nodes': [
              nodeJ('c', 'constant', {'value': 1}),
              nodeJ('tx', 'link_value_tx', {'channel': 'A', 'transport': 'i2c', 'address': 8}),
            ],
            'wires': [wireJ('c', 'value', 'tx', 'in')],
          });
      Project rx() => Project.fromJson({
            'board': 'esp32_devkit_v1',
            'lang': 'cpp',
            'nodes': [nodeJ('rx', 'link_value_rx', {'channel': 'A', 'transport': 'i2c', 'address': 8})],
            'wires': [],
          });
      final noSlave = [
        BoardSlot(id: 'uno', board: boards['arduino_uno']!, project: tx()),
        BoardSlot(id: 'esp', board: boards['esp32_devkit_v1']!, project: rx(), i2cSdaPin: 'GPIO21', i2cSclPin: 'GPIO22'),
      ];
      expect(codes(validateMulti(noSlave, reg)), contains('i2c_no_slave'));

      final twoSlaves = [
        BoardSlot(id: 'uno', board: boards['arduino_uno']!, project: tx(), i2cAddress: 8),
        BoardSlot(id: 'esp', board: boards['esp32_devkit_v1']!, project: rx(), i2cSdaPin: 'GPIO21', i2cSclPin: 'GPIO22', i2cAddress: 9),
      ];
      expect(codes(validateMulti(twoSlaves, reg)), contains('i2c_two_slaves'));

      final wrongAddr = [
        BoardSlot(id: 'uno', board: boards['arduino_uno']!, project: tx(), i2cAddress: 9),
        BoardSlot(id: 'esp', board: boards['esp32_devkit_v1']!, project: rx(), i2cSdaPin: 'GPIO21', i2cSclPin: 'GPIO22'),
      ];
      expect(codes(validateMulti(wrongAddr, reg)), contains('i2c_address_mismatch'));
    });
  });
}
