import 'package:sqflite/sqflite.dart';
import 'dart:convert';

/// Additive migration: existing material identity and deletion memory are retained.
Future<void> createClassroomHubTables(DatabaseExecutor db) async {
  Future<void> column(String table, String name, String declaration) async {
    final columns = await db.rawQuery('PRAGMA table_info($table)');
    if (!columns.any((row) => row['name'] == name)) {
      await db.execute('ALTER TABLE $table ADD COLUMN $name $declaration');
    }
  }

  final columns = await db.rawQuery('PRAGMA table_info(classroom_courses)');
  final migrating = !columns.any((r) => r['name'] == 'autoSave');
  await column('classroom_courses', 'autoSave', 'INTEGER NOT NULL DEFAULT 0');
  await column('classroom_courses', 'accountId', 'TEXT');
  final settings = await db.query(
    'meta',
    where: 'key=?',
    whereArgs: ['settings'],
  );
  final owner = settings.isEmpty
      ? null
      : (jsonDecode(settings.single['value'] as String)
            as Map)['classroomAccountId'];
  if (owner is String) {
    await db.update('classroom_courses', {
      'accountId': owner,
    }, where: 'accountId IS NULL');
  }
  if (migrating) {
    await db.execute(
      'UPDATE classroom_courses SET autoSave=1 WHERE enabled=1 AND firstSyncConfirmed=1 AND courseState=\'ACTIVE\'',
    );
  }
  for (final entry in {
    'remoteTitle': 'TEXT',
    'latestMetadata': 'TEXT',
    'acknowledgedVersion': 'TEXT',
    'checkedAt': 'INTEGER',
    'savedAt': 'INTEGER',
    'sourceMissing': 'INTEGER NOT NULL DEFAULT 0',
    'hasUpdate': 'INTEGER NOT NULL DEFAULT 0',
  }.entries) {
    await column('remote_items', entry.key, entry.value);
  }
  await db.execute(
    'CREATE TABLE IF NOT EXISTS classroom_posts(courseId TEXT NOT NULL REFERENCES classroom_courses(courseId) ON DELETE CASCADE,sourceItemId TEXT NOT NULL,sourceKind TEXT NOT NULL,title TEXT NOT NULL,body TEXT NOT NULL,sourceUrl TEXT,published INTEGER,dueDate TEXT,topic TEXT,PRIMARY KEY(courseId,sourceKind,sourceItemId))',
  );
  await db.execute(
    'CREATE TABLE IF NOT EXISTS classroom_occurrences(courseId TEXT NOT NULL REFERENCES classroom_courses(courseId) ON DELETE CASCADE,remoteFileId TEXT NOT NULL,sourceItemId TEXT NOT NULL,sourceKind TEXT NOT NULL,title TEXT NOT NULL,url TEXT,kind TEXT NOT NULL,metadata TEXT NOT NULL,PRIMARY KEY(courseId,remoteFileId,sourceKind,sourceItemId))',
  );
  await db.execute(
    'CREATE TABLE IF NOT EXISTS classroom_versions(id TEXT PRIMARY KEY,courseId TEXT NOT NULL REFERENCES classroom_courses(courseId) ON DELETE CASCADE,remoteFileId TEXT NOT NULL,localDocId TEXT NOT NULL,versionKey TEXT NOT NULL,savedAt INTEGER NOT NULL,UNIQUE(courseId,remoteFileId,versionKey))',
  );
  await db.execute(
    'CREATE TABLE IF NOT EXISTS classroom_activity(id INTEGER PRIMARY KEY AUTOINCREMENT,courseId TEXT NOT NULL REFERENCES classroom_courses(courseId) ON DELETE CASCADE,remoteFileId TEXT NOT NULL,status TEXT NOT NULL,error TEXT,localDocId TEXT,metadata TEXT,created INTEGER NOT NULL)',
  );
}
