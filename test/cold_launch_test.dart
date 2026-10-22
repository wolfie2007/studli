import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:study_library/core/indexer.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/ui/cold_launch.dart';
import 'package:study_library/ui/library_shell.dart';
import 'package:study_library/ui/onboarding.dart';
import 'package:study_library/ui/opening.dart';

Future<void> _advance(WidgetTester tester) async {
  for (var i = 0; i < 14; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Widget _host(Widget child, {bool reduced = false}) => MaterialApp(
  theme: ThemeData.light(),
  builder: (context, app) => MediaQuery(
    data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
    child: app!,
  ),
  home: child,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  late Directory directory;
  late LibraryStore store;
  late LibraryIndexer indexer;

  setUp(() async {
    HeaderMonogram.reveal.value = 1;
    directory = await Directory.systemTemp.createTemp('studli-cold-launch');
    store = LibraryStore(directory, factory: databaseFactoryFfiNoIsolate);
    await store.initialize();
    indexer = LibraryIndexer(store)..paused = true;
  });

  tearDown(() async {
    indexer.close();
    await store.db.close();
    await directory.delete(recursive: true);
    HeaderMonogram.reveal.value = 1;
  });

  testWidgets('brand waits for readiness, then hands off to the library', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(_host(ColdLaunch()));
    await tester.pump();
    expect(find.text('studli'), findsOneWidget);
    expect(find.byType(StudliMark), findsOneWidget);
    expect(find.byType(LibraryShell), findsNothing);

    await _advance(tester);
    expect(find.text('studli'), findsOneWidget);

    await tester.pumpWidget(_host(ColdLaunch(store: store, indexer: indexer)));
    await tester.pump();
    expect(find.byType(LibraryShell), findsOneWidget);

    await _advance(tester);
    expect(find.text('studli'), findsNothing);
    expect(find.byType(StudliMark), findsNothing);
    expect(find.byType(LibraryShell), findsOneWidget);
    expect(HeaderMonogram.reveal.value, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a ready store skips the brand beat entirely', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(_host(ColdLaunch(store: store, indexer: indexer)));
    await tester.pump();
    expect(find.text('studli'), findsOneWidget);

    await _advance(tester);
    expect(find.text('studli'), findsNothing);
    expect(find.byType(LibraryShell), findsOneWidget);
    expect(HeaderMonogram.reveal.value, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduced motion lands on the library immediately', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(_host(ColdLaunch()));
    await tester.pump();
    expect(find.text('studli'), findsOneWidget);

    await tester.pumpWidget(
      _host(ColdLaunch(store: store, indexer: indexer), reduced: true),
    );
    await tester.pump();
    expect(find.text('studli'), findsNothing);
    expect(find.byType(LibraryShell), findsOneWidget);
    expect(HeaderMonogram.reveal.value, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the mark travels from the brand slot to the header and lands', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.runAsync(
      () => store.saveProfile({'name': '', 'complete': true}),
    );

    await tester.pumpWidget(_host(ColdLaunch(store: store, indexer: indexer)));
    await tester.pump();
    await tester.pump();

    final header = tester.getRect(find.byKey(HeaderMonogram.headerKey));
    final start = tester.getRect(find.byType(StudliMark));
    expect(start.width, closeTo(160, 1));
    expect(start.center.dx, closeTo(195, 1));
    expect(
      start.center.dy,
      greaterThan(header.center.dy),
      reason: 'the brand mark starts centred, far below the header slot',
    );

    await tester.pump(const Duration(milliseconds: 280));
    final mid = tester.getRect(find.byType(StudliMark));
    expect(mid.width, lessThan(start.width));
    expect(mid.width, greaterThan(header.width));

    await tester.pump(const Duration(milliseconds: 278));
    final end = tester.getRect(find.byType(StudliMark));
    expect(end.width, closeTo(header.width, 1.5));
    expect(end.center.dx, closeTo(header.center.dx, 1.5));
    expect(end.center.dy, closeTo(header.center.dy, 1.5));

    await tester.pump(const Duration(milliseconds: 220));
    expect(find.byType(StudliMark), findsNothing);
    expect(tester.getRect(find.byKey(HeaderMonogram.headerKey)), header);
    expect(HeaderMonogram.reveal.value, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('rebuilds after the handoff do not replay it', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(_host(ColdLaunch(store: store, indexer: indexer)));
    await _advance(tester);
    expect(find.byType(LibraryShell), findsOneWidget);

    await tester.pumpWidget(_host(ColdLaunch(store: store, indexer: indexer)));
    await tester.pump();
    expect(find.byType(LibraryShell), findsOneWidget);
    expect(find.text('studli'), findsNothing);
    expect(find.byType(StudliMark), findsNothing);
    expect(HeaderMonogram.reveal.value, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('first-run without onboarding dissolves the mark in place', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    expect(store.onboarded, isFalse);

    await tester.pumpWidget(_host(ColdLaunch(store: store, indexer: indexer)));
    await tester.pump();
    await tester.pump();

    expect(find.byKey(HeaderMonogram.headerKey), findsNothing);

    final start = tester.getRect(find.byType(StudliMark));
    expect(start.width, closeTo(160, 1));
    expect(start.center.dx, closeTo(195, 1));

    await tester.pump(const Duration(milliseconds: 280));
    final mid = tester.getRect(find.byType(StudliMark));
    expect(mid.width, closeTo(160, 1));
    expect(mid.center.dx, closeTo(195, 1));

    await _advance(tester);
    expect(find.byType(StudliMark), findsNothing);
    expect(find.text('studli'), findsNothing);
    expect(find.byType(OnboardingPage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
