/// Intermediate representation: blocks in execution order, with every
/// placeholder already resolved for the target language.
library;

import 'board.dart';
import 'expr.dart';
import 'graph.dart';
import 'listparam.dart';
import 'model.dart';
import 'registry.dart';
import 'template.dart';

class IRNode {
  final Node node;
  final BlockDefinition def;
  final String prefix;

  /// Sampling period in ms, or null when the block runs every loop().
  final int? sampleMs;

  /// True when the template manages its own timing (no engine guard).
  final bool selfTimed;
  final List<String> declarations;
  final List<String> includes;
  final List<String> state;
  final List<String> setup;
  final List<String> loop;

  IRNode({
    required this.node,
    required this.def,
    required this.prefix,
    required this.sampleMs,
    required this.selfTimed,
    required this.declarations,
    this.includes = const [],
    required this.state,
    required this.setup,
    required this.loop,
  });
}

class IRProgram {
  final BoardDef board;
  final Lang lang;
  final List<IRNode> nodes;
  IRProgram({required this.board, required this.lang, required this.nodes});
}

/// Sanitised C/Python identifier prefix for a node id.
String identifierFor(String id) {
  var s = id.replaceAll(RegExp(r'[^A-Za-z0-9_]'), '_');
  if (s.isEmpty || RegExp(r'^[0-9]').hasMatch(s)) s = 'n$s';
  return s;
}

/// Renders a parameter value as a literal for the C++ target.
String cppLiteral(dynamic v, String kind) {
  if (kind == 'list') {
    final l = parseList(v);
    if (l == null) throw StateError('Invalid list $v');
    return '{${l.map(_cppFloat).join(', ')}}';
  }
  if (v is bool) return v ? 'true' : 'false';
  if (v is String) return '"${v.replaceAll(r'\', r'\\').replaceAll('"', r'\"')}"';
  if (v is num) {
    if (kind == 'pin' || kind == 'int') return v.toInt().toString();
    final d = v.toDouble();
    if (d == d.roundToDouble() && d.abs() < 1e15) return '${d.toInt()}.0';
    return d.toString();
  }
  throw StateError('Cannot render literal $v');
}

/// Renders a parameter value as a literal for the Python target (Python 3 on an SBC).
String pyLiteral(dynamic v, String kind) {
  if (kind == 'list') {
    final l = parseList(v);
    if (l == null) throw StateError('Invalid list $v');
    return '[${l.map(_cppFloat).join(', ')}]';
  }
  if (v is bool) return v ? 'True' : 'False';
  if (v is String) return '"${v.replaceAll(r'\', r'\\').replaceAll('"', r'\"')}"';
  if (v is num) {
    if (kind == 'pin' || kind == 'int') return v.toInt().toString();
    final d = v.toDouble();
    if (d == d.roundToDouble() && d.abs() < 1e15) return '${d.toInt()}.0';
    return d.toString();
  }
  throw StateError('Cannot render literal $v');
}

/// Literal for the target language of [lang].
String literalFor(dynamic v, String kind, Lang lang) =>
    lang == Lang.python ? pyLiteral(v, kind) : cppLiteral(v, kind);

String _cppFloat(double d) => (d == d.roundToDouble() && d.abs() < 1e15) ? '${d.toInt()}.0' : d.toString();

String _zeroFor(DataType t, Lang lang) => lang == Lang.python
    ? switch (t) {
        DataType.boolT => 'False',
        DataType.intT => '0',
        DataType.floatT || DataType.doubleT || DataType.anyT => '0.0',
        DataType.stringT => '""',
      }
    : switch (t) {
        DataType.boolT => 'false',
        DataType.intT => '0',
        DataType.floatT || DataType.doubleT || DataType.anyT => '0.0',
        DataType.stringT => '""',
      };

/// Builds the IR. The caller must validate first; this throws on any
/// inconsistency it cannot represent.
IRProgram buildIR(Project p, BlockRegistry reg, BoardDef board) {
  final topo = topoSort(p);
  if (topo.cyclic.isNotEmpty) {
    throw StateError('Algebraic loop involving ${topo.cyclic.join(', ')}');
  }
  final wireTo = <String, Wire>{for (final w in p.wires) '${w.toNode}.${w.toPort}': w};
  final nodes = <IRNode>[];

  for (final node in topo.order) {
    final def = reg.get(node.block);
    if (def == null) throw StateError('Unknown block ${node.block}');
    final tpl = def.code[p.lang];
    if (tpl == null) throw StateError('${def.id} has no ${p.lang.name} template');
    final prefix = identifierFor(node.id);
    final vars = <String, String>{'prefix': prefix};

    for (final o in def.outputs) {
      vars['out_${o.name}'] = '${prefix}_${o.name}';
    }
    if (def.outputs.isNotEmpty) {
      vars['out'] = vars['out_${def.outputs.first.name}']!;
    }

    for (final i in def.inputs) {
      final w = wireTo['${node.id}.${i.name}'];
      String expr;
      if (w != null) {
        expr = '${identifierFor(w.fromNode)}_${w.fromPort}';
      } else {
        final fallback = def.param(i.name) ?? def.param('${i.name}_default');
        expr = fallback == null
            ? '0'
            : literalFor(node.params.containsKey(fallback.name) ? node.params[fallback.name] : fallback.defaultValue,
                fallback.kind, p.lang);
      }
      vars['in_${i.name}'] = expr;
    }

    final enumParams = <String>[];
    for (final prm in def.params) {
      final v = node.params.containsKey(prm.name) ? node.params[prm.name] : prm.defaultValue;
      if (prm.kind == 'exprlist' || prm.kind == 'expr') {
        final render = p.lang == Lang.python ? exprToPy : exprToC;
        final pv = parseList(node.params['p'] ?? def.param('p')?.defaultValue) ?? const <double>[];
        if (prm.kind == 'exprlist') {
          final fs = splitExprs(v as String? ?? '');
          vars['${prm.name}_n'] = '${fs.length}';
          for (var k = 0; k < 4; k++) {
            vars['${prm.name}_$k'] = k < fs.length
                ? render(parseExpr(fs[k], nx: fs.length, np: pv.length), pv)
                : '0.0';
          }
        } else {
          final fsRaw = node.params['f'] ?? def.param('f')?.defaultValue;
          final nx = splitExprs(fsRaw as String? ?? '').length;
          vars[prm.name] = render(parseExpr(v as String? ?? '', nx: nx, np: pv.length), pv);
        }
      } else if (prm.kind == 'enum') {
        final opt = prm.options?.where((o) => o.value == v).firstOrNull;
        if (opt == null) throw StateError('Invalid ${prm.name}=$v for ${def.id}');
        final code = opt.code[p.lang.name];
        if (code == null) throw StateError('Option $v of ${def.id}.${prm.name} has no ${p.lang.name} code');
        vars[prm.name] = code;
        opt.code.forEach((k, val) {
          if (k != p.lang.name) vars['${prm.name}.$k'] = val;
        });
        enumParams.add(prm.name);
      } else {
        vars[prm.name] = literalFor(v, prm.kind, p.lang);
        if (prm.kind == 'list') vars['${prm.name}_n'] = '${parseList(v)?.length ?? 0}';
      }
    }

    // Enum code patterns may reference input expressions as {port}.
    for (final name in enumParams) {
      for (final key in vars.keys.toList()) {
        if (key != name && !key.startsWith('$name.')) continue;
        var val = vars[key]!;
        for (final i in def.inputs) {
          val = val.replaceAll('{${i.name}}', vars['in_${i.name}']!);
        }
        vars[key] = val;
      }
    }

    final samplePrm = def.param('sample_time');
    final seconds = samplePrm != null
        ? ((node.params['sample_time'] ?? samplePrm.defaultValue) as num).toDouble()
        : def.sampleTime;
    final ms = (seconds * 1000).round();
    final sampleMs = ms > 0 ? ms : null;
    vars['sample_ms'] = '${ms}';
    final selfTimed = tpl.meta?['timing'] == 'self';
    final needsTimer = sampleMs != null || selfTimed;

    final decl = <String>[];
    final py = p.lang == Lang.python;
    for (final o in def.outputs) {
      decl.add(py
          ? '${prefix}_${o.name} = ${_zeroFor(o.type, p.lang)}'
          : '${o.type.cpp} ${prefix}_${o.name} = ${_zeroFor(o.type, p.lang)};');
    }
    if (needsTimer) decl.add(py ? '${prefix}_t = 0' : 'unsigned long ${prefix}_t = 0;');

    final where = 'block ${node.id} (${def.id})';
    List<String> resolveAll(Iterable<String>? lines) =>
        (lines ?? const <String>[]).map((l) => resolveTemplate(l, vars, where: where)).toList();

    final loopBody = tpl.loop == null ? <String>[] : [resolveTemplate(tpl.loop!, vars, where: where)];
    final setupBody = tpl.setup == null ? <String>[] : [resolveTemplate(tpl.setup!, vars, where: where)];

    nodes.add(IRNode(
      node: node,
      def: def,
      prefix: prefix,
      sampleMs: selfTimed ? null : sampleMs,
      selfTimed: selfTimed,
      declarations: decl,
      includes: resolveAll(tpl.includes),
      state: resolveAll(tpl.state),
      setup: setupBody.where((s) => s.isNotEmpty).toList(),
      loop: loopBody.where((s) => s.isNotEmpty).toList(),
    ));
  }
  return IRProgram(board: board, lang: p.lang, nodes: nodes);
}
