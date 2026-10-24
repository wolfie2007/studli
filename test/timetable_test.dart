import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/features/timetable/timetable_csv.dart';
import 'package:study_library/features/timetable/timetable_models.dart';
import 'package:study_library/features/timetable/timetable_occurrences.dart';
import 'package:study_library/features/timetable/timetable_repository.dart';

TimetableClass _cls({
  String id = 'c',
  int day = 1,
  int startMin = 510,
  int endMin = 590,
  String weeks = 'all',
  String title = 'Class',
  String room = '',
}) => TimetableClass(<String, Object?>{
  'id': id,
  'termId': 't',
  'subjectId': null,
  'title': title,
  'room': room,
  'teacher': '',
  'day': day,
  'startMin': startMin,
  'endMin': endMin,
  'kind': 'lecture',
  'weeks': weeks,
});

TimetableTerm _term(int? start, int? end) => TimetableTerm(<String, Object?>{
  'id': 't',
  'name': 'Term',
  'startDay': start,
  'endDay': end,
  'active': 1,
});

TimetableOccurrence _occ(
  int day,
  int start,
  int end, {
  bool cancelled = false,
}) => TimetableOccurrence(
  day: day,
  entry: _cls(day: day, startMin: start, endMin: end),
  startMin: start,
  endMin: end,
  room: '',
  cancelled: cancelled,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('timetable csv', () {
    test('rejects invalid twelve-hour clock input before conversion', () {
      for (final time in ['00am', '00pm', '13am', '13pm', '23am', '23pm']) {
        final parsed = parseTimetableCsv(
          'day,start,end,subject\nMon,$time,23:59,Invalid',
        );
        expect(parsed.rows, isEmpty, reason: time);
        expect(parsed.problems, isNotEmpty, reason: time);
      }
    });

    test('parses aliases, 12-hour times and A/B week patterns', () {
      final result = parseTimetableCsv('''
Here is the timetable your assistant produced:
```csv
Day,Start Time,End,Class,Room,Instructor,Session Type,Weeks
Monday,8:30 am,10:00 am,Data Structures,C-204,Dr Rao,Lecture,All
Wed,13:00,14:30,Algorithms,Lab 3,,Lab,week A
```
Please import it.
''');
      expect(result.ok, isTrue);
      expect(result.rows, hasLength(2));
      expect(result.duplicates, 0);
      final first = result.rows.first;
      expect(first.day, 1);
      expect(first.startMin, 510);
      expect(first.endMin, 600);
      expect(first.title, 'Data Structures');
      expect(first.room, 'C-204');
      expect(first.teacher, 'Dr Rao');
      expect(first.kind, 'lecture');
      expect(first.weeks, 'all');
      final second = result.rows.last;
      expect(second.day, 3);
      expect(second.startMin, 780);
      expect(second.endMin, 870);
      expect(second.room, 'Lab 3');
      expect(second.teacher, '');
      expect(second.kind, 'lab');
      expect(second.weeks, 'odd');
      expect(result.hasAlternatingWeeks, isTrue);
      expect(result.subjects, ['Data Structures', 'Algorithms']);
    });

    test('detects semicolon and tab delimiters', () {
      final semicolon = parseTimetableCsv(
        'day;start;end;subject;room\nMon;09:00;10:00;Physics;A1\n',
      );
      expect(semicolon.rows.single.title, 'Physics');
      expect(semicolon.rows.single.room, 'A1');
      final tab = parseTimetableCsv(
        'day\tstart\tend\tsubject\nTue\t11:00\t12:00\tChemistry\n',
      );
      expect(tab.rows.single.title, 'Chemistry');
      expect(tab.rows.single.day, 2);
    });

    test('keeps valid rows and reports each problem it drops', () {
      final result = parseTimetableCsv('''
day,start,end,subject,room,teacher,type,weeks
Mon,08:00,09:00,Maths,C1,,lecture,all
Funday,09:00,10:00,Bad day,,,lecture,all
Tue,09:00,08:00,Backwards,,,lecture,all
Tue,0900,1000,,C1,,lecture,all
Tue,09:00,10:00,No pattern,C1,,lecture,sometimes
Tue,badtime,10:00,No start,C1,,lecture,all
''');
      expect(result.rows, hasLength(1));
      expect(result.rows.single.title, 'Maths');
      expect(result.problems, hasLength(5));
      expect(result.problems.every((problem) => problem.line > 1), isTrue);
    });

    test('drops duplicates and counts them', () {
      final result = parseTimetableCsv('''
day,start,end,subject,room,teacher,type,weeks
Mon,08:00,09:00,Maths,C1,,lecture,all
Mon,08:00,09:00,Maths,C1,,lecture,all
''');
      expect(result.rows, hasLength(1));
      expect(result.duplicates, 1);
    });

    test('reads a combined start range when there is no end column', () {
      final result = parseTimetableCsv(
        'day,start,subject\nMon,08:30-09:50,Physics\n',
      );
      expect(result.rows.single.startMin, 510);
      expect(result.rows.single.endMin, 590);
    });

    test('prompt embeds a bell schedule only when periods are supplied', () {
      final withPeriods = aiTimetablePrompt(periodStarts: ['08:30', '09:30']);
      expect(
        withPeriods,
        contains('day,start,end,subject,room,teacher,type,weeks'),
      );
      expect(withPeriods, contains('P1 = 08:30'));
      expect(withPeriods, contains('P2 = 09:30'));
      final plain = aiTimetablePrompt();
      expect(plain, isNot(contains('P1 =')));
    });

    test('returns a single problem when no header is found', () {
      final result = parseTimetableCsv('just some prose\nand more prose');
      expect(result.ok, isFalse);
      expect(result.rows, isEmpty);
      expect(result.problems, hasLength(1));
      expect(result.problems.single.line, 0);
    });
  });

  group('timetable occurrences', () {
    final start = epochDayOf(DateTime(2026, 1, 5));

    test('a room reads as a place, not as a countdown', () {
      // "D-1" on its own looks like "day minus one" (V7).
      expect(timetableRoomLabel('D-1'), 'Room D-1');
      expect(timetableRoomLabel('Lab 3'), 'Room Lab 3');
      expect(timetableRoomLabel(''), 'Room not set');
      final occurrence = TimetableOccurrence(
        day: start,
        entry: _cls(day: 1, room: 'D-1'),
        startMin: 510,
        endMin: 590,
        room: 'D-1',
      );
      expect(occurrence.roomLabel, 'Room D-1');
      expect(occurrence.roomMissing, isFalse);
    });

    test('anchor date really is a Monday', () {
      expect(timetableWeekday(start), 1);
    });

    test('expands the window and sorts by day then start', () {
      final occurrences = timetableOccurrences(
        term: _term(start, start + 119),
        classes: [
          _cls(id: 'a', day: 3, startMin: 600, endMin: 660, title: 'Wed'),
          _cls(id: 'b', day: 1, startMin: 510, endMin: 590, title: 'Mon'),
        ],
        fromDay: start,
        toDay: start + 6,
      );
      expect(occurrences, hasLength(2));
      expect(occurrences.first.day, start);
      expect(occurrences.first.entry.title, 'Mon');
      expect(occurrences.last.day, start + 2);
    });

    test('honours odd and even weeks from the term start', () {
      final occurrences = timetableOccurrences(
        term: _term(start, start + 119),
        classes: [
          _cls(
            id: 'odd',
            day: 1,
            startMin: 480,
            endMin: 540,
            weeks: 'odd',
            title: 'Odd',
          ),
          _cls(
            id: 'even',
            day: 1,
            startMin: 510,
            endMin: 570,
            weeks: 'even',
            title: 'Even',
          ),
        ],
        fromDay: start,
        toDay: start + 20,
      );
      final odd = occurrences.where((o) => o.entry.title == 'Odd').toList();
      final even = occurrences.where((o) => o.entry.title == 'Even').toList();
      expect(odd.map((o) => o.day), [start, start + 14]);
      expect(even.map((o) => o.day), [start + 7]);
    });

    test('applies breaks and cancel/move overrides', () {
      final occurrences = timetableOccurrences(
        term: _term(start, start + 119),
        classes: [
          _cls(
            id: 'c1',
            day: 1,
            startMin: 480,
            endMin: 540,
            title: 'Cancelled',
          ),
          _cls(id: 'c2', day: 3, startMin: 600, endMin: 660, title: 'Moved'),
          _cls(id: 'c3', day: 5, startMin: 540, endMin: 600, title: 'Holiday'),
        ],
        breaks: [
          TimetableBreak(<String, Object?>{
            'id': 'b',
            'termId': 't',
            'fromDay': start + 4,
            'toDay': start + 6,
            'label': 'Break',
          }),
        ],
        overrides: [
          TimetableOverride(<String, Object?>{
            'id': 'o1',
            'classId': 'c1',
            'day': start,
            'action': 'cancel',
            'room': null,
            'startMin': null,
            'endMin': null,
          }),
          TimetableOverride(<String, Object?>{
            'id': 'o2',
            'classId': 'c2',
            'day': start + 2,
            'action': 'move',
            'room': 'B2',
            'startMin': 720,
            'endMin': 780,
          }),
        ],
        fromDay: start,
        toDay: start + 6,
      );
      expect(occurrences, hasLength(2));
      expect(occurrences.first.cancelled, isTrue);
      expect(occurrences.first.entry.title, 'Cancelled');
      expect(occurrences.last.entry.title, 'Moved');
      expect(occurrences.last.startMin, 720);
      expect(occurrences.last.room, 'B2');
      expect(occurrences.last.moved, isTrue);
    });

    test('next and current occurrence skip cancelled classes', () {
      final occurrences = [
        _occ(0, 480, 540, cancelled: true),
        _occ(0, 600, 660),
        _occ(1, 480, 540),
      ];
      expect(
        nextTimetableOccurrence(occurrences, day: 0, minute: 0)!.startMin,
        600,
      );
      expect(
        currentTimetableOccurrence(occurrences, day: 0, minute: 630)!.startMin,
        600,
      );
      expect(
        currentTimetableOccurrence(occurrences, day: 0, minute: 30),
        isNull,
      );
      expect(nextTimetableOccurrence(occurrences, day: 2, minute: 0), isNull);
    });
  });

  group('timetable store', () {
    late Directory directory;
    late LibraryStore store;

    setUpAll(sqfliteFfiInit);
    setUp(() async {
      directory = await Directory.systemTemp.createTemp(
        'study-library-timetable',
      );
      store = LibraryStore(directory, factory: databaseFactoryFfi);
      await store.initialize();
    });
    tearDown(() async {
      await store.db.close();
      await directory.delete(recursive: true);
    });

    test('migrates a version 4 database to the current schema', () async {
      const id = '00000000-0000-4000-8000-000000000000';
      final root = await Directory.systemTemp.createTemp(
        'study-library-legacy',
      );
      addTearDown(() => root.delete(recursive: true));
      final generation = Directory(p.join(root.path, 'generations', id));
      await generation.create(recursive: true);
      await Directory(p.join(generation.path, 'files')).create(recursive: true);
      await File(p.join(root.path, 'active')).writeAsString(id);
      final legacy = await databaseFactoryFfi.openDatabase(
        p.join(generation.path, 'library.db'),
        options: OpenDatabaseOptions(
          version: 4,
          onCreate: (db, _) async {
            await db.execute(
              'CREATE TABLE meta(key TEXT PRIMARY KEY,value TEXT NOT NULL)',
            );
            await db.execute(
              "CREATE TABLE subjects(id TEXT PRIMARY KEY,name TEXT NOT NULL,semester TEXT NOT NULL DEFAULT '',normalized TEXT NOT NULL,sort INTEGER NOT NULL,cover TEXT NOT NULL DEFAULT 'paper',UNIQUE(normalized,semester))",
            );
            await db.execute(
              "CREATE TABLE materials(id TEXT PRIMARY KEY,subjectId TEXT NOT NULL,type TEXT NOT NULL,title TEXT NOT NULL,filename TEXT NOT NULL,details TEXT NOT NULL,body TEXT NOT NULL,fileId TEXT,size INTEGER NOT NULL,hash TEXT NOT NULL,added INTEGER NOT NULL,modified INTEGER NOT NULL,opened INTEGER,favorite INTEGER NOT NULL DEFAULT 0,favorited INTEGER,revision INTEGER NOT NULL DEFAULT 1,page INTEGER NOT NULL DEFAULT 1,state TEXT NOT NULL,indexed INTEGER NOT NULL DEFAULT 0,total INTEGER NOT NULL DEFAULT 0,deletedUntil INTEGER,document TEXT NOT NULL DEFAULT '{}')",
            );
          },
        ),
      );
      await legacy.close();
      final migrated = LibraryStore(root, factory: databaseFactoryFfi);
      await migrated.initialize();
      addTearDown(migrated.db.close);
      expect(await migrated.db.getVersion(), 9);
      final names = (await migrated.db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table' AND name LIKE 'timetable_%'",
      )).map((row) => row['name'] as String).toSet();
      expect(names, {
        'timetable_terms',
        'timetable_classes',
        'timetable_overrides',
        'timetable_breaks',
      });
      expect(
        names,
        isNot(contains('classroom_courses')),
        reason:
            'classroom tables only exist on a fresh create, so their '
            'absence proves the version 4 database was upgraded in place',
      );
      // The content hash Classroom matching needs is added in place (CS3).
      final columns = (await migrated.db.rawQuery(
        'PRAGMA table_info(materials)',
      )).map((row) => row['name'] as String).toSet();
      expect(columns, contains('md5'));
    });

    test('imports classes, creates subjects and reads occurrences', () async {
      final repository = TimetableRepository(store);
      final parsed = parseTimetableCsv('''
day,start,end,subject,room,teacher,type,weeks
Mon,08:30,09:50,Data Structures,C-204,Dr Rao,lecture,all
Wed,10:00,11:00,Algorithms,Lab 3,,lab,all
''');
      final start = epochDayOf(DateTime(2026, 1, 5));
      final summary = await repository.importClasses(
        termName: 'Semester 1',
        startDay: start,
        endDay: start + 119,
        rows: parsed.rows,
      );
      expect(summary.classes, 2);
      expect(summary.subjectsCreated, 2);
      final classes = await repository.classes(termId: summary.termId);
      expect(classes.map((c) => c.title), ['Data Structures', 'Algorithms']);
      expect(classes.every((c) => c.subjectId != null), isTrue);
      final subjects = await store.subjects();
      expect(
        subjects.map((s) => s.name),
        containsAll(['Data Structures', 'Algorithms']),
      );
      expect((await repository.activeTerm())!.id, summary.termId);

      final occurrences = await repository.occurrences(
        fromDay: start,
        toDay: start + 6,
      );
      expect(occurrences, hasLength(2));
      expect(occurrences.first.entry.title, 'Data Structures');

      final again = await repository.importClasses(
        termName: 'Semester 1',
        startDay: start,
        endDay: start + 119,
        rows: parsed.rows,
      );
      expect(again.termId, summary.termId);
      expect(again.subjectsCreated, 0);
      expect(await repository.classes(termId: again.termId), hasLength(2));
    });

    test(
      'real dated cancellation affects one occurrence and reminder only',
      () async {
        final repo = TimetableRepository(store);
        final term = await repo.saveTerm(name: 'Dates');
        final day = epochDayOf(DateTime(2026, 10, 26));
        final id = await repo.saveClass(
          termId: term,
          title: 'Math',
          day: 1,
          startMin: 600,
          endMin: 660,
        );
        await repo.setOverride(classId: id, epochDay: day, action: 'cancel');
        final events = await repo.occurrences(fromDay: day, toDay: day + 7);
        expect(events.first.cancelled, isTrue);
        expect(events.last.cancelled, isFalse);
        final reminders = await repo.reminderPayload(
          now: DateTime(2026, 10, 26, 8),
          days: 7,
        );
        expect(reminders.map((r) => r['day']), [day + 7]);
        await repo.clearOverride(classId: id, day: day);
        expect(
          (await repo.occurrences(fromDay: day, toDay: day)).single.cancelled,
          isFalse,
        );
      },
    );

    test('multi-day write rolls every row back on an insert failure', () async {
      final repo = TimetableRepository(store);
      final term = await repo.saveTerm(name: 'Batch');
      await store.db.execute(
        "CREATE TRIGGER reject_wednesday BEFORE INSERT ON timetable_classes WHEN NEW.day=3 BEGIN SELECT RAISE(ABORT, 'injected'); END",
      );
      final rows = [
        for (final day in [1, 3, 5])
          TimetableDraftRow(
            day: day,
            startMin: 600,
            endMin: 660,
            title: 'Atomic',
          ),
      ];
      await expectLater(
        repo.saveClassBatch(termId: term, rows: rows),
        throwsA(anything),
      );
      expect(await repo.classes(), isEmpty);
      await store.db.execute('DROP TRIGGER reject_wednesday');
      await repo.saveClassBatch(termId: term, rows: rows);
      expect((await repo.classes()).map((c) => c.day), [1, 3, 5]);
    });

    test(
      'reminder safety horizon extends beyond fourteen days and sixty entries',
      () async {
        final repo = TimetableRepository(store);
        final term = await repo.saveTerm(name: 'Dense');
        for (var index = 0; index < 3; index++) {
          await repo.saveClassBatch(
            termId: term,
            rows: [
              for (var day = 1; day <= 7; day++)
                TimetableDraftRow(
                  day: day,
                  startMin: 600 + index * 120,
                  endMin: 660 + index * 120,
                  title: 'Daily',
                ),
            ],
          );
        }
        final plan = await repo.reminderPayload(now: DateTime(2026, 10, 26, 8));
        expect(plan.length, greaterThan(60));
        expect(
          plan.last['day'] as int,
          greaterThan(epochDayOf(DateTime(2026, 10, 26)) + 28),
        );
      },
    );

    test('saves, overrides and clears a class', () async {
      final repository = TimetableRepository(store);
      final termId = await repository.saveTerm(name: 'T1');
      final classId = await repository.saveClass(
        termId: termId,
        title: 'Maths',
        day: 2,
        startMin: 540,
        endMin: 600,
        room: 'R1',
      );
      await repository.setOverride(
        classId: classId,
        epochDay: epochDayOf(DateTime(2026, 10, 27)),
        action: 'cancel',
      );
      expect((await repository.overrides()).single.action, 'cancel');
      await repository.setOverride(
        classId: classId,
        epochDay: epochDayOf(DateTime(2026, 10, 27)),
        action: 'move',
        startMin: 660,
        endMin: 720,
        room: 'R2',
      );
      final moved = (await repository.overrides()).single;
      expect(moved.action, 'move');
      expect(moved.startMin, 660);
      expect(moved.room, 'R2');
      await repository.clearOverride(
        classId: classId,
        day: epochDayOf(DateTime(2026, 10, 27)),
      );
      expect(await repository.overrides(), isEmpty);
      await repository.deleteClass(classId);
      expect(await repository.classes(termId: termId), isEmpty);
    });

    test('rejects invalid class data and keeps the store intact', () async {
      final repository = TimetableRepository(store);
      final termId = await repository.saveTerm(name: 'T');
      await expectLater(
        repository.saveClass(
          termId: termId,
          title: '   ',
          day: 1,
          startMin: 600,
          endMin: 660,
        ),
        throwsA(isA<FormatException>()),
      );
      await expectLater(
        repository.saveClass(
          termId: termId,
          title: 'X',
          day: 0,
          startMin: 600,
          endMin: 660,
        ),
        throwsA(isA<FormatException>()),
      );
      await expectLater(
        repository.saveClass(
          termId: termId,
          title: 'X',
          day: 1,
          startMin: 700,
          endMin: 660,
        ),
        throwsA(isA<FormatException>()),
      );
      await expectLater(
        repository.saveClass(
          termId: 'missing',
          title: 'X',
          day: 1,
          startMin: 600,
          endMin: 660,
        ),
        throwsA(isA<FormatException>()),
      );
      await expectLater(
        repository.saveClass(
          id: 'ghost',
          termId: termId,
          title: 'X',
          day: 1,
          startMin: 600,
          endMin: 660,
        ),
        throwsA(isA<FormatException>()),
      );
      expect(await repository.classes(termId: termId), isEmpty);
    });

    test('notifies the timetable listener on change', () async {
      var ticks = 0;
      store.timetableNotifier.addListener(() => ticks++);
      final repository = TimetableRepository(store);
      await repository.saveTerm(name: 'T');
      expect(ticks, 1);
    });

    test('reminder settings validate and persist', () async {
      final repository = TimetableRepository(store);
      expect(repository.remindersEnabled, isTrue);
      expect(repository.leadMinutes, timetableDefaultLead);
      await repository.setRemindersEnabled(false);
      expect(repository.remindersEnabled, isFalse);
      await repository.setLeadMinutes(30);
      expect(repository.leadMinutes, 30);
      await expectLater(
        repository.setLeadMinutes(7),
        throwsA(isA<FormatException>()),
      );
      await repository.setPausedUntil(epochDayOf(DateTime(2026, 3, 1)));
      expect(repository.pausedOn(epochDayOf(DateTime(2026, 2, 1))), isTrue);
      expect(repository.pausedOn(epochDayOf(DateTime(2026, 4, 1))), isFalse);
    });

    test('plans reminders with the lead time and honours pause', () async {
      final repository = TimetableRepository(store);
      final start = epochDayOf(DateTime(2026, 1, 5));
      await repository.importClasses(
        termName: 'Semester 1',
        startDay: start,
        endDay: start + 119,
        rows: const [
          TimetableDraftRow(
            day: 1,
            startMin: 510,
            endMin: 590,
            title: 'Data Structures',
            room: 'C-204',
          ),
        ],
      );
      final now = DateTime(2026, 1, 5, 8, 0);
      final plan = await repository.reminderPayload(now: now, days: 14);
      expect(plan, hasLength(3));
      final first = plan.first;
      expect(first['title'], 'Data Structures');
      expect(first['room'], 'C-204');
      expect(first['lead'], timetableDefaultLead);
      expect(
        DateTime.fromMillisecondsSinceEpoch(first['at'] as int),
        DateTime(2026, 1, 5, 8, 15),
      );
      expect(
        DateTime.fromMillisecondsSinceEpoch(first['start'] as int),
        DateTime(2026, 1, 5, 8, 30),
      );
      expect((plan[1]['at'] as int) > (first['at'] as int), isTrue);
      final afterLead = await repository.reminderPayload(
        now: DateTime(2026, 1, 5, 8, 20), days: 0,
      );
      expect(afterLead.single['id'], first['id'],
        reason: 'Keep the live occurrence so a start-time snooze survives refresh');
      expect(afterLead.single['endMin'], 590);
      expect(DateTime.fromMillisecondsSinceEpoch(afterLead.single['end'] as int),
        DateTime(2026, 1, 5, 9, 50));
      expect(await repository.reminderPayload(
        now: DateTime(2026, 1, 5, 9, 50), days: 0,
      ), isEmpty);
      expect(
        await repository.reminderPayload(now: now, limit: 1),
        hasLength(1),
      );
      await repository.setRemindersEnabled(false);
      expect(await repository.reminderPayload(now: now, days: 14), isEmpty);
    });

    test(
      'reminders carry wall-clock fields so a timezone change keeps the local time',
      () async {
        final repository = TimetableRepository(store);
        final start = epochDayOf(DateTime(2026, 1, 5));
        await repository.importClasses(
          termName: 'Semester 1',
          startDay: start,
          endDay: start + 119,
          rows: const [
            TimetableDraftRow(
              day: 1,
              startMin: 510,
              endMin: 590,
              title: 'Data Structures',
              room: 'C-204',
            ),
          ],
        );
        final plan = await repository.reminderPayload(
          now: DateTime(2026, 1, 5, 8),
        );
        final first = plan.first;
        expect(first['day'], epochDayOf(DateTime(2026, 1, 5)));
        expect(first['startMin'], 510);
        // The native receiver rebuilds the instant from the calendar day and the
        // minute, so those two fields alone must describe 08:30 local (TR1).
        final calendar = DateTime.utc(
          1970,
          1,
          1,
        ).add(Duration(days: first['day'] as int));
        final rebuilt = DateTime(
          calendar.year,
          calendar.month,
          calendar.day,
          (first['startMin'] as int) ~/ 60,
          (first['startMin'] as int) % 60,
        );
        expect(rebuilt, DateTime(2026, 1, 5, 8, 30));
      },
    );

    test(
      'ensureActiveTerm auto-creates an ongoing term if none exists',
      () async {
        final repository = TimetableRepository(store);
        expect(await repository.activeTerm(), isNull);

        final termId = await repository.ensureActiveTerm();
        expect(termId, isNotEmpty);

        final active = await repository.activeTerm();
        expect(active, isNotNull);
        expect(active!.id, termId);
        expect(active.name, 'My Schedule');
        expect(active.startDay, isNull);
        expect(active.endDay, isNull);

        // Re-calling ensureActiveTerm reuses existing active term
        final secondCall = await repository.ensureActiveTerm();
        expect(secondCall, termId);
      },
    );

    test('can schedule multi-day classes for the same subject', () async {
      final repository = TimetableRepository(store);
      final termId = await repository.ensureActiveTerm();

      // Simulate multi-day scheduling for COAL (Mon, Wed, Fri)
      final days = [1, 3, 5];
      for (final d in days) {
        await repository.saveClass(
          termId: termId,
          title: 'Computer Organization & Assembly Language',
          room: 'Lab 2',
          teacher: 'Dr. Tariq',
          day: d,
          startMin: 510, // 08:30
          endMin: 590, // 09:50
          kind: 'lecture',
        );
      }

      final classes = await repository.classes(termId: termId);
      expect(classes, hasLength(3));
      expect(classes.map((c) => c.day).toList(), [1, 3, 5]);
      for (final c in classes) {
        expect(c.title, 'Computer Organization & Assembly Language');
        expect(c.room, 'Lab 2');
        expect(c.teacher, 'Dr. Tariq');
        expect(c.startMin, 510);
        expect(c.endMin, 590);
      }
    });
  });
}
