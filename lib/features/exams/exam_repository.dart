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
    final rows = await store.db.query('exams', orderBy: 'date ASC, time ASC');
    return rows.map(Exam.fromMap).toList();
  }

  Future<Exam?> examById(String id) async {
    final rows = await store.db.query(
      'exams',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Exam.fromMap(rows.first);
  }

  Future<void> saveExam(Exam exam) => store.lock.synchronized(() async {
    final title = exam.subject.trim();
    final date = DateTime.tryParse(exam.date);
    if (title.isEmpty ||
        title.length > 80 ||
        date == null ||
        date.toIso8601String().substring(0, 10) != exam.date ||
        (exam.room?.length ?? 0) > 80 ||
        (exam.time != null &&
            !RegExp(r'^(?:[01]\d|2[0-3]):[0-5]\d$').hasMatch(exam.time!))) {
      throw const FormatException('Check the exam name, date, time and room.');
    }
    await store.db.transaction((tx) async {
      if (exam.subjectId != null) await store.checkSubject(tx, exam.subjectId!);
      await tx.insert('exams', {
        ...exam.toMap(),
        'subject': title,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
    store.changed(domain: StoreChangeDomain.exams);
  });

  Future<void> deleteExam(String id) => store.lock.synchronized(() async {
    await store.db.delete('exams', where: 'id=?', whereArgs: [id]);
    store.changed(domain: StoreChangeDomain.exams);
  });
}
