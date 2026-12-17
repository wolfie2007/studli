import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:study_library/core/indexer.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/main.dart';
import 'package:study_library/ui/design.dart';
import 'package:study_library/ui/settings_page.dart';
import 'package:study_library/ui/search_page.dart';
import 'package:study_library/features/tools/bill_roulette_page.dart';
import 'package:study_library/services/deep_link_router.dart';
import 'package:study_library/ui/library_shell.dart';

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

  testWidgets('legacy favourite migrates once and Tools survives remount', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await store.saveProfile({'complete': true});
      await store.setSetting('lastTab', 2);
    });
    await tester.pumpWidget(StudyLibraryApp(store: store, indexer: indexer));
    await settle(tester);
    expect(tester.widget<StudliNav>(find.byType(StudliNav)).selected, 1);
    await tester.tap(find.byKey(const ValueKey('nav-2')));
    await settle(tester);
    expect(find.text('Tools').hitTestable(), findsOneWidget);
    expect(find.byKey(const ValueKey('tool-0')).hitTestable(), findsOneWidget);
    await tester.runAsync(() => store.refreshSettings());
    expect(store.settings['lastDestination'], 'tools');
    expect(
      store.settings['lastTab'],
      2,
      reason: 'Legacy value is never rewritten with the new order',
    );
    await tester.tap(find.byKey(const ValueKey('tool-0')));
    await settle(tester);
    expect(find.byType(BillRoulettePage), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await settle(tester);
    expect(tester.widget<StudliNav>(find.byType(StudliNav)).selected, 2);
    expect(find.text('Scan to PDF').hitTestable(), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(StudyLibraryApp(store: store, indexer: indexer));
    await settle(tester);
    expect(tester.widget<StudliNav>(find.byType(StudliNav)).selected, 2);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Library search is secondary and Back returns to Library', (
    tester,
  ) async {
    await tester.runAsync(() => store.saveProfile({'complete': true}));
    await tester.pumpWidget(StudyLibraryApp(store: store, indexer: indexer));
    await settle(tester);
    await tester.tap(find.text('Search your library'));
    await settle(tester);
    expect(find.byType(SearchPage), findsOneWidget);
    expect(
      tester.widget<SearchPage>(find.byType(SearchPage)).childRoute,
      isTrue,
    );
    await tester.tap(find.byTooltip('Back'));
    await settle(tester);
    expect(find.byType(SearchPage), findsNothing);
    expect(tester.widget<StudliNav>(find.byType(StudliNav)).selected, 0);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('swipes, pill scrub, taps and links keep destination in sync', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.runAsync(() => store.saveProfile({'complete': true}));
    await tester.pumpWidget(StudyLibraryApp(store: store, indexer: indexer));
    await settle(tester);
    int selected() => tester.widget<StudliNav>(find.byType(StudliNav)).selected;
    await tester.flingFrom(const Offset(330, 350), const Offset(-280, 0), 700);
    await settle(tester);
    expect(selected(), 1);
    await tester.flingFrom(const Offset(330, 350), const Offset(-280, 0), 700);
    await settle(tester);
    expect(selected(), 2);
    await tester.flingFrom(const Offset(30, 350), const Offset(280, 0), 700);
    await settle(tester);
    expect(selected(), 1);
    final start = tester.getCenter(find.byKey(const ValueKey('nav-1')));
    final end = tester.getCenter(find.byKey(const ValueKey('nav-3')));
    final drag = await tester.startGesture(start);
    await drag.moveTo(end);
    await drag.up();
    await settle(tester);
    expect(selected(), 3);
    await tester.tap(find.byKey(const ValueKey('nav-2')));
    await settle(tester);
    expect(selected(), 2);
    final shellContext = tester.element(find.byType(LibraryShell));
    // Use the actual platform handler below for shell wiring; this standalone
    // router assertion separately checks its published destination boundary.
    int? linked;
    await DeepLinkRouter.handle(
      shellContext,
      uriString: 'studli://app/favorites',
      store: store,
      indexer: indexer,
      onSelectTab: (value) => linked = value,
    );
    expect(linked, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('the title travels from shelf to subject and back', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await store.saveProfile({'complete': true});
      await store.saveSubject('Biology');
    });
    await tester.pumpWidget(StudyLibraryApp(store: store, indexer: indexer));
    await settle(tester);
    final flight = find.byKey(const ValueKey('subject-title-flight'));
    await tester.tap(find.text('Biology').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 110));
    expect(flight, findsOneWidget);
    await settle(tester);
    expect(flight, findsNothing);
    await tester.tap(find.byTooltip('Back').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(flight, findsOneWidget);
    await settle(tester);
    expect(flight, findsNothing);
    expect(find.text('Biology'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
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

    await tester.runAsync(() => store.setSetting('motion', 'reduced'));
    await settle(tester);
    await tester.drag(settings, const Offset(0, -700));
    await settle(tester);
    expect(
      tester.state<ScrollableState>(settings).position.pixels,
      greaterThan(100),
    );
    await tester.tap(find.byKey(const ValueKey('nav-3')));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(tester.state<ScrollableState>(settings).position.pixels, 0);

    // The Library has a stack, so the same tap pops back to the shelf.
    await tester.tap(find.byKey(const ValueKey('nav-0')));
    await settle(tester);
    await tester.tap(find.text('Biology').first);
    await tester.pump();
    expect(find.byKey(const ValueKey('subject-title-flight')), findsNothing);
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
