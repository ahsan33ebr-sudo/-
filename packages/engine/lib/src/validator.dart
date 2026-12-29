/// Pre-code validation. Every problem is reported per block with a short
/// bilingual message, so the UI can show it next to the block that caused it.
library;

import 'board.dart';
import 'expr.dart';
import 'graph.dart';
import 'listparam.dart';
import 'model.dart';
import 'registry.dart';

enum Severity { error, warning }

class Diagnostic {
  final Severity severity;
  final String code;
  final String messageEn;
  final String messageFa;
  final String? nodeId;
  Diagnostic({
    required this.severity,
    required this.code,
    required this.messageEn,
    required this.messageFa,
    this.nodeId,
  });

  @override
  String toString() => '[${severity.name}] $code${nodeId == null ? '' : ' @$nodeId'}: $messageEn';
}

class ValidationResult {
  final List<Diagnostic> diagnostics;
  ValidationResult(this.diagnostics);
  bool get ok => diagnostics.every((d) => d.severity != Severity.error);
  List<Diagnostic> get errors => diagnostics.where((d) => d.severity == Severity.error).toList();
  List<Diagnostic> get warnings => diagnostics.where((d) => d.severity == Severity.warning).toList();
}

bool typesCompatible(DataType from, DataType to) {
  if (from == DataType.anyT || to == DataType.anyT || from == to) return true;
  const numeric = {DataType.intT, DataType.floatT, DataType.doubleT};
  return numeric.contains(from) && numeric.contains(to);
}

/// [allowMultiBoardLinks] is true only when the project is one board of a multi-board project.
/// Link blocks (`link_*`) call runtime helpers that exist only in multi-board sketches.
ValidationResult validate(Project p, BlockRegistry reg, BoardDef board, {bool allowMultiBoardLinks = false}) {
  final d = <Diagnostic>[];
  void err(String code, String en, String fa, {String? node}) => d.add(Diagnostic(
        severity: Severity.error, code: code, messageEn: en, messageFa: fa, nodeId: node));
  void warn(String code, String en, String fa, {String? node}) => d.add(Diagnostic(
        severity: Severity.warning, code: code, messageEn: en, messageFa: fa, nodeId: node));

  if (p.boardId != board.id) {
    err('board_mismatch', 'Project board ${p.boardId} differs from ${board.id}',
        'برد پروژه با برد انتخاب‌شده یکسان نیست', );
  }
  if (!allowMultiBoardLinks) {
    for (final n in p.nodes.where((n) => n.block.startsWith('link_'))) {
      err('link_needs_multiboard', 'Link blocks work only in a multi-board project (${n.block})',
          'بلوک لینک فقط در پروژهٔ چندبرده کار می‌کند (${n.block})', node: n.id);
    }
  }
  if (p.nodes.isEmpty) {
    warn('empty_project', 'The project has no blocks', 'پروژه هیچ بلوکی ندارد');
  }
  if (p.lang != Lang.cpp && p.lang != Lang.python) {
    err('lang_not_implemented', 'Code generation for ${p.lang.label} is not implemented yet',
        'تولید کد برای ${p.lang.label} هنوز پیاده‌سازی نشده است');
  }
  // C++ needs an Arduino CLI board (FQBN). Python runs on single-board computers only.
  if (p.lang == Lang.cpp && board.fqbn == null) {
    err('cpp_needs_compiler', 'This board has no C++ compiler here. Choose Python for single-board computers',
        'این برد کامپایلر C++ ندارد. برای کامپیوترهای تک‌بردی Python را انتخاب کنید');
  }
  if (p.lang == Lang.python && board.fqbn != null) {
    err('python_needs_sbc', 'Python runs on single-board computers. This board uses C++',
        'Python برای کامپیوترهای تک‌بردی است. این برد با C++ کار می‌کند');
  }

  final defs = <String, BlockDefinition>{};
  final seen = <String>{};
  for (final n in p.nodes) {
    if (!seen.add(n.id)) {
      err('node_duplicate', 'Duplicate block id ${n.id}', 'شناسه تکراری بلوک ${n.id}', node: n.id);
    }
  }

  final pinUsers = <String, List<String>>{};
  for (final n in p.nodes) {
    final def = reg.get(n.block);
    if (def == null) {
      err('unknown_block', 'Unknown block type ${n.block}', 'نوع بلوک ناشناخته ${n.block}', node: n.id);
      continue;
    }
    defs[n.id] = def;
    for (final note in def.safety) {
      warn('safety', note.en, note.fa, node: n.id);
    }
    if (!def.supportsLang(p.lang)) {
      err('lang_unsupported', '${def.nameEn} has no ${p.lang.label} code',
          '${def.nameFa} کد ${p.lang.label} ندارد', node: n.id);
    }
    if (!def.supportsBoard(board.id)) {
      err('board_unsupported', '${def.nameEn} is not available on ${board.nameEn}',
          '${def.nameFa} روی ${board.nameFa} در دسترس نیست', node: n.id);
    }
    for (final key in n.params.keys) {
      if (def.param(key) == null) {
        err('param_unknown', 'Unknown parameter $key', 'پارامتر ناشناخته $key', node: n.id);
      }
    }
    if (def.id == 'fuzzy2_gauss') {
      for (final name in ['ce', 'cd']) {
        final l = parseList(n.params[name] ?? def.param(name)?.defaultValue);
        if (l == null || l.length < 2) {
          err('param_range', '$name needs at least 2 sets', '$name باید حداقل ۲ مجموعه داشته باشد', node: n.id);
          continue;
        }
        for (var i = 1; i < l.length; i++) {
          if (l[i] <= l[i - 1]) {
            err('param_range', '$name must be strictly increasing', '$name باید اکیداً صعودی باشد', node: n.id);
            break;
          }
        }
      }
      final ce = parseList(n.params['ce'] ?? def.param('ce')?.defaultValue);
      final cd = parseList(n.params['cd'] ?? def.param('cd')?.defaultValue);
      final rl = parseList(n.params['rules'] ?? def.param('rules')?.defaultValue);
      if (ce != null && cd != null && (rl == null || rl.length != ce.length * cd.length)) {
        err('param_range', 'rules must have ${ce.length} × ${cd.length} numbers', 'rules باید ${ce.length} × ${cd.length} عدد داشته باشد', node: n.id);
      }
      for (final name in ['sigma_e', 'sigma_d']) {
        final sv = n.params[name] ?? def.param(name)?.defaultValue;
        if (sv is num && sv <= 0) {
          err('param_range', '$name must be greater than 0', '$name باید بزرگ‌تر از ۰ باشد', node: n.id);
        }
      }
    }
    if (def.id == 'dht_sensor') {
      final tv = n.params['type'] ?? def.param('type')?.defaultValue;
      if (tv is num && tv != 11 && tv != 22) {
        err('param_range', 'type must be 11 (DHT11) or 22 (DHT22)', 'type باید 11 (DHT11) یا 22 (DHT22) باشد', node: n.id);
      }
      final st = n.params['sample_time'] ?? def.param('sample_time')?.defaultValue;
      if (st is num && st < 2.0) {
        err('param_range', 'DHT sample_time must be at least 2 s', 'دورهٔ نمونه‌برداری DHT باید حداقل ۲ ثانیه باشد', node: n.id);
      }
    }
    if (def.id == 'neopixel') {
      final cv = n.params['count'] ?? def.param('count')?.defaultValue;
      final iv = n.params['index'] ?? def.param('index')?.defaultValue;
      if (cv is num && (cv != cv.round() || cv < 1 || cv > 60)) {
        err('param_range', 'count must be a whole number from 1 to 60', 'count باید عدد صحیح ۱ تا ۶۰ باشد', node: n.id);
      } else if (iv is num && cv is num && (iv != iv.round() || iv < 0 || iv >= cv)) {
        err('param_range', 'index must be from 0 to count − 1', 'index باید از ۰ تا count − 1 باشد', node: n.id);
      }
    }
    if (def.id == 'oled_text' || def.id == 'tft_text') {
      final isOled = def.id == 'oled_text';
      final rowMax = isOled ? 7 : 9, colMax = isOled ? 20 : 9;
      final rv = n.params['row'] ?? def.param('row')?.defaultValue;
      final cv = n.params['col'] ?? def.param('col')?.defaultValue;
      if (rv is num && (rv != rv.round() || rv < 0 || rv > rowMax)) {
        err('param_range', 'row must be from 0 to $rowMax', 'سطر باید از ۰ تا $rowMax باشد', node: n.id);
      }
      if (cv is num && (cv != cv.round() || cv < 0 || cv > colMax)) {
        err('param_range', 'col must be from 0 to $colMax', 'ستون باید از ۰ تا $colMax باشد', node: n.id);
      }
      if (isOled) {
        final av = n.params['addr'] ?? def.param('addr')?.defaultValue;
        if (av is num && av != 60 && av != 61) {
          err('param_range', 'I2C address must be 60 (0x3C) or 61 (0x3D)', 'آدرس I2C باید 60 (0x3C) یا 61 (0x3D) باشد', node: n.id);
        }
      }
    }
    if (def.id == 'imu_mpu6050') {
      final addr = n.params['addr'] ?? def.param('addr')?.defaultValue;
      if (addr is num && addr != 104 && addr != 105) {
        err('param_range', 'I2C address must be 104 (0x68) or 105 (0x69)', 'آدرس I2C باید 104 (0x68) یا 105 (0x69) باشد', node: n.id);
      }
      final ag = n.params['accel_g'] ?? def.param('accel_g')?.defaultValue;
      if (ag is num && ![2, 4, 8, 16].contains(ag)) {
        err('param_range', 'accel_g must be 2, 4, 8 or 16', 'accel_g باید ۲ یا ۴ یا ۸ یا ۱۶ باشد', node: n.id);
      }
      final gd = n.params['gyro_dps'] ?? def.param('gyro_dps')?.defaultValue;
      if (gd is num && ![250, 500, 1000, 2000].contains(gd)) {
        err('param_range', 'gyro_dps must be 250, 500, 1000 or 2000', 'gyro_dps باید ۲۵۰ یا ۵۰۰ یا ۱۰۰۰ یا ۲۰۰۰ باشد', node: n.id);
      }
    }
    if (def.id == 'esc_servo') {
      double pv(String name) {
        final x = n.params[name] ?? def.param(name)?.defaultValue;
        return x is num ? x.toDouble() : double.nan;
      }
      final lo = pv('min_us'), hi = pv('max_us'), arm = pv('arm_ms');
      if (!(lo >= 500 && hi <= 2500 && lo < hi)) {
        err('param_range', 'min_us and max_us must satisfy 500 ≤ min < max ≤ 2500', 'باید ۵۰۰ ≤ min_us < max_us ≤ ۲۵۰۰ باشد', node: n.id);
      }
      if (!(arm >= 0)) {
        err('param_range', 'arm_ms must be 0 or more', 'arm_ms باید ۰ یا بیشتر باشد', node: n.id);
      }
    }
    if (def.id == 'solenoid_pwm') {
      double pv(String name) {
        final x = n.params[name] ?? def.param(name)?.defaultValue;
        return x is num ? x.toDouble() : double.nan;
      }
      final v = pv('supply_v'), r = pv('coil_r'), ih = pv('hold_current');
      final pull = pv('pull_ms'), maxOn = pv('max_on_ms');
      if (!(v > 0) || !(r > 0) || !(ih > 0)) {
        err('param_range', 'supply_v, coil_r and hold_current must be greater than 0', 'supply_v و coil_r و hold_current باید بزرگ‌تر از ۰ باشند', node: n.id);
      } else if (ih * r > v) {
        err('param_range', 'hold current needs more than the supply voltage (duty above 100%): reduce hold_current or use a coil with lower R', 'جریان نگهداری بیشتر از ولتاژ تغذیه را می‌خواهد (دیوتی بالای ۱۰۰٪): hold_current را کم کنید یا سیم‌پیچ با R کمتر بگیرید', node: n.id);
      }
      if (!(pull >= 0) || !(maxOn > pull)) {
        err('param_range', 'max_on_ms must be greater than pull_ms (and pull_ms at least 0)', 'max_on_ms باید بزرگ‌تر از pull_ms باشد (و pull_ms حداقل ۰)', node: n.id);
      }
    }
    if (def.id == 'mpc_1') {
      for (final name in ['a', 'b', 'c']) {
        final l = parseList(n.params[name] ?? def.param(name)?.defaultValue);
        final need = name == 'a' ? 4 : 2;
        if (l == null || l.length != need) {
          err('param_range', '$name must have $need numbers', '$name باید $need عدد داشته باشد', node: n.id);
        }
      }
      final hv = n.params['horizon'] ?? def.param('horizon')?.defaultValue;
      if (hv is num && (hv != hv.round() || hv < 1 || hv > 20)) {
        err('param_range', 'horizon must be a whole number from 1 to 20', 'افق باید عدد صحیح ۱ تا ۲۰ باشد', node: n.id);
      }
      final iv = n.params['iters'] ?? def.param('iters')?.defaultValue;
      if (iv is num && (iv != iv.round() || iv < 1 || iv > 200)) {
        err('param_range', 'iters must be a whole number from 1 to 200', 'تعداد تکرار باید عدد صحیح ۱ تا ۲۰۰ باشد', node: n.id);
      }
      final lo = n.params['umin'] ?? def.param('umin')?.defaultValue;
      final hi = n.params['umax'] ?? def.param('umax')?.defaultValue;
      if (lo is num && hi is num && lo >= hi) {
        err('param_range', 'umin must be less than umax', 'umin باید کوچک‌تر از umax باشد', node: n.id);
      }
      final wqv = n.params['wq'] ?? def.param('wq')?.defaultValue;
      final wrv = n.params['wr'] ?? def.param('wr')?.defaultValue;
      if (wqv is num && wrv is num && (wqv < 0 || wrv < 0 || wqv + wrv <= 0)) {
        err('param_range', 'wq and wr must be ≥ 0 and not both 0', 'wq و wr باید ≥ ۰ باشند و هر دو صفر نباشند', node: n.id);
      }
    }
    if (def.id == 'fft_peak') {
      final nv = n.params['n'] ?? def.param('n')?.defaultValue;
      if (nv is num && (nv != nv.round() || nv < 8 || nv > 64 || (nv.round() & (nv.round() - 1)) != 0)) {
        err('param_range', 'FFT size n must be a power of 2 from 8 to 64', 'اندازهٔ FFT (n) باید توانی از ۲ بین ۸ تا ۶۴ باشد', node: n.id);
      }
    }
    if (def.id == 'goertzel') {
      final nv = n.params['n'] ?? def.param('n')?.defaultValue;
      if (nv is num && (nv != nv.round() || nv < 8 || nv > 200)) {
        err('param_range', 'window n must be a whole number from 8 to 200', 'طول پنجره n باید عدد صحیح ۸ تا ۲۰۰ باشد', node: n.id);
      }
      final fv = n.params['freq'] ?? def.param('freq')?.defaultValue;
      final stv = n.params['sample_time'] ?? def.param('sample_time')?.defaultValue;
      final ts = stv is num && stv > 0 ? stv.toDouble() : 0.01;
      if (fv is num && (fv <= 0 || fv >= 0.5 / ts)) {
        err('param_range', 'freq must be above 0 and below half the sample rate (${(0.5 / ts).toStringAsFixed(1)} Hz)', 'فرکانس باید بین ۰ و نصف نرخ نمونه‌برداری (${(0.5 / ts).toStringAsFixed(1)} هرتز) باشد', node: n.id);
      }
    }
    for (final prm in def.params) {
      final v = n.params.containsKey(prm.name) ? n.params[prm.name] : prm.defaultValue;
      switch (prm.kind) {
        case 'pin':
          final kind = PinKindX.fromJson(prm.pinType ?? 'digital');
          final code = v is num ? v.toInt() : null;
          final bp = code == null ? null : board.findPin(kind, code);
          if (bp == null) {
            err('pin_invalid', 'Pin $v is not a ${kind.name} pin on ${board.nameEn}',
                'پایه $v روی ${board.nameFa} پایه ${kind.name} معتبر نیست', node: n.id);
          } else {
            pinUsers.putIfAbsent(bp.name, () => []).add(n.id);
            if (p.lang == Lang.python && bp.kinds.contains(PinKind.spi)) {
              warn('spi_pin', '${bp.name} is an SPI bus pin on ${board.nameEn}; the SPI bus can conflict with this block',
                  'پایهٔ ${bp.name} روی ${board.nameFa} یکی از پایه‌های باس SPI است و ممکن است با این بلاک تداخل کند', node: n.id);
            }
          }
        case 'enum':
          final ok = prm.options?.any((o) => o.value == v) ?? false;
          if (!ok) {
            err('param_invalid', 'Invalid value $v for ${prm.name}', 'مقدار نامعتبر $v برای ${prm.name}', node: n.id);
          }
        case 'number':
        case 'int':
        case 'float':
          if (v is! num) {
            err('param_type', '${prm.name} must be a number', '${prm.name} باید عدد باشد', node: n.id);
          } else {
            if (prm.min != null && v < prm.min!) {
              err('param_range', '${prm.name} must be ≥ ${prm.min}', '${prm.name} باید ≥ ${prm.min} باشد', node: n.id);
            }
            if (prm.max != null && v > prm.max!) {
              err('param_range', '${prm.name} must be ≤ ${prm.max}', '${prm.name} باید ≤ ${prm.max} باشد', node: n.id);
            }
          }
        case 'bool':
          if (v is! bool) {
            err('param_type', '${prm.name} must be true/false', '${prm.name} باید درست/نادرست باشد', node: n.id);
          }
        case 'exprlist':
          final fs = splitExprs(v as String? ?? '');
          if (fs.isEmpty || fs.length > 4) {
            err('param_range', 'f needs 1 to 4 expressions separated by ;', 'f باید ۱ تا ۴ عبارت با ; جدا داشته باشد', node: n.id);
          } else {
            final pvN = parseList(n.params['p'] ?? def.param('p')?.defaultValue)?.length ?? 0;
            for (final e in fs) {
              try {
                parseExpr(e, nx: fs.length, np: pvN);
              } on ExprError catch (ex) {
                err('expr_invalid', 'Expression "$e": ${ex.en}', 'عبارت «$e»: ${ex.fa}', node: n.id);
              }
            }
          }
        case 'expr':
          final nxN = splitExprs(n.params['f'] as String? ?? def.param('f')?.defaultValue as String? ?? '').length;
          final pvN = parseList(n.params['p'] ?? def.param('p')?.defaultValue)?.length ?? 0;
          try {
            parseExpr(v as String? ?? '', nx: nxN, np: pvN);
          } on ExprError catch (ex) {
            err('expr_invalid', 'Expression "$v": ${ex.en}', 'عبارت «$v»: ${ex.fa}', node: n.id);
          }
        case 'string':
          if (def.id == 'lcd_num' && v is String && v.codeUnits.any((c) => c < 32 || c > 126)) {
            err('lcd_text', 'The LCD shows printable ASCII only', 'LCD فقط نویسه‌های ASCII قابل چاپ را نشان می‌دهد', node: n.id);
          }
        case 'list':
          final l = parseList(v);
          if (l == null) {
            err('param_type', '${prm.name} must be a list of numbers, comma-separated',
                '${prm.name} باید فهرستی از عددها با کاما باشد', node: n.id);
          } else if (def.id == 'state_space_n') {
            if (prm.name == 'b') {
              final nA = parseList(n.params['a'] ?? def.param('a')?.defaultValue);
              final nC = parseList(n.params['c'] ?? def.param('c')?.defaultValue);
              final cnt = l.length;
              if (cnt < 1 || cnt > 8) {
                err('param_range', 'state count must be 1 to 8', 'تعداد حالت‌ها باید ۱ تا ۸ باشد', node: n.id);
              }
              if (nA == null || nA.length != cnt * cnt) {
                err('param_range', 'a must have N×N = ${cnt * cnt} numbers', 'a باید N×N = ${cnt * cnt} عدد داشته باشد', node: n.id);
              }
              if (nC == null || nC.length != cnt) {
                err('param_range', 'c must have N = $cnt numbers', 'c باید N = $cnt عدد داشته باشد', node: n.id);
              }
            }
          } else if (def.id == 'observer_n' || def.id == 'lqg_n') {
            if (prm.name == 'b') {
              final cnt = l.length;
              if (cnt < 1 || cnt > 8) {
                err('param_range', 'state count must be 1 to 8', 'تعداد حالت‌ها باید ۱ تا ۸ باشد', node: n.id);
              }
              for (final name in ['a', 'c', 'l', 'k']) {
                if (def.param(name) == null) continue;
                final vec = parseList(n.params[name] ?? def.param(name)?.defaultValue);
                final need = name == 'a' ? cnt * cnt : cnt;
                if (vec == null || vec.length != need) {
                  err('param_range', '$name must have ${name == 'a' ? 'N×N = $need' : 'N = $cnt'} numbers',
                      '$name باید ${name == 'a' ? 'N×N = $need' : 'N = $cnt'} عدد داشته باشد', node: n.id);
                }
              }
            }
          } else if (def.id == 'ekf_n') {
            if (prm.name == 'xinit') {
              final nxN = splitExprs(n.params['f'] as String? ?? def.param('f')?.defaultValue as String? ?? '').length;
              final pN = parseList(n.params['pinit'] ?? def.param('pinit')?.defaultValue);
              final qN = parseList(n.params['q'] ?? def.param('q')?.defaultValue);
              if (nxN < 1 || nxN > 4) {
                err('param_range', 'EKF needs 1 to 4 states', 'EKF باید ۱ تا ۴ حالت داشته باشد', node: n.id);
              }
              if (l.length != nxN) {
                err('param_range', 'xinit must have N = $nxN numbers', 'xinit باید N = $nxN عدد داشته باشد', node: n.id);
              }
              if (pN == null || pN.length != nxN * nxN) {
                err('param_range', 'pinit must have N×N = ${nxN * nxN} numbers', 'pinit باید N×N = ${nxN * nxN} عدد داشته باشد', node: n.id);
              }
              if (qN == null || qN.length != nxN) {
                err('param_range', 'q must have N = $nxN numbers', 'q باید N = $nxN عدد داشته باشد', node: n.id);
              }
              final rv = n.params['r'] ?? def.param('r')?.defaultValue;
              if (rv is num && rv <= 0) {
                err('param_range', 'r must be > 0', 'r باید بزرگ‌تر از صفر باشد', node: n.id);
              }
            }
          } else if (def.id == 'buzzer_melody') {
            if (prm.name == 'notes' || prm.name == 'durations') {
              final other = parseList(n.params[prm.name == 'notes' ? 'durations' : 'notes'] ?? def.param(prm.name == 'notes' ? 'durations' : 'notes')?.defaultValue);
              if (other != null && other.length != l.length) {
                err('param_range', 'notes and durations must have the same length', 'notes و durations باید طول برابر داشته باشند', node: n.id);
              }
            }
            if (prm.name == 'durations' && l.any((d) => d <= 0)) {
              err('param_range', 'durations must be greater than 0 ms', 'durations باید بزرگ‌تر از ۰ میلی‌ثانیه باشد', node: n.id);
            }
          } else if (def.id == 'kalman_n') {
            if (prm.name == 'b') {
              final cnt = l.length;
              if (cnt < 1 || cnt > 8) {
                err('param_range', 'state count must be 1 to 8', 'تعداد حالت‌ها باید ۱ تا ۸ باشد', node: n.id);
              }
              for (final name in ['a', 'c', 'q', 'p0']) {
                final vec = parseList(n.params[name] ?? def.param(name)?.defaultValue);
                final need = (name == 'a' || name == 'p0') ? cnt * cnt : cnt;
                if (vec == null || vec.length != need) {
                  err('param_range', '$name must have $need numbers', '$name باید $need عدد داشته باشد', node: n.id);
                }
              }
            }
            if (prm.name == 'r' && v is num && v <= 0) {
              err('param_range', 'r must be > 0', 'r باید بزرگ‌تر از صفر باشد', node: n.id);
            }
          } else if (def.id == 'fuzzy2') {
            if (prm.name == 'ce' || prm.name == 'cd') {
              if (l.length < 2) {
                err('param_range', '${prm.name} needs at least 2 sets', '${prm.name} باید حداقل ۲ مجموعه داشته باشد', node: n.id);
              }
              for (var i = 1; i < l.length; i++) {
                if (l[i] <= l[i - 1]) {
                  err('param_range', '${prm.name} must be strictly increasing', '${prm.name} باید اکیداً صعودی باشد', node: n.id);
                  break;
                }
              }
            } else if (prm.name == 'rules') {
              final ce = parseList(n.params['ce'] ?? def.param('ce')?.defaultValue);
              final cd = parseList(n.params['cd'] ?? def.param('cd')?.defaultValue);
              if (ce == null || cd == null || l.length != ce.length * cd.length) {
                err('param_range', 'rules must have (sets of e) × (sets of de) numbers',
                    'rules باید (تعداد مجموعه‌های e) × (تعداد مجموعه‌های de) عدد داشته باشد', node: n.id);
              }
            }
          } else if (def.id == 'lookup_table') {
            final ys = parseList(n.params.containsKey('ys') ? n.params['ys'] : def.param('ys')?.defaultValue);
            if (prm.name == 'xs') {
              if (l.length < 2) {
                err('param_range', 'xs needs at least 2 points', 'xs باید حداقل ۲ نقطه داشته باشد', node: n.id);
              }
              for (var i = 1; i < l.length; i++) {
                if (l[i] <= l[i - 1]) {
                  err('param_range', 'xs must be strictly increasing', 'xs باید اکیداً صعودی باشد', node: n.id);
                  break;
                }
              }
              if (ys != null && ys.length != l.length) {
                err('param_range', 'xs and ys must have the same length', 'xs و ys باید طول برابر داشته باشند', node: n.id);
              }
            }
          }
      }
    }
    final pull = def.param('pull');
    if (pull != null && n.params['pull'] == 'down' && board.family == 'avr') {
      warn('pull_down_unsupported',
          'AVR has no internal pull-down; add an external resistor to GND',
          'AVR مقاومت pull-down داخلی ندارد؛ یک مقاومت خارجی به GND وصل کنید', node: n.id);
    }
  }

  for (final entry in pinUsers.entries) {
    if (entry.value.length > 1) {
      for (final nodeId in entry.value) {
        final others = entry.value.where((x) => x != nodeId).join(', ');
        err('pin_duplicate', 'Pin ${entry.key} is also used by $others',
            'پایه ${entry.key} همزمان توسط $others استفاده شده', node: nodeId);
      }
    }
  }

  final wired = <String>{};
  for (final w in p.wires) {
    final from = p.node(w.fromNode);
    final to = p.node(w.toNode);
    if (from == null || to == null) {
      err('wire_invalid', 'Wire connects a missing block', 'سیم به بلوک حذف‌شده وصل است');
      continue;
    }
    final fdef = defs[from.id];
    final tdef = defs[to.id];
    if (fdef == null || tdef == null) continue;
    final fp = fdef.output(w.fromPort);
    final tp = tdef.input(w.toPort);
    if (fp == null || tp == null) {
      err('port_invalid', 'Wire uses an unknown port', 'سیم به پورت ناشناخته وصل است', node: to.id);
      continue;
    }
    if (!wired.add('${to.id}.${tp.name}')) {
      err('input_multi_wire', 'Input ${tp.name} has more than one wire',
          'ورودی ${tp.name} بیش از یک سیم دارد', node: to.id);
    }
    if (!typesCompatible(fp.type, tp.type)) {
      err('type_mismatch', 'Type mismatch: ${fp.type.name} → ${tp.type.name}',
          'عدم تطابق نوع داده: ${fp.type.name} ← ${tp.type.name}', node: to.id);
    }
  }

  for (final n in p.nodes) {
    final def = defs[n.id];
    if (def == null) continue;
    for (final i in def.inputs) {
      if (!i.required || wired.contains('${n.id}.${i.name}')) continue;
      final hasFallback = def.param(i.name) != null || def.param('${i.name}_default') != null;
      if (!hasFallback) {
        err('input_missing', 'Input ${i.name} of ${def.nameEn} is not connected',
            'ورودی ${i.name} بلوک ${def.nameFa} وصل نشده است', node: n.id);
      }
    }
  }

  final topo = topoSort(p);
  for (final id in topo.cyclic) {
    err('algebraic_loop', 'Algebraic loop detected (block feeds itself)',
        'حلقه جبری: خروجی این بلوک به خودش برمی‌گردد', node: id);
  }

  return ValidationResult(d);
}
