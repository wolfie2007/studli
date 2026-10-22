import 'package:sqflite/sqflite.dart';

/// Dependency ordered durable tables. Derived search data is cloned for merge;
/// account credentials never belong in portable archives.
const generationTables = [
  'meta',
  'subjects',
  'materials',
  'pages',
  'tokens',
  'provenance',
  'timetable_terms',
  'timetable_classes',
  'timetable_overrides',
  'timetable_breaks',
  'exams',
  'exam_provenance',
  'classroom_courses',
  'remote_items',
  'classroom_posts',
  'classroom_occurrences',
  'classroom_versions',
  'classroom_activity',
  'page_extractions',
];

Future<void> createOwnedTables(DatabaseExecutor db) async {
  await db.execute(
    'CREATE TABLE IF NOT EXISTS exams(id TEXT PRIMARY KEY,subjectId TEXT REFERENCES subjects(id) ON DELETE SET NULL,subject TEXT NOT NULL,date TEXT NOT NULL,time TEXT,room TEXT)',
  );
  await db.execute('CREATE INDEX IF NOT EXISTS exams_date ON exams(date,time)');
  await db.execute(
    'CREATE TABLE IF NOT EXISTS exam_provenance(sourceKey TEXT PRIMARY KEY,localId TEXT NOT NULL REFERENCES exams(id) ON DELETE CASCADE)',
  );
  await db.execute(
    'CREATE TABLE IF NOT EXISTS classroom_sync_leases(courseId TEXT PRIMARY KEY,owner TEXT NOT NULL,expiresAt INTEGER NOT NULL)',
  );
  await db.execute(
    'CREATE TABLE IF NOT EXISTS page_extractions(materialId TEXT NOT NULL REFERENCES materials(id) ON DELETE CASCADE,page INTEGER NOT NULL,status TEXT NOT NULL,errorCode TEXT,attempt INTEGER NOT NULL DEFAULT 1,source TEXT NOT NULL,revision INTEGER NOT NULL,retryable INTEGER NOT NULL DEFAULT 1,indexVersion INTEGER NOT NULL DEFAULT 1,PRIMARY KEY(materialId,page))',
  );
}
