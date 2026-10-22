import 'dart:convert';
import 'package:sqflite/sqflite.dart';

/// Compatibility bridge for old JSON settings. Reading and merging within the
/// SQLite write transaction prevents stale foreground/background maps winning.
class SettingsRepository {
  final Database db;
  SettingsRepository(this.db);

  Future<Map<String, Object?>> update(Map<String, Object?> patch) =>
      db.transaction((tx) => updateIn(tx, patch));

  Future<Map<String, Object?>> updateIn(
    DatabaseExecutor tx,
    Map<String, Object?> patch,
  ) async {
    final rows = await tx.query(
      'meta',
      where: 'key=?',
      whereArgs: ['settings'],
    );
    final current = rows.isEmpty
        ? <String, Object?>{}
        : Map<String, Object?>.from(
            jsonDecode(rows.single['value'] as String) as Map,
          );
    current.addAll(patch);
    final revisions = await tx.query(
      'meta',
      where: 'key=?',
      whereArgs: ['settingsRevision'],
    );
    final revision = revisions.isEmpty
        ? 0
        : jsonDecode(revisions.single['value'] as String) as int;
    for (final entry in {
      'settings': current,
      'settingsRevision': revision + 1,
    }.entries) {
      await tx.insert('meta', {
        'key': entry.key,
        'value': jsonEncode(entry.value),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    return current;
  }
}
