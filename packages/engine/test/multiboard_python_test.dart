import 'dart:io';

import 'package:microblock_engine/microblock_engine.dart';
import 'package:test/test.dart';

import '../tools/multiboard_demo.dart' show demoSlots, nodeJ, wireJ;

/// Runs the generated program against fake smbus2/pyserial (test/python_link_harness.py).
ProcessResult runHarness(String mode, String code) {
  final dir = Directory.systemTemp.createTempSync('mb_py_');
  final file = File('${dir.path}/pi_$mode.py')..writeAsStringSync(code);
  final r = Process.runSync('python3', ['test/python_link_harness.py', mode, file.path]);
  dir.deleteSync(recursive: true);
  return r;
}

void main() {
  final reg = BlockRegistry.fromDirectory(Directory('blocks'));
  final boards = {
    for (final f in Directory('boards').listSync().whereType<File>().where((f) => f.path.endsWith('.json')))
      BoardDef.fromJson(decodeObject(f.readAsStringSync())).id: BoardDef.fromJson(decodeObject(f.readAsStringSync())),
  };

  /// Raspberry Pi master: sends SPD and CMD to the UNO at address 8, receives SENS.
  Project piProject(String transport) => Project.fromJson({
        'board': 'rpi4',
        'lang': 'python',
        'nodes': [
          nodeJ('src', 'constant', {'value': 42}),
          nodeJ('tx_spd', 'link_value_tx', {'channel': 'SPD', 'transport': transport, 'address': 8, 'period_ms': 100}),
          nodeJ('run_txt', 'text_const', {'text': 'RUN'}),
          nodeJ('tx_cmd', 'link_cmd_tx', {'channel': 'CMD', 'transport': transport, 'address': 8, 'period_ms': 200}),
          nodeJ('rx_sens', 'link_value_rx', {'channel': 'SENS', 'transport': transport, 'address': 8}),
        ],
        'wires': [wireJ('src', 'value', 'tx_spd', 'in'), wireJ('run_txt', 'value', 'tx_cmd', 'in')],
      });

  List<String> codes(List<Diagnostic> d) => [for (final x in d) x.code];

  group('Raspberry Pi in a multi-board project', () {
    test('Pi master + UNO slave validates and generates Python', () {
      final unoSlot = demoSlots(reg, boards)[1];
      final pi = BoardSlot(id: 'pi', board: boards['rpi4']!, project: piProject('i2c'));
      final slots = [pi, unoSlot];
      final errs = validateMulti(slots, reg).where((d) => d.severity == Severity.error);
      expect(errs, isEmpty, reason: errs.map((d) => d.messageEn).join('\n'));

      final out = generateMultiCode(slots, reg);
      final code = out['pi']!;
      expect(code, contains('from smbus2 import SMBus, i2c_msg'));
      expect(code, contains('mb_tx_i2c("SPD"'));
      expect(code, contains('mb_tx_i2c("CMD"'));
      expect(code, contains('_mb_poll_i2c'));
      expect(code, contains('i2c_msg.read(8, 32)'));
      final setupBody = code.substring(code.indexOf('def setup():'), code.indexOf('def loop():'));
      expect(setupBody, contains('mb_begin()'));
      final loopBody = code.substring(code.indexOf('def loop():'));
      expect(loopBody, contains('mb_poll()'));
      expect(code, isNot(contains('mb_tx_uart')));
      expect(out['uno_slave'], contains('mb_rx_num("SPD")')); // the UNO side is unchanged
    });

    test('a Pi cannot be an I2C slave', () {
      final pi = BoardSlot(id: 'pi', board: boards['rpi4']!, project: piProject('i2c'), i2cAddress: 9);
      expect(codes(validateMulti([pi], reg)), contains('sbc_i2c_slave'));
    });

    test('I2C program runs: sends SPD/CMD and reads SENS, padding ignored', () {
      final pi = BoardSlot(id: 'pi', board: boards['rpi4']!, project: piProject('i2c'));
      final r = runHarness('i2c', generateBoardCode(pi, reg));
      expect(r.exitCode, 0, reason: '${r.stdout}\n${r.stderr}');
    });

    test('UART program runs on /dev/serial0: sends frames and reads SENS', () {
      final pi = BoardSlot(id: 'pi', board: boards['rpi4']!, project: piProject('uart'));
      final code = generateBoardCode(pi, reg);
      expect(code, contains('serial.Serial("/dev/serial0", 115200, timeout=0)'));
      expect(code, contains('mb_tx_uart("SPD"'));
      final r = runHarness('uart', code);
      expect(r.exitCode, 0, reason: '${r.stdout}\n${r.stderr}');
    });

    test('with no slave on the bus the program keeps running', () {
      final pi = BoardSlot(id: 'pi', board: boards['rpi4']!, project: piProject('i2c'));
      final r = runHarness('noslave', generateBoardCode(pi, reg));
      expect(r.exitCode, 0, reason: '${r.stdout}\n${r.stderr}');
    });
  });
}
