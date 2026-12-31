import 'board.dart';
import 'graph.dart';
import 'model.dart';
import 'registry.dart';
import 'validator.dart';

/// One statement of the sketch that was NOT turned into a block.
class SketchSkip {
  const SketchSkip({required this.line, required this.text, required this.reason});
  final int line; // 1-based line in the original sketch
  final String text;
  final String reason;
}

/// Result of importing an Arduino sketch (C/C++ `setup()` and `loop()`).
class SketchImportResult {
  SketchImportResult({required this.project, required this.converted, required this.skipped, required this.problems});

  /// The block structure. Validate it before use: [problems] lists validator errors.
  final Project project;

  /// Human-readable list of statements that became blocks.
  final List<String> converted;

  /// Statements that were not converted, with the reason.
  final List<SketchSkip> skipped;

  /// Validator errors of the imported project (empty when it is valid).
  final List<String> problems;

  bool get isValid => problems.isEmpty;
}

/// Imports the subset of an Arduino sketch that maps onto MicroBlock blocks:
///
/// * `pinMode(p, OUTPUT | INPUT | INPUT_PULLUP)` in `setup()` sets the pin mode.
/// * `digitalWrite(p, HIGH | LOW | true | false | 0 | 1)` -> Digital Out block.
/// * `analogWrite(p, n)` with a constant `n` (0..255) -> PWM block (duty = n / 255 %).
/// * `x = digitalRead(p);` -> Digital In block (the variable is not wired).
/// * `x = analogRead(A0 | n);` -> Analog In block (the variable is not wired).
///
/// Everything else (delays, `if`, loops, arithmetic, Serial, variables used in
/// expressions) is NOT converted. Each such statement is listed in [SketchImportResult.skipped]
/// with its line number, so nothing is dropped silently. Blocks run on their own
/// sample times, so the order of statements in `loop()` is not kept.
SketchImportResult importArduinoSketch(String source, BlockRegistry reg, BoardDef board) {
  final code = _stripComments(source);
  final setupBody = _functionBody(code, 'setup');
  final loopBody = _functionBody(code, 'loop');
  final converted = <String>[];
  final skipped = <SketchSkip>[];

  final modes = <int, String>{};
  if (setupBody != null) {
    for (final st in _statements(code, setupBody)) {
      final m = _pinModeRe.firstMatch(st.text);
      if (m != null) {
        final pin = _digitalPin(m.group(1)!, board);
        if (pin != null) {
          modes[pin] = m.group(2)!;
          converted.add('pinMode(${m.group(1)}, ${m.group(2)})');
          continue;
        }
      }
      skipped.add(SketchSkip(line: st.line, text: st.text, reason: _setupReason(st.text)));
    }
  }

  final nodes = <Node>[];
  final ids = <String>{};
  String add(String base, String blockId, Map<String, dynamic> params) {
    var id = base;
    var k = 2;
    while (!ids.add(id)) {
      id = '$base$k';
      k++;
    }
    nodes.add(Node(id: id, block: blockId, params: params));
    return id;
  }

  final outNodes = <int, Node>{};
  final inNodes = <int, Node>{};
  final anaNodes = <int, Node>{};
  final pwmNodes = <int, Node>{};

  if (loopBody != null) {
    for (final st in _statements(code, loopBody)) {
      final text = st.text;
      final dw = _digitalWriteRe.firstMatch(text);
      if (dw != null) {
        final pin = _digitalPin(dw.group(1)!, board);
        final value = _boolLiteral(dw.group(2)!);
        if (pin == null || value == null) {
          final reason = value == null
              ? 'digitalWrite: the value comes from a variable or expression, so it is not converted'
              : 'digitalWrite: unknown pin';
          skipped.add(SketchSkip(line: st.line, text: text, reason: reason));
          continue;
        }
        if (outNodes.containsKey(pin)) {
          final prev = outNodes[pin]!;
          if ((prev.params['value'] ?? false) != value) {
            skipped.add(SketchSkip(
                line: st.line, text: text, reason: 'pin $pin is written with different values; only one value is kept'));
          } else {
            converted.add('digitalWrite(${dw.group(1)}, ${dw.group(2)}) (same pin, merged)');
          }
          continue;
        }
        final id = add('out$pin', 'digital_out', {'pin': pin, 'value': value});
        outNodes[pin] = nodes.firstWhere((n) => n.id == id);
        converted.add('digitalWrite(${dw.group(1)}, ${dw.group(2)}) -> Digital Out pin $pin');
        continue;
      }
      final aw = _analogWriteRe.firstMatch(text);
      if (aw != null) {
        final pin = _digitalPin(aw.group(1)!, board);
        final v = int.tryParse(aw.group(2)!);
        if (pin == null || v == null || v < 0 || v > 255) {
          skipped.add(SketchSkip(line: st.line, text: text, reason: 'analogWrite: only constant values 0..255 are converted'));
          continue;
        }
        if (!pwmNodes.containsKey(pin)) {
          final id = add('pwm$pin', 'pwm', {'pin': pin, 'duty_default': v * 100 / 255});
          pwmNodes[pin] = nodes.firstWhere((n) => n.id == id);
        }
        converted.add('analogWrite(${aw.group(1)}, ${aw.group(2)}) -> PWM pin $pin');
        continue;
      }
      final dr = _digitalReadRe.firstMatch(text);
      if (dr != null) {
        final pin = _digitalPin(dr.group(2)!, board);
        if (pin == null) {
          skipped.add(SketchSkip(line: st.line, text: text, reason: 'digitalRead: unknown pin'));
          continue;
        }
        if (!inNodes.containsKey(pin)) {
          final pull = modes[pin] == 'INPUT_PULLUP' ? 'up' : 'none';
          final id = add('in$pin', 'digital_in', {'pin': pin, 'pull': pull});
          inNodes[pin] = nodes.firstWhere((n) => n.id == id);
        }
        converted.add('${dr.group(1)} = digitalRead(${dr.group(2)}) -> Digital In pin $pin');
        continue;
      }
      final ar = _analogReadRe.firstMatch(text);
      if (ar != null) {
        final pin = _analogPin(ar.group(2)!);
        if (pin == null) {
          skipped.add(SketchSkip(line: st.line, text: text, reason: 'analogRead: unknown pin'));
          continue;
        }
        if (!anaNodes.containsKey(pin)) {
          final id = add('ain$pin', 'analog_in', {'pin': pin});
          anaNodes[pin] = nodes.firstWhere((n) => n.id == id);
        }
        converted.add('${ar.group(1)} = analogRead(${ar.group(2)}) -> Analog In pin $pin');
        continue;
      }
      if (_pinModeRe.hasMatch(text)) {
        converted.add('pinMode in loop() ignored (blocks set their own pin modes)');
        continue;
      }
      skipped.add(SketchSkip(line: st.line, text: text, reason: _loopReason(text)));
    }
  }

  final project = Project(boardId: board.id, lang: Lang.cpp, nodes: nodes);
  final problems = [
    for (final d in validate(project, reg, board).diagnostics)
      if (d.severity == Severity.error) d.messageEn,
  ];
  return SketchImportResult(project: project, converted: converted, skipped: skipped, problems: problems);
}

// ---- helpers ------------------------------------------------------------------

final _pinModeRe = RegExp(r'^pinMode\s*\(\s*([A-Za-z0-9_]+)\s*,\s*(OUTPUT|INPUT_PULLUP|INPUT)\s*\)\s*;?$');
final _digitalWriteRe = RegExp(r'^digitalWrite\s*\(\s*([A-Za-z0-9_]+)\s*,\s*([A-Za-z0-9_]+)\s*\)\s*;?$');
final _analogWriteRe = RegExp(r'^analogWrite\s*\(\s*([A-Za-z0-9_]+)\s*,\s*([A-Za-z0-9_]+)\s*\)\s*;?$');
final _digitalReadRe =
    RegExp(r'^(?:[A-Za-z_]\w*\s+)?([A-Za-z_]\w*)\s*=\s*digitalRead\s*\(\s*([A-Za-z0-9_]+)\s*\)\s*;?$');
final _analogReadRe =
    RegExp(r'^(?:[A-Za-z_]\w*\s+)?([A-Za-z_]\w*)\s*=\s*analogRead\s*\(\s*([A-Za-z0-9_]+)\s*\)\s*;?$');

String _stripComments(String s) {
  var out = s.replaceAllMapped(RegExp(r'/\*.*?\*/', dotAll: true), (m) => '\n' * '\n'.allMatches(m.group(0)!).length);
  out = out.replaceAll(RegExp(r'//[^\n]*'), '');
  return out;
}

/// Returns the text between the braces of `void <name>() { ... }`, with its start offset, or null.
_Body? _functionBody(String code, String name) {
  final m = RegExp('\\bvoid\\s+$name\\s*\\(\\s*(void)?\\s*\\)\\s*\\{').firstMatch(code);
  if (m == null) return null;
  final start = m.end;
  var depth = 1;
  for (var i = start; i < code.length; i++) {
    final c = code[i];
    if (c == '{') depth++;
    if (c == '}') {
      depth--;
      if (depth == 0) return _Body(code.substring(start, i), start);
    }
  }
  return _Body(code.substring(start), start);
}

class _Body {
  _Body(this.text, this.offset);
  final String text;
  final int offset; // offset of the body in the full code, for line numbers
}

class _Stmt {
  _Stmt(this.text, this.line);
  final String text;
  final int line;
}

/// Splits a function body into top-level statements. A statement ends at `;`, or at
/// the `}` that closes a top-level `{...}` block.
List<_Stmt> _statements(String code, _Body body) {
  final out = <_Stmt>[];
  final src = body.text;
  var depth = 0;
  var startIdx = 0;
  void emit(int end, int next) {
    final raw = src.substring(startIdx, end);
    final t = raw.trim();
    if (t.isNotEmpty && t != '}' && t != ';') {
      // First non-space character decides the line.
      final lead = raw.length - raw.trimLeft().length;
      final line = _lineOf(code, body.offset + startIdx + lead);
      out.add(_Stmt(_normalize(t), line));
    }
    startIdx = next;
  }

  for (var i = 0; i < src.length; i++) {
    final c = src[i];
    if (c == '{' || c == '(') depth++;
    if (c == '}' || c == ')') {
      depth--;
      if (c == '}' && depth == 0) {
        emit(i + 1, i + 1); // the block statement keeps its closing brace
      }
    }
    if (c == ';' && depth == 0) emit(i + 1, i + 1);
  }
  if (startIdx < src.length) emit(src.length, src.length);
  return out;
}

String _normalize(String t) => t.replaceAll(RegExp(r'\s+'), ' ');

int _lineOf(String code, int offset) {
  var line = 1;
  for (var i = 0; i < offset && i < code.length; i++) {
    if (code.codeUnitAt(i) == 10) line++;
  }
  return line;
}

/// Pin token -> digital pin number. Accepts numbers, LED_BUILTIN (13 on Uno-like boards)
/// and the board's own digital pin names when they are plain numbers.
int? _digitalPin(String token, BoardDef board) {
  if (token == 'LED_BUILTIN') return 13;
  final n = int.tryParse(token);
  if (n != null) return n;
  return null;
}

/// `A0` .. `A5` (or a plain number) -> analog pin number.
int? _analogPin(String token) {
  final m = RegExp(r'^A(\d+)$').firstMatch(token);
  if (m != null) return int.parse(m.group(1)!);
  return int.tryParse(token);
}

bool? _boolLiteral(String token) {
  switch (token) {
    case 'HIGH':
    case 'true':
    case '1':
      return true;
    case 'LOW':
    case 'false':
    case '0':
      return false;
  }
  return null;
}

String _setupReason(String text) {
  if (text.startsWith('Serial')) return 'Serial is not converted';
  return 'not converted in setup(): only pinMode is read';
}

String _loopReason(String text) {
  if (text.startsWith('delay') || text.startsWith('delayMicroseconds')) {
    return 'delay() is not converted: blocks run on their own sample time';
  }
  if (text.startsWith('Serial')) return 'Serial is not converted';
  if (RegExp(r'^(if|else|for|while|switch|do)\b').hasMatch(text) || text.startsWith('else')) {
    return 'control flow (if/else/loop) is not converted';
  }
  if (text.startsWith('digitalWrite') || text.startsWith('analogWrite')) {
    return 'the value is an expression or variable, so it is not converted';
  }
  if (RegExp(r'^[A-Za-z_][\w<>\s\*]*\s+[A-Za-z_]\w*\s*=').hasMatch(text)) {
    return 'expression is not converted; its variable is not wired';
  }
  return 'not converted';
}
