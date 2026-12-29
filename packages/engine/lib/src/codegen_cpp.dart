/// C++ (Arduino) code generator. Works from the IR only.
library;

import 'ir.dart';

String generateCpp(IRProgram ir) {
  final b = StringBuffer();
  b.writeln('// MicroBlock generated code. Do not edit by hand: change the blocks instead.');
  b.writeln('// Board: ${ir.board.nameEn}');
  b.writeln('// Blocks are marked with "@block <id>" so the code view can link back to them.');
  b.writeln();

  final includes = <String>{for (final n in ir.nodes) ...n.includes};
  for (final inc in includes) {
    b.writeln(inc);
  }
  if (includes.isNotEmpty) b.writeln();

  for (final n in ir.nodes) {
    if (n.declarations.isEmpty && n.state.isEmpty) continue;
    b.writeln('// @block ${n.node.id}');
    for (final d in n.declarations) {
      b.writeln(d);
    }
    for (final s in n.state) {
      b.writeln(s);
    }
  }
  if (ir.nodes.any((n) => n.declarations.isNotEmpty || n.state.isNotEmpty)) b.writeln();

  b.writeln('void setup() {');
  for (final n in ir.nodes) {
    if (n.setup.isEmpty) continue;
    b.writeln('  // @block ${n.node.id}');
    for (final s in n.setup) {
      for (final line in s.split('\n')) {
        b.writeln('  $line');
      }
    }
  }
  b.writeln('}');
  b.writeln();

  b.writeln('void loop() {');
  for (final n in ir.nodes) {
    if (n.loop.isEmpty) continue;
    b.writeln('  // @block ${n.node.id}');
    if (n.sampleMs != null) {
      b.writeln('  if ((unsigned long)(millis() - ${n.prefix}_t) >= ${n.sampleMs}UL) {');
      b.writeln('    ${n.prefix}_t = millis();');
      for (final s in n.loop) {
        for (final line in s.split('\n')) {
          b.writeln('    $line');
        }
      }
      b.writeln('  }');
    } else {
      for (final s in n.loop) {
        for (final line in s.split('\n')) {
          b.writeln('  $line');
        }
      }
    }
  }
  b.writeln('}');
  return b.toString();
}
