/// Parses a list parameter (kind 'list'): a comma-separated string such as "0, 10, 20" or a JSON list.
/// Returns null when the value is empty or any item is not a finite number.
List<double>? parseList(Object? v) {
  final items = <double>[];
  if (v is List) {
    for (final e in v) {
      if (e is! num) return null;
      items.add(e.toDouble());
    }
  } else if (v is String) {
    for (final part in v.split(',')) {
      final t = part.trim();
      if (t.isEmpty) continue;
      final d = double.tryParse(t);
      if (d == null || d.isNaN || d.isInfinite) return null;
      items.add(d);
    }
  } else {
    return null;
  }
  return items.isEmpty ? null : items;
}
