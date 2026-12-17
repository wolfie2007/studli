import 'dart:io';
import 'package:flutter/services.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/core/platform_bridge.dart';
import 'package:study_library/features/timetable/timetable_models.dart';
import 'package:study_library/features/timetable/timetable_reminders.dart';
import 'package:study_library/features/timetable/timetable_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  late Directory root;
  late LibraryStore foreground;
  late LibraryStore background;
  late int classDay;
  final publications = <Map<dynamic, dynamic>>[];

  setUp(() async {
    root = await Directory.systemTemp.createTemp('studli-reminder-snapshot-');
    foreground = LibraryStore(root, factory: databaseFactoryFfiNoIsolate);
    background = LibraryStore(root, factory: databaseFactoryFfiNoIsolate);
    await foreground.initialize();
    await background.initialize(background: true);
    classDay = epochDayOf(DateTime.now()) + 2;
    final repo = TimetableRepository(foreground);
    final termId = await repo.ensureActiveTerm();
    await repo.saveClass(
      termId: termId,
      title: 'Biology',
      day: timetableWeekday(classDay),
      startMin: 600,
      endMin: 660,
    );
    publications.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(PlatformBridge.runtime, (call) async {
          expect(call.method, 'timetableReminders');
          publications.add(call.arguments as Map);
          return null;
        });
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(PlatformBridge.runtime, null);
    await background.close();
    await foreground.close();
    await root.delete(recursive: true);
  });

  test(
    'native rejection reaches the banner and the worker retry path',
    () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            PlatformBridge.runtime,
            (_) async => throw PlatformException(code: 'reminder_schedule'),
          );
      await syncTimetableReminders(foreground);
      expect(reminderStatus(foreground).value, ReminderStatus.failed);
      await expectLater(
        refreshTimetableReminders(background),
        throwsA(isA<PlatformException>()),
      );
    },
  );

  test('a stale worker cannot re-enable disabled reminders', () async {
    await TimetableRepository(foreground).setRemindersEnabled(false);
    await refreshTimetableReminders(foreground);
    await refreshTimetableReminders(background);

    expect(publications.map((p) => p['enabled']), [false, false]);
    expect(publications.last['reminders'], isEmpty);
  });

  test('a stale worker uses the current durable reminder lead', () async {
    await TimetableRepository(foreground).setLeadMinutes(60);
    await refreshTimetableReminders(background);

    final publication = publications.single;
    expect(publication['lead'], 60);
    final reminders = (publication['reminders'] as List).cast<Map>();
    final occurrence = reminders.firstWhere((row) => row['day'] == classDay);
    expect(occurrence['lead'], 60);
    expect(
      occurrence['at'],
      timetableLocalTime(
        classDay,
        600,
      ).subtract(const Duration(minutes: 60)).millisecondsSinceEpoch,
    );
  });

  test('a stale worker honors the current durable pause boundary', () async {
    await TimetableRepository(foreground).setPausedUntil(classDay);
    await refreshTimetableReminders(background);

    final reminders = (publications.single['reminders'] as List).cast<Map>();
    expect(reminders, isNotEmpty);
    expect(reminders.every((row) => (row['day'] as int) > classDay), isTrue);
  });
}
