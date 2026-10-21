import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/features/timetable/timetable_models.dart';
import 'package:study_library/features/timetable/timetable_pages.dart';
import 'package:study_library/features/timetable/timetable_repository.dart';
import 'package:study_library/ui/design.dart';

void main() {
  sqfliteFfiInit();

  late Directory directory;
  late LibraryStore store;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('studli-week');
    store = LibraryStore(directory, factory: databaseFactoryFfiNoIsolate);
    await store.initialize();
  });

  tearDown(() async {
    await store.db.close();
    if (await directory.exists()) await directory.delete(recursive: true);
  });

  testWidgets('today sits on a raised sheet and a room reads as a place', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(411, 891);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final repo = TimetableRepository(store);
    final weekday = DateTime.now().weekday;
    final other = weekday == 1 ? 2 : 1;
    late String todayId;
    late String otherId;
    await tester.runAsync(() async {
      final term = await repo.ensureActiveTerm();
      todayId = await repo.saveClass(
        termId: term,
        title: 'Today class',
        room: 'D-1',
        day: weekday,
        startMin: 600,
        endMin: 660,
      );
      otherId = await repo.saveClass(
        termId: term,
        title: 'Other class',
        room: 'Lab 2',
        day: other,
        startMin: 600,
        endMin: 660,
      );
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: libraryTheme(Brightness.light),
        home: TimetablePage(store: store),
      ),
    );
    await tester.pumpAndSettle();

    final scheme = libraryTheme(Brightness.light).colorScheme;

    // The room reads as a place, not as a countdown (V7).
    expect(find.textContaining('Room D-1'), findsOneWidget);
    expect(find.textContaining('Room Lab 2'), findsOneWidget);

    // Today is the day you are in, so its row is lifted (V7).
    final today = tester.widget<Material>(
      find.byKey(ValueKey('today-class-$todayId')),
    );
    expect(today.color, scheme.surfaceContainerHighest);
    final otherRow = tester.widget<Material>(
      find.byKey(ValueKey('class-$otherId')),
    );
    expect(otherRow.color, Colors.transparent);
  });

  test('a room is named in one place', () {
    expect(timetableRoomLabel('D-1'), 'Room D-1');
  });
}
