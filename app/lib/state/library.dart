import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// One project saved by the user. [json] is the full multi-board project text.
class SavedProject {
  const SavedProject({required this.id, required this.name, required this.savedAt, required this.json});

  final String id;
  final String name;
  final DateTime savedAt;
  final String json;

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'saved_at': savedAt.toIso8601String(),
        'json': json,
      };

  static SavedProject? fromMap(Map<String, dynamic> m) {
    final id = m['id'];
    final name = m['name'];
    final savedAt = DateTime.tryParse(m['saved_at'] as String? ?? '');
    final json = m['json'];
    if (id is! String || name is! String || savedAt == null || json is! String) return null;
    return SavedProject(id: id, name: name, savedAt: savedAt, json: json);
  }
}

/// Named projects kept in the browser / device storage, so a project can be
/// kept, reopened later, or replaced by a new one without losing it.
class ProjectLibrary {
  ProjectLibrary(this.prefs);

  final SharedPreferences prefs;

  static const prefKey = 'microblock.library.v1';

  /// Newest first.
  List<SavedProject> list() {
    final raw = prefs.getString(prefKey);
    if (raw == null) return [];
    try {
      final items = (jsonDecode(raw) as List)
          .map((e) => SavedProject.fromMap(e as Map<String, dynamic>))
          .whereType<SavedProject>()
          .toList();
      items.sort((a, b) => b.savedAt.compareTo(a.savedAt));
      return items;
    } catch (_) {
      return [];
    }
  }

  /// Saves [json] under [name]. A new entry gets a fresh id; [id] overwrites an existing entry.
  SavedProject save(String name, String json, {String? id}) {
    final clean = name.trim().isEmpty ? 'Project' : name.trim();
    final entry = SavedProject(
      id: id ?? DateTime.now().microsecondsSinceEpoch.toRadixString(36),
      name: clean,
      savedAt: DateTime.now(),
      json: json,
    );
    final items = list().where((e) => e.id != entry.id).toList()..add(entry);
    _write(items);
    return entry;
  }

  void delete(String id) {
    _write(list().where((e) => e.id != id).toList());
  }

  void rename(String id, String name) {
    final clean = name.trim();
    if (clean.isEmpty) return;
    _write([
      for (final e in list())
        if (e.id == id) SavedProject(id: e.id, name: clean, savedAt: e.savedAt, json: e.json) else e,
    ]);
  }

  void _write(List<SavedProject> items) {
    prefs.setString(prefKey, jsonEncode([for (final e in items) e.toMap()]));
  }
}
