import 'package:sqflite/sqflite.dart';
import '../../core/library_store.dart';
import 'exam_models.dart';

class ExamRepository {
  final LibraryStore store;
  ExamRepository(this.store);

  static Future<void> ensureTable(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS exams(
        id TEXT PRIMARY KEY,
        subjectId TEXT REFERENCES subjects(id) ON DELETE SET NULL,
        subject TEXT NOT NULL,
        date TEXT NOT NULL,
        time TEXT,
        room TEXT
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS exams_date ON exams(date, time)',
    );
  }

  Future<List<Exam>> upcomingExams({int limit = 8}) async {
    await ensureTable(store.db);
    final today = DateTime.now().toIso8601String().substring(0, 10);
    final rows = await store.db.query(
      'exams',
      where: 'date >= ?',
      whereArgs: [today],
      orderBy: 'date ASC, time ASC',
      limit: limit,
    );
    return rows.map(Exam.fromMap).toList();
  }

  Future<List<Exam>> allExams() async {
    await ensureTable(store.db);
    final rows = await store.db.query(
      'exams',
      orderBy: 'date ASC, time ASC',
    );
    return rows.map(Exam.fromMap).toList();
  }

  Future<Exam?> examById(String id) async {
    await ensureTable(store.db);
    final rows = await store.db.query(
      'exams',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Exam.fromMap(rows.first);
  }

  Future<void> saveExam(Exam exam) async {
    await ensureTable(store.db);
    await store.db.insert(
      'exams',
      exam.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteExam(String id) async {
    await ensureTable(store.db);
    await store.db.delete(
      'exams',
      where: 'id = ?',
      whereArgs: [id],
    );
  }
}
