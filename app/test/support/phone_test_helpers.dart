import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:microblock_app/data/assets.dart';
import 'package:microblock_app/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Real app state with the bundled block registry and the Arduino Uno board.
Future<AppState> stateFor({bool fa = true}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final registry = await loadBlockRegistry(rootBundle);
  final board = await loadBoard(rootBundle, 'arduino_uno');
  final s = AppState(registry: registry, board: board, prefs: prefs);
  s.isFa = fa;
  return s;
}

/// Fixed-length pumps: a focused text field or an animation can keep
/// pumpAndSettle busy for minutes.
Future<void> settle(WidgetTester tester) =>
    tester.pump(const Duration(seconds: 1));

/// A phone: 400x800 logical pixels.
void phoneSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
}

/// analog -> gain(1) -> abs (twice) -> pwm, plus an unused LDR.
String reducibleJson() => jsonEncode({
  'board': 'arduino_uno',
  'lang': 'cpp',
  'nodes': [
    {
      'id': 'src',
      'block': 'analog_in',
      'params': {'pin': 0},
    },
    {
      'id': 'g1',
      'block': 'gain',
      'params': {'k': 1},
    },
    {'id': 'a1', 'block': 'abs'},
    {'id': 'a2', 'block': 'abs'},
    {
      'id': 'out1',
      'block': 'pwm',
      'params': {'pin': 9},
    },
    {
      'id': 'out2',
      'block': 'pwm',
      'params': {'pin': 10},
    },
    {
      'id': 'unused',
      'block': 'ldr',
      'params': {'pin': 1},
    },
  ],
  'wires': [
    {
      'from': ['src', 'value'],
      'to': ['g1', 'in'],
    },
    {
      'from': ['g1', 'out'],
      'to': ['a1', 'in'],
    },
    {
      'from': ['g1', 'out'],
      'to': ['a2', 'in'],
    },
    {
      'from': ['a1', 'out'],
      'to': ['out1', 'duty'],
    },
    {
      'from': ['a2', 'out'],
      'to': ['out2', 'duty'],
    },
  ],
});

/// One ready project for the examples menu.
List<ExampleProject> examplesFor() => [
  ExampleProject(
    file: 'blink_uno.json',
    nameFa: 'چشمک‌زن روی پایه ۱۳',
    nameEn: 'Blink on pin 13',
    json: jsonEncode({
      'board': 'arduino_uno',
      'lang': 'cpp',
      'nodes': [
        {
          'id': 'blink1',
          'block': 'blink',
          'params': {'pin': 13, 'frequency': 1, 'duty': 50},
        },
      ],
      'wires': [],
    }),
  ),
];
