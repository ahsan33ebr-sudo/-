/// Pin re-assignment when the board changes.
///
/// Every pin parameter of the project is checked against the new board. A pin that is still valid
/// (right kind, exists, not used by an earlier block) is kept. Any other pin is replaced by the first
/// free pin of the same kind, in board order. When no pin is free, the value is kept and reported in
/// [RemapResult.unresolved], so the validator shows the problem before any code is generated.
library;

import 'board.dart';
import 'graph.dart';
import 'model.dart';
import 'registry.dart';

class PinChange {
  final String nodeId;
  final String param;
  final dynamic from;
  final dynamic to;
  PinChange(this.nodeId, this.param, this.from, this.to);
  @override
  String toString() => '$nodeId.$param: $from -> $to';
}

class RemapResult {
  final Project project;
  final List<PinChange> changes;
  final List<({String node, String param})> unresolved;
  RemapResult(this.project, this.changes, this.unresolved);
}

RemapResult remapPins(Project p, BlockRegistry reg, BoardDef board) {
  final taken = <String>{}; // physical pin names already in use on the new board
  final changes = <PinChange>[];
  final unresolved = <({String node, String param})>[];
  final nodes = <Node>[];

  for (final n in p.nodes) {
    final def = reg.get(n.block);
    final params = Map<String, dynamic>.from(n.params);
    if (def != null) {
      for (final prm in def.params) {
        if (prm.kind != 'pin') continue;
        final kind = PinKindX.fromJson(prm.pinType ?? 'digital');
        final current = params.containsKey(prm.name) ? params[prm.name] : prm.defaultValue;
        final code = current is num ? current.toInt() : null;
        final bp = code == null ? null : board.findPin(kind, code);
        if (bp != null && !taken.contains(bp.name)) {
          taken.add(bp.name);
          continue;
        }
        BoardPin? free;
        for (final cand in board.pins) {
          if (cand.kinds.contains(kind) && !taken.contains(cand.name)) {
            free = cand;
            break;
          }
        }
        if (free == null) {
          unresolved.add((node: n.id, param: prm.name));
          continue;
        }
        taken.add(free.name);
        params[prm.name] = free.code;
        changes.add(PinChange(n.id, prm.name, current, free.code));
      }
    }
    nodes.add(Node(id: n.id, block: n.block, params: params));
  }
  return RemapResult(
    Project(boardId: board.id, lang: p.lang, nodes: nodes, wires: p.wires),
    changes,
    unresolved,
  );
}
