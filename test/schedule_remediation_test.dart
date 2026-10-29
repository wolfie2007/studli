import 'dart:io';
import 'dart:async';
import 'dart:convert';
import 'package:study_library/services/widget_sync.dart';
import 'package:study_library/services/studli_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:study_library/features/timetable/timetable_time_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/features/exams/exam_repository.dart';
import 'package:study_library/features/exams/exam_models.dart';
import 'package:study_library/features/timetable/timetable_repository.dart';
import 'package:study_library/features/timetable/timetable_models.dart';
import 'package:study_library/services/widget_snapshot_builder.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  late Directory root;
  late LibraryStore store;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('studli-schedule-');
    store = LibraryStore(root, factory: databaseFactoryFfi);
    await store.initialize();
  });
  tearDown(() async {
    WidgetSync.resetForTesting();
    await store.close();
    await root.delete(recursive: true);
  });

  test(
    'Dart dated projection matches the JSON consumed by native tests',
    () async {
      final fixture =
          jsonDecode(
                await File(
                  'test/fixtures/widget_occurrences_v2.json',
                ).readAsString(),
              )
              as Map;
      final occurrences = <TimetableOccurrence>[];
      for (final (id, date, title, start, end, room) in [
        ('class-a', DateTime(2026, 10, 21), 'Biology', 572, 632, 'Lab'),
        ('class-b', DateTime(2026, 10, 28), 'Math', 600, 660, 'D1'),
      ]) {
        occurrences.add(
          TimetableOccurrence(
            day: epochDayOf(date),
            entry: TimetableClass({
              'id': id,
              'termId': 'term',
              'title': title,
              'day': date.weekday,
              'startMin': start,
              'endMin': end,
            }),
            startMin: start,
            endMin: end,
            room: room,
          ),
        );
      }
      final projection = buildWidgetSnapshotData(
        exams: [],
        classes: [
          TimetableClass({
            ...occurrences.first.entry.data,
            'id': 'cancelled-class',
          }),
        ],
        overrides: [
          TimetableOverride({
            'id': 'cancel-other',
            'classId': 'cancelled-class',
            'day': epochDayOf(DateTime(2026, 10, 21)),
            'action': 'cancel',
          }),
        ],
        datedOccurrences: occurrences,
        recentMaterials: [],
        subjectNames: {},
        subjectCovers: {},
        favoriteSubjects: [],
        now: DateTime(2026, 10, 21),
      );
      expect(projection['v'], fixture['v']);
      expect(projection['occurrences'], fixture['occurrences']);
      expect(projection['classExceptions'], isEmpty);
    },
  );

  test(
    'shared widget URI fixtures resolve canonical actions and reject foreign input',
    () async {
      for (final line in await File(
        'test/fixtures/widget_routes.properties',
      ).readAsLines()) {
        final split = line.indexOf('=');
        expect(
          StudliRoute.parse(line.substring(0, split))?.uri.path,
          line.substring(split + 1),
        );
      }
      for (final uri in [
        'https://app/note/new',
        'studli://evil/note/new',
        'studli://app:99/note/new',
        'studli://app/file/a/b',
      ]) {
        expect(StudliRoute.parse(uri), isNull);
      }
    },
  );

  test(
    'publisher discards an old build and retries identical failed delivery',
    () async {
      final delayed = Completer<Map<String, dynamic>>();
      var builds = 0;
      final writes = <Map<String, dynamic>>[];
      var fail = true;
      var refreshes = 0;
      WidgetSync.configureForTesting(
        build: (_) async {
          builds++;
          return builds == 1 ? delayed.future : {'v': 2, 'value': 'latest'};
        },
        save: (json) async =>
            writes.add(jsonDecode(json) as Map<String, dynamic>),
        refresh: (_) async {
          refreshes++;
          if (fail) {
            fail = false;
            throw StateError('injected provider failure');
          }
        },
      );
      WidgetSync.bind(store);
      final pending = WidgetSync.flush();
      WidgetSync.request(delay: const Duration(days: 1));
      delayed.complete({'v': 2, 'value': 'obsolete'});
      await pending;
      expect(writes.map((w) => w['value']), ['latest']);
      await WidgetSync.flush();
      expect(writes.map((w) => w['value']), ['latest', 'latest']);
      expect(refreshes, 6);
      WidgetSync.request(delay: const Duration(days: 1));
      await WidgetSync.flush();
      expect(
        writes,
        hasLength(2),
        reason:
            'An unchanged delivered payload must not be republished for a scheduling-only revision.',
      );
      expect(refreshes, 6);
      WidgetSync.unbind(store);
      await WidgetSync.flush();
      expect(writes, hasLength(2));
    },
  );

  testWidgets(
    'time wheel sounds follow user scrolling, not programmatic changes',
    (tester) async {
      const channel = MethodChannel('study_library/platform');
      final sounds = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'playInteractionSound') {
              sounds.add(call.arguments['sound'] as String);
            }
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null),
      );
      Widget picker(int time) => MaterialApp(
        home: Scaffold(
          body: StudliTimePicker(initialMinutes: time, onTimeChanged: (_) {}),
        ),
      );
      await tester.pumpWidget(picker(8 * 60));
      await tester.pump();
      expect(sounds, isEmpty);
      await tester.drag(
        find.byType(ListWheelScrollView).first,
        const Offset(0, -80),
      );
      await tester.pumpAndSettle();
      expect(sounds, contains('tick'));
      sounds.clear();
      await tester.pumpWidget(picker(10 * 60 + 30));
      await tester.pumpAndSettle();
      expect(sounds, isEmpty);
    },
  );

  testWidgets('exact imported minute remains visible when meridiem changes', (
    tester,
  ) async {
    var output = -1;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StudliTimePicker(
            initialMinutes: 8 * 60 + 32,
            onTimeChanged: (value) => output = value,
          ),
        ),
      ),
    );
    expect(find.text('32'), findsOneWidget);
    await tester.tap(find.text('PM'));
    await tester.pump();
    expect(output, 20 * 60 + 32);
    expect(find.text('32'), findsOneWidget);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StudliTimePicker(
            initialMinutes: 23 * 60 + 59,
            onTimeChanged: (value) => output = value,
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('59'), findsOneWidget);
    await tester.tap(find.text('AM'));
    await tester.pump();
    expect(output, 11 * 60 + 59);
  });

  test(
    'exam commands validate dates and subject ownership and notify once',
    () async {
      final subject = await store.saveSubject('Math');
      final repo = ExamRepository(store);
      var ticks = 0;
      store.addListener(() => ticks++);
      var alarmTicks = 0;
      store.timetableNotifier.addListener(() => alarmTicks++);
      await repo.saveExam(
        Exam(
          id: 'exam',
          subject: 'Math',
          subjectId: subject,
          date: '2026-11-02',
          time: '09:32',
        ),
      );
      expect(ticks, 1);
      expect(alarmTicks, 0);
      await expectLater(
        repo.saveExam(
          const Exam(id: 'bad', subject: 'Math', date: '2026-02-31'),
        ),
        throwsFormatException,
      );
      await expectLater(
        repo.saveExam(
          const Exam(
            id: 'bad',
            subject: 'Math',
            subjectId: 'removed',
            date: '2026-11-02',
          ),
        ),
        throwsFormatException,
      );
      expect(await repo.allExams(), hasLength(1));
      await repo.deleteExam('exam');
      expect(await repo.allExams(), isEmpty);
      expect(ticks, 2);
    },
  );

  test(
    'widget live projection excludes deleted recents and derives starred materials',
    () async {
      for (var i = 0; i < 5; i++) {
        await store.saveSubject('Subject $i');
      }
      final subject = (await store.subjects()).last.id;
      final live = await store.saveNote(
        subjectId: subject,
        title: 'Starred note',
        body: 'body',
      );
      final removed = await store.saveNote(
        subjectId: subject,
        title: 'Removed note',
        body: 'body',
      );
      await store.updateItem(live, {
        'opened': 1,
        'favorite': 1,
        'favorited': 1,
      });
      await store.updateItem(removed, {
        'opened': 2,
        'favorite': 1,
        'favorited': 2,
      });
      await store.deleteItem(removed);
      final snapshot = await buildWidgetSnapshot(store);
      expect(snapshot['v'], 2);
      expect((snapshot['recent'] as List).map((r) => r['fileId']), [live]);
      expect((snapshot['favorites'] as List).map((r) => r['id']), [live]);
      expect((snapshot['favorites'] as List).single['type'], 'material');
      await store.undoDelete(removed);
      final restored = await buildWidgetSnapshot(store);
      expect((restored['favorites'] as List).map((r) => r['id']), [
        removed,
        live,
      ]);
    },
  );

  test(
    'dated widget projection uses real occurrence domain for cancellation and breaks',
    () async {
      final repo = TimetableRepository(store);
      final today = epochDayOf(DateTime.now());
      final term = await repo.saveTerm(
        name: 'Term',
        startDay: today,
        endDay: today + 21,
      );
      final id = await repo.saveClass(
        termId: term,
        title: 'Math',
        day: timetableWeekday(today),
        startMin: 600,
        endMin: 660,
      );
      await repo.setOverride(classId: id, epochDay: today, action: 'cancel');
      await repo.addBreak(termId: term, fromDay: today + 7, toDay: today + 7);
      final snapshot = await buildWidgetSnapshot(store);
      final dates = (snapshot['occurrences'] as List).map((r) => r['date']);
      expect(dates, [
        for (final day in [today + 14, today + 21])
          timetableDate(day).toIso8601String().substring(0, 10),
      ]);
      expect(
        (snapshot['occurrences'] as List).first['id'],
        '$id#${today + 14}',
      );
    },
  );
}
