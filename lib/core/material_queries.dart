import 'package:sqflite/sqflite.dart';
import 'models.dart';

class MaterialQueries {
  final Database db;
  const MaterialQueries(this.db);

  /// Normalized title matching happens before pagination. Bounded SQL batches
  /// avoid retaining the whole corpus for a sparse favorites query.
  Future<List<DataRow>> page({
    String? subjectId,
    String? type,
    bool favorites = false,
    int limit = 60,
    int offset = 0,
    String sort = 'added',
    String titleQuery = '',
  }) async {
    if (limit < 1 || offset < 0) {
      throw const FormatException('Invalid material page.');
    }
    final where = ['m.deletedUntil IS NULL'];
    final args = <Object?>[];
    if (subjectId != null) {
      where.add('m.subjectId=?');
      args.add(subjectId);
    }
    if (type != null) {
      where.add('m.type=?');
      args.add(type);
    }
    if (favorites) where.add('m.favorite=1');
    final order = favorites
        ? 's.normalized,s.id,m.favorited DESC'
        : switch (sort) {
            'title' => 'm.title COLLATE NOCASE',
            'opened' => 'm.opened DESC',
            'size' => 'm.size DESC',
            'type' => 'm.type,m.title COLLATE NOCASE',
            _ => 'm.added DESC',
          };
    final select =
        'SELECT m.*,s.name AS subjectName,EXISTS(SELECT 1 FROM remote_items r WHERE r.localDocId=m.id AND r.newFlag=1) AS syncNew FROM materials m JOIN subjects s ON s.id=m.subjectId WHERE ${where.join(' AND ')} ORDER BY $order,m.id';
    final query = normalize(titleQuery);
    if (query.isEmpty) {
      return db.rawQuery('$select LIMIT ? OFFSET ?', [...args, limit, offset]);
    }
    return db.transaction((tx) async {
      final matches = <DataRow>[];
      var skipped = 0;
      for (var scan = 0; ; scan += 128) {
        final batch = await tx.rawQuery('$select LIMIT 128 OFFSET ?', [
          ...args,
          scan,
        ]);
        for (final row in batch) {
          if (!normalize(row['title'] as String).contains(query)) continue;
          if (skipped++ < offset) continue;
          matches.add(row);
          if (matches.length == limit) return matches;
        }
        if (batch.length < 128) return matches;
      }
    });
  }
}
