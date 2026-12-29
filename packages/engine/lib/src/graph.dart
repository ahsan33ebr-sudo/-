/// Project graph: block instances (nodes) and wires between ports.
library;

import 'model.dart';

class Node {
  final String id;
  final String block;
  final Map<String, dynamic> params;
  Node({required this.id, required this.block, this.params = const {}});

  factory Node.fromJson(Map<String, dynamic> j) => Node(
        id: j['id'] as String,
        block: j['block'] as String,
        params: Map<String, dynamic>.from(j['params'] as Map? ?? {}),
      );

  Map<String, dynamic> toJson() => {'id': id, 'block': block, 'params': params};
}

class Wire {
  final String fromNode;
  final String fromPort;
  final String toNode;
  final String toPort;
  Wire({required this.fromNode, required this.fromPort, required this.toNode, required this.toPort});

  factory Wire.fromJson(Map<String, dynamic> j) {
    final from = j['from'] as List;
    final to = j['to'] as List;
    return Wire(
      fromNode: from[0] as String,
      fromPort: from[1] as String,
      toNode: to[0] as String,
      toPort: to[1] as String,
    );
  }

  Map<String, dynamic> toJson() => {
        'from': [fromNode, fromPort],
        'to': [toNode, toPort],
      };
}

class Project {
  final String boardId;
  final Lang lang;
  final List<Node> nodes;
  final List<Wire> wires;
  Project({required this.boardId, required this.lang, required this.nodes, this.wires = const []});

  factory Project.fromJson(Map<String, dynamic> j) => Project(
        boardId: j['board'] as String,
        lang: LangX.fromJson(j['lang'] as String? ?? 'cpp'),
        nodes: (j['nodes'] as List).map((e) => Node.fromJson(e as Map<String, dynamic>)).toList(),
        wires: (j['wires'] as List? ?? []).map((e) => Wire.fromJson(e as Map<String, dynamic>)).toList(),
      );

  Map<String, dynamic> toJson() => {
        'board': boardId,
        'lang': lang.name,
        'nodes': nodes.map((n) => n.toJson()).toList(),
        'wires': wires.map((w) => w.toJson()).toList(),
      };

  Node? node(String id) {
    for (final n in nodes) {
      if (n.id == id) return n;
    }
    return null;
  }
}

class TopoResult {
  /// Nodes in execution order (sources first). Only valid when [cyclic] is empty.
  final List<Node> order;

  /// Ids of nodes that belong to, or depend on, an algebraic loop.
  final List<String> cyclic;
  TopoResult(this.order, this.cyclic);
}

/// Kahn's algorithm. Wires that point at unknown nodes are ignored here (the
/// validator reports them separately). Stable: ties keep project order.
TopoResult topoSort(Project p) {
  final ids = p.nodes.map((n) => n.id).toList();
  final index = {for (var i = 0; i < ids.length; i++) ids[i]: i};
  final indeg = List<int>.filled(ids.length, 0);
  final adj = List.generate(ids.length, (_) => <int>[]);
  for (final w in p.wires) {
    final a = index[w.fromNode];
    final b = index[w.toNode];
    if (a == null || b == null) continue;
    adj[a].add(b);
    indeg[b]++;
  }
  final done = List<bool>.filled(ids.length, false);
  final order = <Node>[];
  while (true) {
    var next = -1;
    for (var i = 0; i < ids.length; i++) {
      if (!done[i] && indeg[i] == 0) {
        next = i;
        break;
      }
    }
    if (next < 0) break;
    done[next] = true;
    order.add(p.nodes[next]);
    for (final b in adj[next]) {
      indeg[b]--;
    }
  }
  final cyclic = <String>[];
  for (var i = 0; i < ids.length; i++) {
    if (!done[i]) cyclic.add(ids[i]);
  }
  return TopoResult(order, cyclic);
}
