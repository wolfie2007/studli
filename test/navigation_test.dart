import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:study_library/core/indexer.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/main.dart';
import 'package:study_library/ui/design.dart';
import 'package:study_library/ui/settings_page.dart';

void main() {
  sqfliteFfiInit();

  late Directory directory;
  late LibraryStore store;
  late LibraryIndexer indexer;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('studli-nav');
    store = LibraryStore(directory, factory: databaseFactoryFfiNoIsolate);
    await store.initialize();
    indexer = LibraryIndexer(store)..paused = true;
  });

  tearDown(() async {
    indexer.close();
    await store.db.close();
    if (await directory.exists()) await directory.delete(recursive: true);
  });

  /// The shell has looping artwork, so it never truly settles.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('every tab carries a stable key', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: libraryTheme(Brightness.light),
        home: Scaffold(
          bottomNavigationBar: StudliNav(selected: 0, onTap: (_) {}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (var i = 0; i < 4; i++) {
      expect(
        find.byKey(ValueKey('nav-$i')),
        findsOneWidget,
        reason: 'the nav destinations need a key tests can point at (NB2)',
      );
    }
  });

  testWidgets('one rule for every tab: the same tab goes up', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.runAsync(() async {
      await store.saveProfile({'name': '', 'complete': true});
      final subject = await store.saveSubject('Biology');
      await store.saveNote(
        subjectId: subject,
        title: 'Cell revision',
        body: 'Mitochondria make energy.',
      );
    });
    await tester.pumpWidget(StudyLibraryApp(store: store, indexer: indexer));
    await settle(tester);

    // A flat tab scrolls back to the top when it is tapped again.
    await tester.tap(find.byKey(const ValueKey('nav-3')));
    await settle(tester);
    final settings = find.descendant(
      of: find.byType(SettingsPage),
      matching: find.byType(Scrollable),
    );
    expect(settings, findsOneWidget);
    await tester.drag(settings, const Offset(0, -700));
    await settle(tester);
    final position = tester.state<ScrollableState>(settings).position;
    expect(position.pixels, greaterThan(100));

    await tester.tap(find.byKey(const ValueKey('nav-3')));
    await settle(tester);
    expect(
      tester.state<ScrollableState>(settings).position.pixels,
      lessThan(2),
      reason: 'the tab you are on goes up (C2)',
    );

    // The Library has a stack, so the same tap pops back to the shelf.
    await tester.tap(find.byKey(const ValueKey('nav-0')));
    await settle(tester);
    await tester.tap(find.text('Biology').first);
    await settle(tester);
    expect(find.text('Cell revision'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('nav-0')));
    await settle(tester);
    expect(
      find.text('Cell revision'),
      findsNothing,
      reason: 'the Library pops back to the shelf (C2)',
    );
    expect(find.text('Biology'), findsWidgets);
  });
}
