import 'dart:convert';
import 'dart:io';

import 'package:microblock_engine/microblock_engine.dart';
import 'package:test/test.dart';

BoardDef loadBoard(String id) =>
    BoardDef.fromJson(decodeObject(File('boards/$id.json').readAsStringSync()));

Project blinks(String board, List<int> pins) => Project.fromJson({
      'board': board,
      'lang': 'cpp',
      'nodes': [
        for (var i = 0; i < pins.length; i++)
          {'id': 'b$i', 'block': 'blink', 'params': {'pin': pins[i]}}
      ],
      'wires': <Map<String, dynamic>>[],
    });

Project pwms(String board, List<int> pins) => Project.fromJson({
      'board': board,
      'lang': 'cpp',
      'nodes': [
        for (var i = 0; i < pins.length; i++)
          {'id': 'p$i', 'block': 'pwm', 'params': {'pin': pins[i]}}
      ],
      'wires': <Map<String, dynamic>>[],
    });

void main() {
  final reg = BlockRegistry.fromDirectory(Directory('blocks'));
  final uno = loadBoard('arduino_uno');
  final nano = loadBoard('arduino_nano');
  final mega = loadBoard('arduino_mega');

  test('valid pins are kept when the board changes', () {
    final r = remapPins(blinks('arduino_uno', [13]), reg, mega);
    expect(r.changes, isEmpty);
    expect(r.unresolved, isEmpty);
    expect(r.project.boardId, 'arduino_mega');
    expect(r.project.nodes.single.params['pin'], 13);
  });

  test('a pin missing on the new board is moved to the first free pin of the same kind', () {
    final r = remapPins(blinks('arduino_mega', [44]), reg, nano);
    expect(r.changes.length, 1);
    expect(r.changes.single.from, 44);
    final newPin = r.project.nodes.single.params['pin'] as int;
    expect(nano.findPin(PinKind.digital, newPin), isNotNull);
    expect(validate(r.project, reg, nano).ok, true);
  });

  test('two blocks never share a physical pin after remapping', () {
    final r = remapPins(blinks('arduino_mega', [13, 13]), reg, mega);
    final p0 = r.project.nodes[0].params['pin'];
    final p1 = r.project.nodes[1].params['pin'];
    expect(p0, 13);
    expect(p1, isNot(13));
    expect(validate(r.project, reg, mega).ok, true);
  });

  test('PWM pins that are valid on the new board are kept', () {
    final r = remapPins(pwms('arduino_uno', [3, 5]), reg, nano);
    expect(r.changes, isEmpty);
    expect(r.project.nodes.map((n) => n.params['pin']).toList(), [3, 5]);
  });

  test('a PWM pin with no PWM pin left on the new board is reported as unresolved', () {
    // Nano PWM pins: 3, 5, 6, 9, 10, 11. Six blocks take them all; the seventh has nowhere to go.
    final r = remapPins(pwms('arduino_nano', [3, 5, 6, 9, 10, 11, 3]), reg, nano);
    expect(r.unresolved.map((u) => u.node), ['p6']);
    expect(validate(r.project, reg, nano).ok, false);
  });

  test('remapping to a board with a single pin reports the second block', () {
    final tiny = BoardDef.fromJson({
      ...(jsonDecode(File('boards/arduino_nano.json').readAsStringSync()) as Map<String, dynamic>),
      'id': 'tiny',
      'pins': [
        {'name': 'D13', 'code': 13, 'kinds': ['digital', 'pwm']}
      ],
    });
    final r = remapPins(blinks('arduino_uno', [2, 4]), reg, tiny);
    expect(r.changes.single.nodeId, 'b0');
    expect(r.unresolved.map((u) => u.node), ['b1']);
  });
}
