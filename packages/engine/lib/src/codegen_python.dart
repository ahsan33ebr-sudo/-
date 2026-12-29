/// Python 3 code generator for single-board computers (Raspberry Pi, via RPi.GPIO).
/// Works from the IR only, like codegen_cpp.dart. Blocks without a Python template
/// are rejected earlier, in buildIR.
library;

import 'ir.dart';

final RegExp _assignName = RegExp(r'^([A-Za-z_][A-Za-z0-9_]*)\s*=(?!=)');

String generatePython(IRProgram ir) {
  final b = StringBuffer();
  b.writeln('# MicroBlock generated code. Do not edit by hand: change the blocks instead.');
  b.writeln('# Board: ${ir.board.nameEn}');
  b.writeln('# Blocks are marked with "@block <id>" so the code view can link back to them.');
  b.writeln('# Runs with Python 3 on the board.');
  b.writeln();

  final includes = <String>{for (final n in ir.nodes) ...n.includes};
  final usesGpio = includes.any((i) => i.contains('RPi.GPIO'));
  b.writeln('import math');
  b.writeln('import time');
  for (final inc in includes) {
    b.writeln(inc);
  }
  b.writeln();
  b.writeln('def _ms():');
  b.writeln('    return int(time.monotonic() * 1000)');
  b.writeln();

  // Module-level state. Functions that assign it need a global statement.
  final globals = <String>{};
  final stateLines = <String>[];
  for (final n in ir.nodes) {
    if (n.declarations.isEmpty && n.state.isEmpty) continue;
    b.writeln('# @block ${n.node.id}');
    for (final d in n.declarations) {
      b.writeln(d);
      final m = _assignName.firstMatch(d);
      if (m != null) globals.add(m.group(1)!);
    }
    for (final s in n.state) {
      b.writeln(s);
      for (final line in s.split('\n')) {
        final m = _assignName.firstMatch(line);
        if (m != null) globals.add(m.group(1)!);
      }
      stateLines.add(s);
    }
  }
  if (ir.nodes.any((n) => n.declarations.isNotEmpty || n.state.isNotEmpty)) b.writeln();

  final globalLine = globals.isEmpty ? null : '    global ${(globals.toList()..sort()).join(', ')}';

  // setup()
  b.writeln('def setup():');
  if (globalLine != null) b.writeln(globalLine);
  if (usesGpio) b.writeln('    GPIO.setmode(GPIO.BCM)');
  var setupCount = usesGpio ? 1 : 0;
  for (final n in ir.nodes) {
    if (n.setup.isEmpty) continue;
    b.writeln('    # @block ${n.node.id}');
    setupCount++;
    for (final s in n.setup) {
      for (final line in s.split('\n')) {
        b.writeln('    $line');
      }
    }
  }
  if (setupCount == 0) b.writeln('    pass');
  b.writeln();

  // loop()
  b.writeln('def loop():');
  if (globalLine != null) b.writeln(globalLine);
  var loopCount = 0;
  for (final n in ir.nodes) {
    if (n.loop.isEmpty) continue;
    loopCount++;
    b.writeln('    # @block ${n.node.id}');
    if (n.sampleMs != null) {
      b.writeln('    if (_ms() - ${n.prefix}_t) >= ${n.sampleMs}:');
      b.writeln('        ${n.prefix}_t = _ms()');
      for (final s in n.loop) {
        for (final line in s.split('\n')) {
          b.writeln('        $line');
        }
      }
    } else {
      for (final s in n.loop) {
        for (final line in s.split('\n')) {
          b.writeln('    $line');
        }
      }
    }
  }
  if (loopCount == 0 && globalLine == null) b.writeln('    pass');
  b.writeln();

  // Entry point. Stops cleanly on Ctrl+C and releases the GPIO pins.
  b.writeln("if __name__ == '__main__':");
  b.writeln('    try:');
  b.writeln('        setup()');
  b.writeln('        while True:');
  b.writeln('            loop()');
  b.writeln('            time.sleep(0.001)');
  b.writeln('    except KeyboardInterrupt:');
  b.writeln('        pass');
  b.writeln('    finally:');
  if (usesGpio) {
    b.writeln('        GPIO.cleanup()');
  } else {
    b.writeln('        pass');
  }
  return b.toString();
}
