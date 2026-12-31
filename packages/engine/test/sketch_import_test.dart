import 'dart:convert';
import 'dart:io';

import 'package:microblock_engine/microblock_engine.dart';
import 'package:test/test.dart';

// Sketch import: Arduino C++ -> blocks. Run: dart run test/sketch_import_test.dart

BlockRegistry loadReg() => BlockRegistry.fromDirectory(Directory('blocks'));
BoardDef loadUno() =>
    BoardDef.fromJson(jsonDecode(File('boards/arduino_uno.json').readAsStringSync()) as Map<String, dynamic>);

void main() {
  final reg = loadReg();
  final uno = loadUno();

  SketchImportResult imp(String src) => importArduinoSketch(src, reg, uno);

  test('pinMode + digitalWrite(HIGH) becomes a Digital Out block with the value set', () {
    final r = imp('''
void setup() { pinMode(13, OUTPUT); }
void loop() { digitalWrite(13, HIGH); }
''');
    expect(r.project.nodes.map((n) => n.block), ['digital_out']);
    expect(r.project.nodes.single.params['pin'], 13);
    expect(r.project.nodes.single.params['value'], true);
    expect(r.skipped, isEmpty);
    expect(r.isValid, isTrue, reason: r.problems.join('\n'));
  });

  test('a blink with two different values is reported, not silently merged', () {
    final r = imp('''
void setup() { pinMode(13, OUTPUT); }
void loop() {
  digitalWrite(13, HIGH);
  delay(500);
  digitalWrite(13, LOW);
  delay(500);
}
''');
    expect(r.project.nodes.length, 1);
    expect(r.skipped.where((s) => s.text.startsWith('digitalWrite(13, LOW)')), isNotEmpty);
    expect(r.skipped.any((s) => s.reason.contains('delay()')), isTrue);
  });

  test('digitalRead keeps the pull-up from pinMode INPUT_PULLUP', () {
    final r = imp('''
void setup() { pinMode(2, INPUT_PULLUP); }
void loop() { int b = digitalRead(2); }
''');
    final n = r.project.nodes.single;
    expect(n.block, 'digital_in');
    expect(n.params['pin'], 2);
    expect(n.params['pull'], 'up');
  });

  test('analogRead(A0) becomes an Analog In on pin 0; analogWrite with a constant becomes PWM', () {
    final r = imp('''
void setup() { pinMode(9, OUTPUT); }
void loop() {
  int v = analogRead(A0);
  analogWrite(9, 255);
}
''');
    final byBlock = {for (final n in r.project.nodes) n.block: n};
    expect(byBlock['analog_in']!.params['pin'], 0);
    expect(byBlock['pwm']!.params['pin'], 9);
    expect((byBlock['pwm']!.params['duty_default'] as num).toDouble(), closeTo(100, 1e-9));
    expect(r.isValid, isTrue, reason: r.problems.join('\n'));
  });

  test('if, Serial and variable expressions are listed with their line numbers', () {
    final r = imp('''void setup() {
  pinMode(13, OUTPUT);
  Serial.begin(9600);
}
void loop() {
  int x = analogRead(A1);
  if (x > 500) {
    digitalWrite(13, HIGH);
  }
  digitalWrite(13, x > 100);
}
''');
    expect(r.skipped.any((s) => s.reason.contains('Serial') && s.line == 3), isTrue);
    expect(r.skipped.any((s) => s.reason.contains('control flow') && s.line == 7), isTrue,
        reason: r.skipped.map((s) => '${s.line}: ${s.text} -> ${s.reason}').join('\n'));
    expect(r.skipped.any((s) => s.text.startsWith('digitalWrite(13, x > 100)')), isTrue);
  });

  test('commented-out code is ignored, not reported', () {
    final r = imp('''
// digitalWrite(5, HIGH);
/* digitalWrite(6, HIGH); */
void setup() { pinMode(13, OUTPUT); }
void loop() { digitalWrite(13, HIGH); }
''');
    expect(r.project.nodes.map((n) => n.params['pin']), [13]);
    expect(r.skipped, isEmpty);
  });

  test('the imported project generates C++ with the same pins', () {
    final r = imp('''
void setup() { pinMode(2, INPUT_PULLUP); pinMode(13, OUTPUT); }
void loop() { int b = digitalRead(2); digitalWrite(13, HIGH); }
''');
    final cpp = generateCpp(buildIR(r.project, reg, uno));
    expect(cpp, contains('digitalWrite(13'));
    expect(cpp, contains('INPUT_PULLUP'));
  });
}
