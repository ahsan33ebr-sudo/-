/// Safe arithmetic expressions for nonlinear models (used by the EKF block).
///
/// Only these tokens are accepted: numbers, x0..x3 (states), u (input), p0..p7 (constants),
/// pi, the operators + - * / ^, parentheses, and the functions sin, cos, sqrt, abs, exp.
/// Anything else is a parse error, so no free text ever reaches the generated C++.
library;

import 'dart:math' as math;

class ExprError implements Exception {
  ExprError(this.en, this.fa);
  final String en;
  final String fa;
  @override
  String toString() => en;
}

sealed class Ex {
  const Ex();
}

class ExNum extends Ex {
  const ExNum(this.v);
  final double v;
}

class ExX extends Ex {
  const ExX(this.i);
  final int i;
}

class ExU extends Ex {
  const ExU();
}

class ExP extends Ex {
  const ExP(this.i);
  final int i;
}

class ExNeg extends Ex {
  const ExNeg(this.a);
  final Ex a;
}

class ExBin extends Ex {
  const ExBin(this.op, this.a, this.b);
  final String op; // + - * / ^
  final Ex a;
  final Ex b;
}

class ExCall extends Ex {
  const ExCall(this.fn, this.a);
  final String fn; // sin cos sqrt abs exp
  final Ex a;
}

const _functions = {'sin', 'cos', 'sqrt', 'abs', 'exp'};

/// Parses [src] for a model with [nx] states, [np] constants and an input u.
/// Throws [ExprError] on any unknown token or structural error.
Ex parseExpr(String src, {required int nx, required int np}) {
  final p = _Parser(src, nx, np);
  final e = p.parseAll();
  return e;
}

/// Evaluates an expression. [x] are the states, [u] the input, [pv] the constants.
double evalExpr(Ex e, List<double> x, double u, List<double> pv) => switch (e) {
      ExNum(:final v) => v,
      ExX(:final i) => x[i],
      ExU() => u,
      ExP(:final i) => pv[i],
      ExNeg(:final a) => -evalExpr(a, x, u, pv),
      ExBin(:final op, :final a, :final b) => switch (op) {
          '+' => evalExpr(a, x, u, pv) + evalExpr(b, x, u, pv),
          '-' => evalExpr(a, x, u, pv) - evalExpr(b, x, u, pv),
          '*' => evalExpr(a, x, u, pv) * evalExpr(b, x, u, pv),
          '/' => evalExpr(a, x, u, pv) / evalExpr(b, x, u, pv),
          _ => math.pow(evalExpr(a, x, u, pv), evalExpr(b, x, u, pv)).toDouble(),
        },
      ExCall(:final fn, :final a) => switch (fn) {
          'sin' => math.sin(evalExpr(a, x, u, pv)),
          'cos' => math.cos(evalExpr(a, x, u, pv)),
          'sqrt' => math.sqrt(evalExpr(a, x, u, pv)),
          'abs' => evalExpr(a, x, u, pv).abs(),
          _ => math.exp(evalExpr(a, x, u, pv)),
        },
    };

/// C++ source for an expression. Uses x[i] for states, u for the input and literal constants.
String exprToC(Ex e, List<double> pv) => switch (e) {
      ExNum(:final v) => _cNum(v),
      ExX(:final i) => 'x[$i]',
      ExU() => 'u',
      ExP(:final i) => '(${_cNum(pv[i])})',
      ExNeg(:final a) => '(-${exprToC(a, pv)})',
      ExBin(:final op, :final a, :final b) => op == '^'
          ? 'pow(${exprToC(a, pv)}, ${exprToC(b, pv)})'
          : '(${exprToC(a, pv)} $op ${exprToC(b, pv)})',
      ExCall(:final fn, :final a) => '${fn == 'abs' ? 'fabs' : fn}(${exprToC(a, pv)})',
    };

/// Python 3 form of an expression. Same meaning as [exprToC]: states are x[i] (a list),
/// the input is u, constants are literal numbers. Functions other than abs come from `math`
/// (the Python generator always imports it).
String exprToPy(Ex e, List<double> pv) => switch (e) {
      ExNum(:final v) => _pyNum(v),
      ExX(:final i) => 'x[$i]',
      ExU() => 'u',
      ExP(:final i) => '(${_pyNum(pv[i])})',
      ExNeg(:final a) => '(-${exprToPy(a, pv)})',
      ExBin(:final op, :final a, :final b) => op == '^'
          ? '(${exprToPy(a, pv)} ** ${exprToPy(b, pv)})'
          : '(${exprToPy(a, pv)} $op ${exprToPy(b, pv)})',
      ExCall(:final fn, :final a) => fn == 'abs'
          ? 'abs(${exprToPy(a, pv)})'
          : 'math.$fn(${exprToPy(a, pv)})',
    };

String _pyNum(double d) {
  if (d.isNaN || d.isInfinite) throw ExprError('constant is not finite', 'ثابت باید عدد محدود باشد');
  if (d == d.roundToDouble() && d.abs() < 1e15) return '${d.toInt()}.0';
  return d.toString();
}

String _cNum(double d) {
  if (d.isNaN || d.isInfinite) throw ExprError('constant is not finite', 'ثابت باید عدد محدود باشد');
  if (d == d.roundToDouble() && d.abs() < 1e15) return '${d.toInt()}.0';
  return d.toString();
}

class _Parser {
  _Parser(this.src, this.nx, this.np) : _toks = _tokenize(src);
  final String src;
  final int nx;
  final int np;
  final List<String> _toks;
  int _pos = 0;

  static List<String> _tokenize(String s) {
    final out = <String>[];
    var i = 0;
    while (i < s.length) {
      final c = s[i];
      if (c == ' ' || c == '\t') {
        i++;
        continue;
      }
      if ('+-*/^()'.contains(c)) {
        out.add(c);
        i++;
        continue;
      }
      if (RegExp(r'[0-9.]').hasMatch(c)) {
        final m = RegExp(r'^(\d+\.?\d*|\.\d+)').firstMatch(s.substring(i));
        if (m == null) throw ExprError('bad number', 'عدد نامعتبر');
        out.add(m.group(0)!);
        i += m.group(0)!.length;
        continue;
      }
      if (RegExp(r'[A-Za-z_]').hasMatch(c)) {
        final m = RegExp(r'^[A-Za-z_][A-Za-z0-9_]*').firstMatch(s.substring(i))!;
        out.add(m.group(0)!);
        i += m.group(0)!.length;
        continue;
      }
      throw ExprError("character '$c' is not allowed", 'نویسهٔ «$c» مجاز نیست');
    }
    return out;
  }

  String? get _peek => _pos < _toks.length ? _toks[_pos] : null;

  String _next() {
    if (_pos >= _toks.length) throw ExprError('unexpected end', 'عبارت ناقص است');
    return _toks[_pos++];
  }

  Ex parseAll() {
    if (_toks.isEmpty) throw ExprError('empty expression', 'عبارت خالی است');
    final e = _expr();
    if (_pos != _toks.length) throw ExprError('unexpected "${_peek}"', 'نماد اضافی «${_peek}»');
    return e;
  }

  Ex _expr() {
    var a = _term();
    while (_peek == '+' || _peek == '-') {
      final op = _next();
      a = ExBin(op, a, _term());
    }
    return a;
  }

  Ex _term() {
    var a = _unary();
    while (_peek == '*' || _peek == '/') {
      final op = _next();
      a = ExBin(op, a, _unary());
    }
    return a;
  }

  Ex _unary() {
    if (_peek == '-') {
      _next();
      return ExNeg(_unary());
    }
    return _power();
  }

  Ex _power() {
    final a = _atom();
    if (_peek == '^') {
      _next();
      return ExBin('^', a, _unary()); // right-associative
    }
    return a;
  }

  Ex _atom() {
    final t = _next();
    if (t == '(') {
      final e = _expr();
      if (_next() != ')') throw ExprError('missing )', 'پرانتز بسته نشده');
      return e;
    }
    if (RegExp(r'^[0-9.]').hasMatch(t)) {
      final v = double.tryParse(t);
      if (v == null) throw ExprError('bad number $t', 'عدد نامعتبر $t');
      return ExNum(v);
    }
    if (t == 'pi') return ExNum(math.pi);
    if (t == 'u') return const ExU();
    final xm = RegExp(r'^x(\d+)$').firstMatch(t);
    if (xm != null) {
      final i = int.parse(xm.group(1)!);
      if (i >= nx) throw ExprError('state x$i does not exist (states: 0..${nx - 1})', 'حالت x$i وجود ندارد (حالت‌ها: ۰ تا ${nx - 1})');
      return ExX(i);
    }
    final pm = RegExp(r'^p(\d+)$').firstMatch(t);
    if (pm != null) {
      final i = int.parse(pm.group(1)!);
      if (i >= np) throw ExprError('constant p$i does not exist (constants: 0..${np - 1})', 'ثابت p$i وجود ندارد (ثابت‌ها: ۰ تا ${np - 1})');
      return ExP(i);
    }
    if (_functions.contains(t)) {
      if (_next() != '(') throw ExprError('$t needs ( )', '$t باید با پرانتز بیاید');
      final a = _expr();
      if (_next() != ')') throw ExprError('missing ) after $t', 'پرانتز بعد از $t بسته نشده');
      return ExCall(t, a);
    }
    throw ExprError('unknown name "$t"', 'نام ناشناخته «$t»');
  }
}

/// Splits a semicolon-separated list of expressions (kind 'exprlist'), dropping empty items.
List<String> splitExprs(String s) => s.split(';').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
