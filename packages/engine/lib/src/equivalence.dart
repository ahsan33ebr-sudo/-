/// Equivalence checker: runs two projects in the simulator with the same
/// virtual inputs and compares what they do. Used to prove that an optimised
/// project (see optimizer.dart) behaves like the original.
///
/// Compared at every step:
///  * digital pin levels, PWM duty, servo angles, tone frequencies
///  * the 1-pin link values (bitpack) and multi-board link values
///  * every output of every block that exists in both projects (same id)
library;

import 'board.dart';
import 'graph.dart';
import 'registry.dart';
import 'simulator.dart';

/// Result of [checkEquivalence].
class EquivalenceReport {
  /// True when no difference was found over the whole run.
  final bool equivalent;

  /// Number of simulated steps that were compared.
  final int stepsCompared;

  /// First differences found (at most [maxMismatches]).
  final List<String> mismatches;

  /// Set when one of the projects could not be simulated at all.
  final String? error;

  const EquivalenceReport({
    required this.equivalent,
    required this.stepsCompared,
    required this.mismatches,
    this.error,
  });

  @override
  String toString() => equivalent
      ? 'equivalent over $stepsCompared steps'
      : 'NOT equivalent: ${error ?? mismatches.join('; ')}';
}

const int maxMismatches = 10;
const double _tol = 1e-9;

bool _sameNum(Object? a, Object? b) {
  if (a is bool || b is bool) return a == b;
  if (a is num && b is num) return (a - b).abs() <= _tol;
  return a == b;
}

void _compareMaps<K>(String what, Map<K, Object?> a, Map<K, Object?> b, int t, List<String> out) {
  final keys = {...a.keys, ...b.keys};
  for (final k in keys) {
    if (!_sameNum(a[k], b[k])) {
      out.add('t=${t}ms $what[$k]: ${a[k]} vs ${b[k]}');
      if (out.length >= maxMismatches) return;
    }
  }
}

/// Runs [a] and [b] for [durationMs] in steps of [dtMs].
///
/// [drive], if given, is called before each step with the current time and the
/// virtual inputs of each simulator, so both see exactly the same stimulus.
EquivalenceReport checkEquivalence(
  Project a,
  Project b,
  BlockRegistry reg,
  BoardDef board, {
  int durationMs = 2000,
  int dtMs = 1,
  void Function(int tMs, SimInputs inputs)? drive,
}) {
  final Simulator sa;
  final Simulator sb;
  try {
    sa = Simulator.create(a, reg, board);
    sb = Simulator.create(b, reg, board);
  } on SimulationError catch (e) {
    return EquivalenceReport(equivalent: false, stepsCompared: 0, mismatches: const [], error: e.message);
  }

  final common = [for (final n in a.nodes) if (b.nodes.any((m) => m.id == n.id)) n.id];
  final mismatches = <String>[];
  var steps = 0;

  for (var t = 0; t <= durationMs; t += dtMs) {
    if (drive != null) {
      drive(t, sa.inputs);
      drive(t, sb.inputs);
    }
    if (t > 0) {
      sa.step(dtMs);
      sb.step(dtMs);
    }
    steps++;

    _compareMaps('pin', sa.pinLevels, sb.pinLevels, t, mismatches);
    _compareMaps('pwm', sa.pwmDuty, sb.pwmDuty, t, mismatches);
    _compareMaps('servo', sa.servoAngle, sb.servoAngle, t, mismatches);
    _compareMaps('tone', sa.toneHz, sb.toneHz, t, mismatches);
    _compareMaps('bitwire', sa.bitWire, sb.bitWire, t, mismatches);
    _compareMaps('linkOut', sa.linkOut, sb.linkOut, t, mismatches);
    if (mismatches.length >= maxMismatches) break;

    for (final id in common) {
      final oa = sa.outputs[id] ?? const <String, Object>{};
      final ob = sb.outputs[id] ?? const <String, Object>{};
      _compareMaps('$id', oa, ob, t, mismatches);
      if (mismatches.length >= maxMismatches) break;
    }
    if (mismatches.length >= maxMismatches) break;
  }

  return EquivalenceReport(
    equivalent: mismatches.isEmpty,
    stepsCompared: steps,
    mismatches: mismatches,
  );
}
