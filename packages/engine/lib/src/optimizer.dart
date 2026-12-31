/// Block-count optimiser: rewrites a project into a smaller project that
/// behaves the same, so the generated firmware is lighter.
///
/// Passes (repeated until nothing changes):
///  * bypass   - a `gain` with factor 1 is removed and its input is wired straight on.
///  * merge    - two identical pure blocks (same block, same parameters, same inputs)
///               become one; the duplicate's consumers are rewired to the keeper.
///  * dead     - blocks whose outputs never reach an effect (an actuator, a pin
///               output, a link sender or a block without outputs) are removed.
///
/// Only blocks that are known to be side-effect free and stateless are merged.
/// [checkEquivalence] (equivalence.dart) confirms the result by simulation.
library;

import 'dart:convert';

import 'board.dart';
import 'codegen_cpp.dart';
import 'graph.dart';
import 'ir.dart';
import 'model.dart';
import 'registry.dart';
import 'validator.dart';

/// One change made by the optimiser.
class OptimizeStep {
  /// bypass | merge | dead
  final String pass;
  final String nodeId;
  final String detail;
  const OptimizeStep(this.pass, this.nodeId, this.detail);

  @override
  String toString() => '[$pass] $nodeId: $detail';
}

/// Result of [optimizeProject]. [before] is the input, [after] the reduced project.
class OptimizeResult {
  final Project before;
  final Project after;
  final List<OptimizeStep> steps;

  /// Size of the generated C++ in bytes (0 when code generation is not possible).
  final int codeBytesBefore;
  final int codeBytesAfter;

  /// False when the reduced project would not validate although the original did;
  /// in that case [after] is the original project unchanged.
  final bool accepted;

  /// Why the reduction was rejected (validator messages); null when accepted.
  final String? rejectReason;

  const OptimizeResult({
    required this.before,
    required this.after,
    required this.steps,
    required this.codeBytesBefore,
    required this.codeBytesAfter,
    required this.accepted,
    this.rejectReason,
  });

  int get blocksBefore => before.nodes.length;
  int get blocksAfter => after.nodes.length;
  bool get changed => steps.isNotEmpty && accepted;
}

/// A block whose output depends only on its inputs and parameters (no state,
/// no hardware access, no timing). Only these may be merged.
bool isPureBlock(BlockDefinition def, Lang lang) {
  final tpl = def.code[lang];
  if (tpl == null) return false;
  if (def.sim.type == 'io' || def.sim.type == 'sensor' || def.sim.type == 'actuator') return false;
  if (def.sim.type == 'link' || def.sim.type == 'clock' || def.sim.type == 'timer') return false;
  if (def.outputs.isEmpty) return false;
  if ((tpl.state ?? const <String>[]).isNotEmpty) return false;
  if (tpl.meta?['timing'] == 'self') return false;
  if (def.sampleTime > 0) return false;
  const hardware = ['millis', 'micros', 'random', 'pulseIn', 'analogRead', 'digitalRead', 'read(', 'delay'];
  final code = [tpl.loop ?? '', tpl.expr ?? '', tpl.setup ?? ''].join(' ');
  for (final w in hardware) {
    if (code.contains(w)) return false;
  }
  return true;
}

/// A block that must be kept because it has an effect outside the graph.
/// Link blocks and the one-pin receiver are kept too: they are the interface
/// to another board, so removing an unused one would break the pairing.
bool isRootBlock(BlockDefinition def) {
  if (def.outputs.isEmpty) return true;
  if (def.sim.type == 'actuator') return true;
  if (def.sim.type == 'io' && def.sim.params['dir'] == 'out') return true;
  if (def.sim.type == 'link') return true;
  if (def.id == 'bitpack_rx') return true;
  return false;
}

int _codeBytes(Project p, BlockRegistry reg, BoardDef board) {
  try {
    return generateCpp(buildIR(p, reg, board)).length;
  } catch (_) {
    return 0;
  }
}

Project _copy(Project p) => Project(
      boardId: p.boardId,
      lang: p.lang,
      nodes: List<Node>.of(p.nodes),
      wires: List<Wire>.of(p.wires),
    );

/// Parameters with defaults filled in, so `{}` and an explicit default compare equal.
String _normalisedParams(Node node, BlockDefinition def) {
  final m = <String, dynamic>{};
  for (final prm in def.params) {
    m[prm.name] = node.params.containsKey(prm.name) ? node.params[prm.name] : prm.defaultValue;
  }
  final keys = m.keys.toList()..sort();
  return jsonEncode({for (final k in keys) k: m[k]});
}

Project _bypassIdentity(Project p, BlockRegistry reg, List<OptimizeStep> steps) {
  var cur = p;
  for (final node in List<Node>.of(cur.nodes)) {
    final def = reg.get(node.block);
    if (def == null || def.id != 'gain') continue;
    final k = node.params.containsKey('k') ? node.params['k'] : def.param('k')?.defaultValue;
    if (k is! num || k != 1) continue;
    final incoming = cur.wires.where((w) => w.toNode == node.id).toList();
    if (incoming.length != 1 || incoming.single.toPort != 'in') continue;
    final src = incoming.single;
    final outgoing = cur.wires.where((w) => w.fromNode == node.id).toList();
    final rewired = [
      for (final w in cur.wires)
        if (w.toNode != node.id && w.fromNode != node.id) w,
      for (final w in outgoing)
        Wire(fromNode: src.fromNode, fromPort: src.fromPort, toNode: w.toNode, toPort: w.toPort),
    ];
    cur = Project(
      boardId: cur.boardId,
      lang: cur.lang,
      nodes: cur.nodes.where((n) => n.id != node.id).toList(),
      wires: rewired,
    );
    steps.add(OptimizeStep('bypass', node.id, 'gain of 1 removed; ${outgoing.length} connection(s) rewired'));
  }
  return cur;
}

Project _mergeDuplicates(Project p, BlockRegistry reg, List<OptimizeStep> steps) {
  final topo = topoSort(p);
  if (topo.cyclic.isNotEmpty) return p;
  final canonical = <String, String>{};
  final seen = <String, String>{};
  final removed = <String>{};

  for (final node in topo.order) {
    final def = reg.get(node.block);
    if (def == null || !isPureBlock(def, p.lang)) continue;
    final ins = <String>[
      for (final w in p.wires)
        if (w.toNode == node.id) '${w.toPort}<-${canonical[w.fromNode] ?? w.fromNode}.${w.fromPort}',
    ]..sort();
    final key = '${def.id}|${_normalisedParams(node, def)}|${ins.join(',')}';
    final keeper = seen[key];
    if (keeper == null) {
      seen[key] = node.id;
    } else {
      canonical[node.id] = keeper;
      removed.add(node.id);
      steps.add(OptimizeStep('merge', node.id, 'same as $keeper (${def.id}); duplicate removed'));
    }
  }
  if (removed.isEmpty) return p;

  final wires = <Wire>[];
  final seenWire = <String>{};
  for (final w in p.wires) {
    if (removed.contains(w.toNode)) continue;
    final from = canonical[w.fromNode] ?? w.fromNode;
    final nw = Wire(fromNode: from, fromPort: w.fromPort, toNode: w.toNode, toPort: w.toPort);
    final k = '${nw.fromNode}.${nw.fromPort}>${nw.toNode}.${nw.toPort}';
    if (seenWire.add(k)) wires.add(nw);
  }
  return Project(
    boardId: p.boardId,
    lang: p.lang,
    nodes: p.nodes.where((n) => !removed.contains(n.id)).toList(),
    wires: wires,
  );
}

Project _removeDead(Project p, BlockRegistry reg, List<OptimizeStep> steps) {
  final live = <String>{};
  final stack = <String>[];
  for (final n in p.nodes) {
    final def = reg.get(n.block);
    if (def == null || hasExternalEffect(def, p.lang)) {
      live.add(n.id);
      stack.add(n.id);
    }
  }
  while (stack.isNotEmpty) {
    final id = stack.removeLast();
    for (final w in p.wires) {
      if (w.toNode == id && live.add(w.fromNode)) stack.add(w.fromNode);
    }
  }
  final dead = [for (final n in p.nodes) if (!live.contains(n.id)) n];
  if (dead.isEmpty) return p;
  for (final n in dead) {
    steps.add(OptimizeStep('dead', n.id, '${n.block} has no effect on any output; removed'));
  }
  return Project(
    boardId: p.boardId,
    lang: p.lang,
    nodes: p.nodes.where((n) => live.contains(n.id)).toList(),
    wires: p.wires.where((w) => live.contains(w.fromNode) && live.contains(w.toNode)).toList(),
  );
}

/// Hardware-facing calls. A block whose code uses one of these (in the loop or
/// the expression) may change something outside the graph, even when no output
/// is wired to anything.
const _effectTokens = [
  'digitalWrite', 'analogWrite', 'ledcWrite', 'rgbLedWrite', 'tone(', 'noTone',
  'Serial', 'Wire.', 'SPI.', 'print', 'write(', '.show(', 'attach', 'begin(',
];

/// True when removing [def] could change the program's behaviour outside the
/// graph: root blocks, clocks that drive their own pin, any block with setup
/// code (it configures hardware), and any block whose code writes to hardware.
/// Unknown blocks count as having an effect.
bool hasExternalEffect(BlockDefinition def, Lang lang) {
  if (isRootBlock(def)) return true;
  if (def.sim.type == 'clock' || def.sim.type == 'timer') return true;
  final tpl = def.code[lang];
  if (tpl == null) return true;
  if ((tpl.setup ?? '').trim().isNotEmpty) return true;
  final code = [tpl.loop ?? '', tpl.expr ?? ''].join(' ');
  for (final w in _effectTokens) {
    if (code.contains(w)) return true;
  }
  return false;
}

/// Reduces [input] to an equivalent project with fewer blocks.
///
/// If the reduced project does not validate while the original does, the
/// original is returned with [OptimizeResult.accepted] set to false.
OptimizeResult optimizeProject(Project input, BlockRegistry reg, BoardDef board) {
  final steps = <OptimizeStep>[];
  var cur = _copy(input);
  for (var round = 0; round < 50; round++) {
    final before = steps.length;
    cur = _bypassIdentity(cur, reg, steps);
    cur = _mergeDuplicates(cur, reg, steps);
    cur = _removeDead(cur, reg, steps);
    if (steps.length == before) break;
  }

  final inputOk = validate(input, reg, board).ok;
  final outputOk = validate(cur, reg, board).ok;
  if (inputOk && !outputOk) {
    final why = validate(cur, reg, board).errors.map((d) => d.messageEn).join('; ');
    return OptimizeResult(
      before: input,
      after: input,
      steps: steps,
      codeBytesBefore: _codeBytes(input, reg, board),
      codeBytesAfter: _codeBytes(input, reg, board),
      accepted: false,
      rejectReason: why,
    );
  }

  return OptimizeResult(
    before: input,
    after: cur,
    steps: steps,
    codeBytesBefore: _codeBytes(input, reg, board),
    codeBytesAfter: _codeBytes(cur, reg, board),
    accepted: true,
  );
}
