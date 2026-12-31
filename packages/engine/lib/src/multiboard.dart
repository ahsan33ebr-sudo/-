/// Multi-board projects: several single-board projects connected by link blocks.
///
/// Each board keeps its own single-board [Project]. A link is a pair of link
/// blocks (sender on one board, receiver on another) that share a channel name.
/// Transport (UART or I2C) is chosen per link through the block's `transport` param.
/// Board-level bus pins are set once per board in [BoardSlot].
library;

import 'board.dart';
import 'codegen_cpp.dart';
import 'codegen_python.dart';
import 'graph.dart';
import 'ir.dart';
import 'model.dart';
import 'registry.dart';
import 'simulator.dart';
import 'validator.dart';

const linkBlockIds = {'link_value_tx', 'link_value_rx', 'link_cmd_tx', 'link_cmd_rx'};
final _channelRe = RegExp(r'^[A-Z0-9]{1,8}$');

bool _isEspressif32(BoardDef b) => (b.fqbn ?? '').startsWith('esp32:');
bool _isRp2040(BoardDef b) => b.family == 'rp2040';
bool _isAvr(BoardDef b) => b.family == 'avr';
/// Single-board computers (Raspberry Pi) run Python 3 with no compile step.
bool _isSbc(BoardDef b) => b.family.startsWith('sbc');
bool _uartUsesUsbSerial(BoardDef b) => _isAvr(b) || (b.fqbn ?? '').startsWith('esp8266:');

/// ESP32 and RP2040 need explicit bus pins; AVR boards use fixed pins and the rest use the core defaults.
bool _pinsConfigurable(BoardDef b) => _isEspressif32(b) || _isRp2040(b);

bool _hasKind(BoardDef b, PinKind k) => b.pins.any((p) => p.kinds.contains(k));

BoardPin? _pinNamed(BoardDef b, String? name) {
  if (name == null) return null;
  for (final p in b.pins) {
    if (p.name == name) return p;
  }
  return null;
}

/// One board in a multi-board project.
class BoardSlot {
  /// Unique id inside the project, e.g. "esp32" or "uno".
  final String id;
  final BoardDef board;
  final Project project;

  /// Bus pins chosen once per board (pin names such as "GPIO16" or "D0").
  final String? uartRxPin;
  final String? uartTxPin;
  final String? i2cSdaPin;
  final String? i2cSclPin;

  /// I2C slave address of this board. Null means the board is the I2C master on its bus.
  final int? i2cAddress;

  BoardSlot({
    required this.id,
    required this.board,
    required this.project,
    this.uartRxPin,
    this.uartTxPin,
    this.i2cSdaPin,
    this.i2cSclPin,
    this.i2cAddress,
  });

  factory BoardSlot.fromJson(Map<String, dynamic> j, Map<String, BoardDef> boards) {
    final boardId = j['board'] as String;
    final def = boards[boardId];
    if (def == null) throw StateError('Unknown board "$boardId" in slot "${j['id']}"');
    return BoardSlot(
      id: j['id'] as String,
      board: def,
      project: Project.fromJson(j['project'] as Map<String, dynamic>),
      uartRxPin: j['uart_rx'] as String?,
      uartTxPin: j['uart_tx'] as String?,
      i2cSdaPin: j['i2c_sda'] as String?,
      i2cSclPin: j['i2c_scl'] as String?,
      i2cAddress: (j['i2c_address'] as num?)?.toInt(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'board': board.id,
        'project': project.toJson(),
        if (uartRxPin != null) 'uart_rx': uartRxPin,
        if (uartTxPin != null) 'uart_tx': uartTxPin,
        if (i2cSdaPin != null) 'i2c_sda': i2cSdaPin,
        if (i2cSclPin != null) 'i2c_scl': i2cSclPin,
        if (i2cAddress != null) 'i2c_address': i2cAddress,
      };
}

/// A link endpoint: one link block in one board's project.
class LinkEnd {
  final String slotId;
  final String nodeId;
  final String blockId;
  final String channel;
  final String transport; // uart | i2c
  final int address; // I2C address (receiver address for rx, target for tx)

  LinkEnd({
    required this.slotId,
    required this.nodeId,
    required this.blockId,
    required this.channel,
    required this.transport,
    required this.address,
  });

  bool get isTx => blockId.endsWith('_tx');
  String get mode => blockId.contains('_cmd_') ? 'command' : 'value';
}

dynamic _param(Node n, BlockDefinition def, String name) =>
    n.params.containsKey(name) ? n.params[name] : def.param(name)?.defaultValue;

/// All link endpoints in one board's project.
List<LinkEnd> linkEnds(BoardSlot s, BlockRegistry reg) {
  final out = <LinkEnd>[];
  for (final n in s.project.nodes) {
    if (!linkBlockIds.contains(n.block)) continue;
    final def = reg.get(n.block);
    if (def == null) continue;
    out.add(LinkEnd(
      slotId: s.id,
      nodeId: n.id,
      blockId: n.block,
      channel: (_param(n, def, 'channel') ?? '').toString(),
      transport: (_param(n, def, 'transport') ?? 'uart').toString(),
      address: ((_param(n, def, 'address') ?? 8) as num).toInt(),
    ));
  }
  return out;
}

Diagnostic _diag(Severity s, String code, String en, String fa, {String? node}) => Diagnostic(
      severity: s,
      code: code,
      messageEn: en,
      messageFa: fa,
      nodeId: node,
    );

/// Validates a multi-board project. Returns every error and warning found.
List<Diagnostic> validateMulti(List<BoardSlot> slots, BlockRegistry reg) {
  final out = <Diagnostic>[];

  final ids = <String>{};
  for (final s in slots) {
    if (!ids.add(s.id)) {
      out.add(_diag(Severity.error, 'slot_duplicate', 'Duplicate board id "${s.id}".',
          'شناسهٔ برد تکراری است: "${s.id}".'));
    }
  }

  final allEnds = <LinkEnd>[];
  for (final s in slots) {
    final single = validate(s.project, reg, s.board, allowMultiBoardLinks: true);
    for (final d in single.diagnostics) {
      out.add(Diagnostic(
        severity: d.severity,
        code: d.code,
        messageEn: '[${s.id}] ${d.messageEn}',
        messageFa: '[${s.id}] ${d.messageFa}',
        nodeId: d.nodeId,
      ));
    }

    final ends = linkEnds(s, reg);
    allEnds.addAll(ends);
    if (ends.isEmpty) continue;

    if (_isSbc(s.board) && s.i2cAddress != null && ends.any((e) => e.transport == 'i2c')) {
      out.add(_diag(Severity.error, 'sbc_i2c_slave',
          '[${s.id}] A Raspberry Pi cannot be an I2C slave here. Make it the master (no address).',
          '[${s.id}] رزبری‌پای در این نسخه نمی‌تواند برده (slave) در I2C باشد. آن را مستر تنظیم کنید (بدون آدرس).'));
    }

    for (final e in ends) {
      if (!_channelRe.hasMatch(e.channel)) {
        out.add(_diag(Severity.error, 'channel_name',
            'Channel "${e.channel}" must be 1-8 characters of A-Z or 0-9.',
            'نام کانال "${e.channel}" باید ۱ تا ۸ نویسه از A-Z یا ۰-۹ باشد.',
            node: e.nodeId));
      }
      if (e.transport != 'uart' && e.transport != 'i2c') {
        out.add(_diag(Severity.error, 'transport', 'Unknown transport "${e.transport}".',
            'مسیر ناشناخته "${e.transport}".',
            node: e.nodeId));
      }
    }

    // Bus availability: the board must have the bus, and configurable boards must have pins set.
    final transports = {for (final e in ends) e.transport};
    if (transports.contains('uart')) {
      // UART on AVR (UNO/Nano/Mega) and ESP8266 uses the USB-serial pins, and ESP32 GPIO1/GPIO3 are
      // the USB-serial pins too. These links are refused: the USB port is needed for programming.
      if (_uartUsesUsbSerial(s.board)) {
        out.add(_diag(Severity.error, 'uart_usb_shared',
            '[${s.id}] ${s.board.nameEn} UART shares the USB serial port and cannot be linked. Use I2C.',
            '[${s.id}] UART برد ${s.board.nameFa} با پورت USB مشترک است و قابل لینک نیست. از I2C استفاده کنید.'));
      } else {
        _checkBus(s, 'uart', PinKind.uart, [s.uartRxPin, s.uartTxPin], out);
        for (final p in [s.uartRxPin, s.uartTxPin]) {
          if (_isEspressif32(s.board) && (p == 'GPIO1' || p == 'GPIO3')) {
            out.add(_diag(Severity.error, 'uart_usb_pin',
                '[${s.id}] ${p} is the USB serial pin on ESP32. Choose another UART pin.',
                '[${s.id}] ${p} پایهٔ USB سریال ESP32 است. پایهٔ UART دیگری انتخاب کنید.'));
          }
        }
      }
    }
    if (transports.contains('i2c')) {
      _checkBus(s, 'i2c', PinKind.i2c, [s.i2cSdaPin, s.i2cSclPin], out);
    }

    // A master can poll a slave with several channels, but only one slave address per poll.
    if (s.i2cAddress == null) {
      final polls = {for (final e in ends) if (e.transport == 'i2c' && !e.isTx) e.address};
      if (polls.length > 1) {
        out.add(_diag(Severity.error, 'i2c_poll_address',
            '[${s.id}] An I2C master can read only one slave address. Use one slave per master.',
            '[${s.id}] یک مستر I2C فقط می‌تواند یک آدرس اسلیو را بخواند.',
            node: ends.firstWhere((e) => e.transport == 'i2c' && !e.isTx).nodeId));
      }
    }
  }

  final slotsById = {for (final s in slots) s.id: s};
  // Channel pairing: exactly one sender, at least one receiver, on different boards.
  final byChannel = <String, List<LinkEnd>>{};
  for (final e in allEnds) {
    if (!_channelRe.hasMatch(e.channel)) continue;
    byChannel.putIfAbsent(e.channel, () => []).add(e);
  }
  for (final entry in byChannel.entries) {
    final list = entry.value;
    final tx = list.where((e) => e.isTx).toList();
    final rx = list.where((e) => !e.isTx).toList();
    final ch = entry.key;
    if (tx.isEmpty) {
      out.add(_diag(Severity.error, 'channel_no_sender', 'Channel $ch has no sender.',
          'کانال $ch فرستنده ندارد.', node: rx.first.nodeId));
      continue;
    }
    if (tx.length > 1) {
      out.add(_diag(Severity.error, 'channel_many_senders', 'Channel $ch has more than one sender.',
          'کانال $ch بیش از یک فرستنده دارد.', node: tx[1].nodeId));
    }
    if (rx.isEmpty) {
      out.add(_diag(Severity.error, 'channel_no_receiver', 'Channel $ch has no receiver.',
          'کانال $ch گیرنده ندارد.', node: tx.first.nodeId));
      continue;
    }
    for (final r in rx.where((r) => r.slotId == tx.first.slotId)) {
      out.add(_diag(Severity.error, 'channel_same_board',
          'Channel $ch sends and receives on the same board. Use two boards.',
          'کانال $ch روی یک برد فرستاده و دریافت می‌شود. دو برد لازم است.', node: r.nodeId));
    }
    if ({for (final e in list) e.mode}.length > 1) {
      out.add(_diag(Severity.error, 'channel_mode', 'Channel $ch mixes value and command blocks.',
          'کانال $ch بلوک‌های عددی و فرمان را هم‌زمان دارد.', node: list.first.nodeId));
    }
    if ({for (final e in list) e.transport}.length > 1) {
      out.add(_diag(Severity.error, 'channel_transport',
          'Channel $ch uses different transports on its two ends. No common bus.',
          'دو سر کانال $ch مسیرهای متفاوت دارند. گذرگاه مشترک وجود ندارد.', node: list.first.nodeId));
    }
    if (list.any((e) => e.transport == 'i2c') && {for (final e in list) e.address}.length > 1) {
      out.add(_diag(Severity.error, 'channel_address',
          'Channel $ch has different I2C addresses on its ends.',
          'آدرس I2C دو سر کانال $ch یکسان نیست.', node: list.first.nodeId));
    }
    if (tx.first.transport == 'i2c') {
      final slavesOk = <String>{};
      for (final r in rx) {
        final a = slotsById[tx.first.slotId]!;
        final b = slotsById[r.slotId]!;
        final pair = [a, b];
        final slaves = pair.where((x) => x.i2cAddress != null).toList();
        if (slaves.isEmpty) {
          out.add(_diag(Severity.error, 'i2c_no_slave',
              'Channel $ch: one board of the pair must have an I2C address (the slave).',
              'کانال $ch: یکی از دو برد باید آدرس I2C (اسلیو) داشته باشد.', node: r.nodeId));
          continue;
        }
        if (slaves.length == 2) {
          out.add(_diag(Severity.error, 'i2c_two_slaves',
              'Channel $ch: both boards have an I2C address. Only one can be the slave.',
              'کانال $ch: هر دو برد آدرس I2C دارند. فقط یکی می‌تواند اسلیو باشد.', node: r.nodeId));
          continue;
        }
        final slave = slaves.first;
        if (slavesOk.add(slave.id)) {
          for (final e in list.where((e) => e.transport == 'i2c' && e.address != slave.i2cAddress)) {
            out.add(_diag(Severity.error, 'i2c_address_mismatch',
                'Channel $ch: link address ${e.address} does not match slave ${slave.id} (${slave.i2cAddress}).',
                'کانال $ch: آدرس لینک ${e.address} با آدرس اسلیو ${slave.id} (${slave.i2cAddress}) یکسان نیست.',
                node: e.nodeId));
          }
        }
      }
    }
  }

  return out;
}

void _checkBus(BoardSlot s, String name, PinKind kind, List<String?> pins, List<Diagnostic> out) {
  if (!_hasKind(s.board, kind)) {
    out.add(_diag(Severity.error, 'no_bus', '[${s.id}] ${s.board.nameEn} has no $name pins.',
        '[${s.id}] ${s.board.nameFa} پایهٔ $name ندارد.'));
    return;
  }
  if (!_pinsConfigurable(s.board)) return;
  final seen = <String>{};
  for (final p in pins) {
    final pin = _pinNamed(s.board, p);
    if (pin == null) {
      out.add(_diag(Severity.error, 'pins_unset',
          '[${s.id}] Set the $name pins of this board (${pins.join(', ')} is not valid).',
          '[${s.id}] پایه‌های $name این برد را تنظیم کنید (مقدار "${p ?? ''}" معتبر نیست).'));
      continue;
    }
    if (!pin.kinds.contains(kind)) {
      out.add(_diag(Severity.error, 'pin_kind', '[${s.id}] Pin ${pin.name} is not a $name pin.',
          '[${s.id}] پایهٔ ${pin.name} پایهٔ $name نیست.'));
    }
    if (!seen.add(pin.name)) {
      out.add(_diag(Severity.error, 'pin_duplicate', '[${s.id}] Pin ${pin.name} is used twice.',
          '[${s.id}] پایهٔ ${pin.name} دو بار استفاده شده است.'));
    }
  }
}

/// Generated code for one board: the single-board sketch plus the link runtime.
String generateBoardCode(BoardSlot s, BlockRegistry reg) {
  if (_isSbc(s.board)) return _generatePyBoardCode(s, reg);
  final base = generateCpp(buildIR(s.project, reg, s.board));
  final ends = linkEnds(s, reg);
  if (ends.isEmpty) return base;
  final runtime = _runtime(s, ends);
  var code = base.replaceFirst('void setup() {', '$runtime\nvoid setup() {\n  mb_begin();');
  code = code.replaceFirst('void loop() {', 'void loop() {\n  mb_poll();');
  return code;
}

/// Python program for a Raspberry Pi board, with the link runtime when it has link blocks.
String _generatePyBoardCode(BoardSlot s, BlockRegistry reg) {
  final base = generatePython(buildIR(s.project, reg, s.board));
  final ends = linkEnds(s, reg);
  if (ends.isEmpty) return base;
  final runtime = _pyRuntime(s, ends);
  var code = base.replaceFirst('def _ms():', '$runtime\n\ndef _ms():');
  // mb_begin/mb_poll go after the optional `global` line that codegen puts first in each function.
  code = code.replaceFirstMapped(RegExp(r'def setup\(\):\n((?:    global [^\n]*\n)?)'),
      (m) => '${m[0]}    mb_begin()\n');
  code = code.replaceFirstMapped(RegExp(r'def loop\(\):\n((?:    global [^\n]*\n)?)'),
      (m) => '${m[0]}    mb_poll()\n');
  return code;
}

/// Generates one sketch per board. Throws [StateError] if the project has errors.
Map<String, String> generateMultiCode(List<BoardSlot> slots, BlockRegistry reg) {
  final errors = validateMulti(slots, reg).where((d) => d.severity == Severity.error).toList();
  if (errors.isNotEmpty) {
    throw StateError(errors.map((d) => d.messageEn).join('\n'));
  }
  return {for (final s in slots) s.id: generateBoardCode(s, reg)};
}

String _cStr(String s) => '"${s.replaceAll('\\', '\\\\').replaceAll('"', '\\"')}"';

String _runtime(BoardSlot s, List<LinkEnd> ends) {
  final b = StringBuffer();
  final board = s.board;
  final uartRx = ends.where((e) => e.transport == 'uart' && !e.isTx).isNotEmpty;
  final uartTx = ends.where((e) => e.transport == 'uart' && e.isTx).isNotEmpty;
  final i2cEnds = ends.where((e) => e.transport == 'i2c').toList();
  final i2cTx = i2cEnds.where((e) => e.isTx).toList();
  final i2cRx = i2cEnds.where((e) => !e.isTx).toList();
  // Role on the I2C bus: the board with an address is the slave, the others are masters.
  final slave = s.i2cAddress != null && i2cEnds.isNotEmpty;
  final slaveListens = slave && i2cRx.isNotEmpty; // slave receives writes from the master
  final slaveReplies = slave && i2cTx.isNotEmpty; // slave answers master reads
  final masterWrites = !slave && i2cTx.isNotEmpty;
  final masterPolls = !slave && i2cRx.isNotEmpty; // master reads the slave with requestFrom
  final useWire = i2cEnds.isNotEmpty;
  final rxChannels = <String, bool>{}; // channel -> isNumeric
  for (final e in ends.where((e) => !e.isTx)) {
    rxChannels[e.channel] = e.mode == 'value';
  }

  b.writeln('// ---- multi-board link runtime (generated; do not edit) ----');
  b.writeln('#include <string.h>');
  if (useWire) b.writeln('#include <Wire.h>');
  b.writeln('struct MbChan { const char* name; bool isNum; float n; String s; };');
  b.writeln('static MbChan mb_rx_tbl[] = {');
  rxChannels.forEach((ch, isNum) {
    b.writeln('  {${_cStr(ch)}, ${isNum ? 'true' : 'false'}, 0.0f, String("")},');
  });
  b.writeln('  {nullptr, false, 0.0f, String("")}');
  b.writeln('};');
  b.writeln('static String mb_linebuf;');
  b.writeln('static MbChan* mb_find(const char* ch) {');
  b.writeln('  for (MbChan* c = mb_rx_tbl; c->name; ++c) { if (strcmp(c->name, ch) == 0) return c; }');
  b.writeln('  return nullptr;');
  b.writeln('}');
  b.writeln('float mb_rx_num(const char* ch) { MbChan* c = mb_find(ch); return c ? c->n : 0.0f; }');
  b.writeln('String mb_rx_str(const char* ch) { MbChan* c = mb_find(ch); return c ? c->s : String(""); }');
  b.writeln('static void mb_on_line(String line) {');
  b.writeln("  line.trim(); int p = line.indexOf('|'); if (p < 0) return;");
  b.writeln('  MbChan* c = mb_find(line.substring(0, p).c_str()); if (!c) return;');
  b.writeln('  String v = line.substring(p + 1);');
  b.writeln('  if (c->isNum) c->n = v.toFloat(); else c->s = v;');
  b.writeln('}');
  b.writeln('static void mb_pump() {');
  b.writeln("  int nl; while ((nl = mb_linebuf.indexOf('\\n')) >= 0) { mb_on_line(mb_linebuf.substring(0, nl)); mb_linebuf.remove(0, nl + 1); }");
  b.writeln('}');

  if (uartRx || uartTx) {
    b.writeln('#if defined(ESP32) || defined(ARDUINO_ARCH_RP2040)');
    b.writeln('#define MB_LINK_PORT Serial1');
    b.writeln('#else');
    b.writeln('#define MB_LINK_PORT Serial');
    b.writeln('#endif');
    b.writeln('#define MB_UART_RX ${_pinCode(board, s.uartRxPin)}');
    b.writeln('#define MB_UART_TX ${_pinCode(board, s.uartTxPin)}');
  }
  if (uartTx) {
    b.writeln('static void mb_tx_uart(const char* ch, String v, int addr) {');
    b.writeln('  (void)addr; MB_LINK_PORT.print(ch); MB_LINK_PORT.print(\'|\'); MB_LINK_PORT.print(v); MB_LINK_PORT.print(\'\\n\');');
    b.writeln('}');
  }
  if (uartRx) {
    b.writeln('static void mb_read_uart() {');
    b.writeln("  while (MB_LINK_PORT.available()) { char c = (char)MB_LINK_PORT.read(); if (c != '\\r') mb_linebuf += c; }");
    b.writeln('}');
  }

  if (useWire) {
    b.writeln('#define MB_I2C_SDA ${_pinCode(board, s.i2cSdaPin)}');
    b.writeln('#define MB_I2C_SCL ${_pinCode(board, s.i2cSclPin)}');
  }
  if (slaveReplies) {
    // Slave: the master reads with requestFrom; we answer from an outgoing buffer.
    b.writeln('static String mb_out;');
    b.writeln('static void mb_tx_i2c(const char* ch, String v, int addr) {');
    b.writeln('  (void)addr; mb_out += String(ch) + "|" + v + "\\n";');
    b.writeln('  if (mb_out.length() > 200) mb_out = mb_out.substring(mb_out.length() - 200);');
    b.writeln('}');
    b.writeln('static void mb_on_req() {');
    b.writeln('  int n = mb_out.length() < 32 ? (int)mb_out.length() : 32;');
    b.writeln('  Wire.write((const uint8_t*)mb_out.c_str(), (size_t)n); mb_out.remove(0, n);');
    b.writeln('}');
  } else if (masterWrites) {
    // Master: write the frame to the slave address in chunks of 28 bytes (Wire buffer is 32).
    b.writeln('static void mb_tx_i2c(const char* ch, String v, int addr) {');
    b.writeln('  String f = String(ch) + "|" + v + "\\n";');
    b.writeln('  for (unsigned int i = 0; i < f.length(); i += 28) {');
    b.writeln('    Wire.beginTransmission(addr); Wire.print(f.substring(i, i + 28)); Wire.endTransmission();');
    b.writeln('  }');
    b.writeln('}');
  }
  if (slaveListens) {
    b.writeln('static void mb_on_i2c(int n) {');
    b.writeln("  (void)n; while (Wire.available()) { char c = (char)Wire.read(); if (c != '\\r') mb_linebuf += c; }");
    b.writeln('}');
  }
  if (masterPolls) {
    final addr = i2cRx.first.address;
    b.writeln('static unsigned long mb_last_poll = 0;');
    b.writeln('static void mb_poll_i2c() {');
    b.writeln('  if (millis() - mb_last_poll < 50) return;');
    b.writeln('  mb_last_poll = millis();');
    b.writeln('  Wire.requestFrom((uint8_t)$addr, (uint8_t)32);');
    b.writeln("  while (Wire.available()) { char c = (char)Wire.read(); if (c != '\\r') mb_linebuf += c; }");
    b.writeln('}');
  }

  // begin / poll
  b.writeln('static void mb_begin() {');
  if (uartRx || uartTx) {
    b.writeln('#if defined(ESP32)');
    b.writeln('  MB_LINK_PORT.begin(115200, SERIAL_8N1, MB_UART_RX, MB_UART_TX);');
    b.writeln('#elif defined(ARDUINO_ARCH_RP2040)');
    b.writeln('  MB_LINK_PORT.setRX(MB_UART_RX); MB_LINK_PORT.setTX(MB_UART_TX); MB_LINK_PORT.begin(115200);');
    b.writeln('#else');
    b.writeln('  MB_LINK_PORT.begin(115200);');
    b.writeln('#endif');
  }
  if (useWire) {
    final addrArg = slave ? '${s.i2cAddress}, ' : '';
    final addrOnly = slave ? '${s.i2cAddress}' : '';
    b.writeln('#if defined(ESP32)');
    b.writeln('  Wire.begin($addrArg' 'MB_I2C_SDA, MB_I2C_SCL);');
    b.writeln('#elif defined(ARDUINO_ARCH_RP2040)');
    b.writeln('  Wire.setSDA(MB_I2C_SDA); Wire.setSCL(MB_I2C_SCL);');
    b.writeln('  Wire.begin($addrOnly);');
    b.writeln('#else');
    b.writeln('  Wire.begin($addrOnly);');
    b.writeln('#endif');
    if (slaveListens) b.writeln('  Wire.onReceive(mb_on_i2c);');
    if (slaveReplies) b.writeln('  Wire.onRequest(mb_on_req);');
  }
  b.writeln('}');

  b.writeln('static void mb_poll() {');
  if (uartRx) b.writeln('  mb_read_uart();');
  if (masterPolls) b.writeln('  mb_poll_i2c();');
  b.writeln('  mb_pump();');
  b.writeln('}');
  b.writeln('// ---- end of link runtime ----');
  return b.toString();
}

/// Python link runtime for a Raspberry Pi: same `CHANNEL|value\\n` frames as the Arduino runtime.
/// UART uses /dev/serial0 (GPIO14/15, pyserial). I2C uses bus 1 (GPIO2/3, smbus2) as master only.
String _pyRuntime(BoardSlot s, List<LinkEnd> ends) {
  final b = StringBuffer();
  final uart = ends.any((e) => e.transport == 'uart');
  final i2cEnds = ends.where((e) => e.transport == 'i2c').toList();
  final i2cTx = i2cEnds.where((e) => e.isTx).toList();
  final i2cRx = i2cEnds.where((e) => !e.isTx).toList();
  final rxChannels = {for (final e in ends.where((e) => !e.isTx)) e.channel}.toList();
  final uartRx = ends.any((e) => e.transport == 'uart' && !e.isTx);

  b.writeln('# ---- multi-board link runtime (generated; do not edit) ----');
  if (uart) b.writeln('import serial  # pyserial');
  if (i2cEnds.isNotEmpty) b.writeln('from smbus2 import SMBus, i2c_msg');
  b.writeln(rxChannels.isEmpty
      ? '_MB_RX_CHANNELS = set()'
      : '_MB_RX_CHANNELS = {${rxChannels.map(_cStr).join(', ')}}');
  b.writeln('_mb_rx = {}');
  b.writeln('_mb_buf = ""');
  b.writeln('_mb_port = None');
  b.writeln('_mb_bus = None');
  b.writeln('_mb_last_poll = 0');
  b.writeln();
  b.writeln('def _mb_on_line(line):');
  b.writeln('    line = line.strip()');
  b.writeln('    p = line.find("|")');
  b.writeln('    if p < 0:');
  b.writeln('        return');
  b.writeln('    ch = line[:p]');
  b.writeln('    if ch in _MB_RX_CHANNELS:');
  b.writeln('        _mb_rx[ch] = line[p + 1:]');
  b.writeln();
  b.writeln('def _mb_pump():');
  b.writeln('    global _mb_buf');
  b.writeln('    while "\\n" in _mb_buf:');
  b.writeln('        line, _mb_buf = _mb_buf.split("\\n", 1)');
  b.writeln('        _mb_on_line(line)');
  b.writeln();
  b.writeln('def mb_rx_num(ch):');
  b.writeln('    try:');
  b.writeln('        return float(_mb_rx.get(ch, "0"))');
  b.writeln('    except ValueError:');
  b.writeln('        return 0.0');
  b.writeln();
  b.writeln('def mb_rx_str(ch):');
  b.writeln('    return _mb_rx.get(ch, "")');
  b.writeln();

  if (uart) {
    b.writeln('def _mb_read_uart():');
    b.writeln('    global _mb_buf');
    b.writeln('    if _mb_port is not None and _mb_port.in_waiting:');
    b.writeln('        _mb_buf += _mb_port.read(_mb_port.in_waiting).decode("utf-8", "ignore").replace("\\r", "")');
    b.writeln();
    b.writeln('def mb_tx_uart(ch, v, addr):');
    b.writeln('    _mb_port.write((ch + "|" + v + "\\n").encode("utf-8"))');
    b.writeln();
  }

  if (i2cEnds.isNotEmpty) {
    b.writeln('def _mb_clean(data):');
    b.writeln('    # Keep text bytes only. A slave that has less data than requested pads with 0x00 or 0xFF.');
    b.writeln('    return "".join(chr(c) for c in data if c == 10 or 32 <= c < 127)');
    b.writeln();
  }
  if (i2cTx.isNotEmpty) {
    b.writeln('def mb_tx_i2c(ch, v, addr):');
    b.writeln('    frame = (ch + "|" + v + "\\n").encode("utf-8")');
    b.writeln('    for i in range(0, len(frame), 28):');
    b.writeln('        try:');
    b.writeln('            _mb_bus.i2c_rdwr(i2c_msg.write(addr, list(frame[i:i + 28])))');
    b.writeln('        except OSError:');
    b.writeln('            return  # no slave answered; the next frame will try again');
    b.writeln();
  }
  if (i2cRx.isNotEmpty) {
    final addr = i2cRx.first.address;
    b.writeln('def _mb_poll_i2c():');
    b.writeln('    global _mb_buf, _mb_last_poll');
    b.writeln('    now = _ms()');
    b.writeln('    if now - _mb_last_poll < 50:');
    b.writeln('        return');
    b.writeln('    _mb_last_poll = now');
    b.writeln('    msg = i2c_msg.read($addr, 32)');
    b.writeln('    try:');
    b.writeln('        _mb_bus.i2c_rdwr(msg)');
    b.writeln('    except OSError:');
    b.writeln('        return');
    b.writeln('    _mb_buf += _mb_clean(bytes(msg))');
    b.writeln();
  }

  b.writeln('def mb_begin():');
  b.writeln('    global _mb_port, _mb_bus');
  if (uart) b.writeln('    _mb_port = serial.Serial("/dev/serial0", 115200, timeout=0)');
  if (i2cEnds.isNotEmpty) b.writeln('    _mb_bus = SMBus(1)  # bus 1: GPIO2 (SDA), GPIO3 (SCL)');
  if (!uart && i2cEnds.isEmpty) b.writeln('    pass');
  b.writeln();
  b.writeln('def mb_poll():');
  final polls = <String>[
    if (uartRx) '_mb_read_uart()',
    if (i2cRx.isNotEmpty) '_mb_poll_i2c()',
    '_mb_pump()',
  ];
  for (final p in polls) {
    b.writeln('    $p');
  }
  b.writeln('# ---- end of link runtime ----');
  return b.toString();
}

int _pinCode(BoardDef board, String? name) => _pinNamed(board, name)?.code ?? 0;

/// Simulates several boards together. Link channels published by one board's
/// sender blocks are delivered to every other board's receiver blocks.
class MultiSimulator {
  final Map<String, Simulator> sims;
  MultiSimulator(this.sims);

  factory MultiSimulator.create(List<BoardSlot> slots, BlockRegistry reg) => MultiSimulator({
        for (final s in slots) s.id: Simulator.create(s.project, reg, s.board, allowMultiBoardLinks: true),
      });

  /// Runs all boards for [ms] milliseconds in 1 ms steps.
  void run(int ms) {
    for (var i = 0; i < ms; i++) {
      step(1);
    }
  }

  void step([int dtMs = 1]) {
    for (final s in sims.values) {
      s.step(dtMs);
    }
    for (final src in sims.entries) {
      for (final e in src.value.linkOut.entries) {
        for (final dst in sims.entries) {
          if (dst.key != src.key) dst.value.linkIn[e.key] = e.value;
        }
      }
      // One-pin bit link frames (bitpack_tx / bitpack_rx) are delivered by channel.
      for (final e in src.value.bitWire.entries) {
        for (final dst in sims.entries) {
          if (dst.key != src.key) dst.value.bitWire[e.key] = e.value;
        }
      }
    }
  }
}
