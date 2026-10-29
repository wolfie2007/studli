import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/ui/design.dart';
import 'package:study_library/ui/onboarding.dart';
import 'package:study_library/ui/settings_page.dart';
import 'package:study_library/ui/widgets_page.dart';

Future<LibraryStore> _store(WidgetTester tester) async {
  sqfliteFfiInit();
  late Directory directory;
  late LibraryStore store;
  await tester.runAsync(() async {
    directory = await Directory.systemTemp.createTemp(
      'studli-widget-discovery',
    );
    store = LibraryStore(directory, factory: databaseFactoryFfiNoIsolate);
    await store.initialize();
  });
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(() async {
      await store.db.close();
      await directory.delete(recursive: true);
    });
  });
  return store;
}

void main() {
  testWidgets('narrow settings keep the current value below the full label', (
    tester,
  ) async {
    final store = await _store(tester);
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final scale in [1.3, 2.0]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: libraryTheme(Brightness.light),
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: Scaffold(body: SettingsPage(store: store)),
          ),
        ),
      );
      await tester.scrollUntilVisible(
        find.text('Connect Google Classroom'),
        160,
      );
      await tester.pumpAndSettle();
      final label = tester.getRect(find.text('Connect Google Classroom'));
      final value = tester.getRect(find.text('Not connected'));
      expect(value.top, greaterThanOrEqualTo(label.bottom));
      expect(value.left, label.left);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Settings opens widgets and returns to the same settings page', (
    tester,
  ) async {
    final store = await _store(tester);
    await tester.pumpWidget(
      MaterialApp(
        theme: libraryTheme(Brightness.light),
        home: Scaffold(body: SettingsPage(store: store)),
      ),
    );
    final settingsState = tester.state(find.byType(SettingsPage));
    await tester.scrollUntilVisible(find.text('Home screen widgets'), 180);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Home screen widgets'));
    await tester.pumpAndSettle();

    expect(find.byType(WidgetsPage), findsOneWidget);
    expect(find.text('Favorites shelf'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.byType(WidgetsPage), findsNothing);
    expect(find.text('Home screen widgets'), findsOneWidget);
    expect(tester.state(find.byType(SettingsPage)), same(settingsState));
    expect(tester.takeException(), isNull);
  });

  testWidgets('final onboarding discovers widgets without completing setup', (
    tester,
  ) async {
    final store = await _store(tester);
    var restoreCalls = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: libraryTheme(Brightness.light),
        home: OnboardingPage(store: store, onRestore: () => restoreCalls++),
      ),
    );
    expect(find.text('See widgets'), findsNothing);
    expect(store.profile['complete'], isNot(true));

    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(find.text('Open my library'), findsOneWidget);
    await tester.tap(find.text('Calculus'));
    await tester.pumpAndSettle();
    expect(find.text('Create 1 subject'), findsOneWidget);
    final onboardingState = tester.state(find.byType(OnboardingPage));
    await tester.ensureVisible(find.text('See widgets'));
    await tester.tap(find.text('See widgets'));
    await tester.pumpAndSettle();

    expect(find.byType(WidgetsPage), findsOneWidget);
    expect(store.profile['complete'], isNot(true));
    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.byType(WidgetsPage), findsNothing);
    expect(tester.state(find.byType(OnboardingPage)), same(onboardingState));
    expect(find.text('Create 1 subject'), findsOneWidget);
    expect(find.text('See widgets'), findsOneWidget);
    expect(store.profile['complete'], isNot(true));
    expect(await tester.runAsync(store.subjects), isEmpty);
    expect(restoreCalls, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('lists every widget and how to add them', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: libraryTheme(Brightness.light),
        home: const WidgetsPage(),
      ),
    );

    expect(find.text('Widgets'), findsOneWidget);
    for (final name in [
      'Exam countdown',
      'Next class',
      'Continue reading',
      'Search & quick add',
      'Favorites shelf',
    ]) {
      expect(find.text(name), findsOneWidget);
    }
    expect(find.text('Add'), findsNWidgets(5));
  });

  testWidgets('each widget requests its matching provider', (tester) async {
    const channel = MethodChannel('study_library/platform');
    final calls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          expect(call.method, 'pinWidget');
          calls.add(call.arguments['widget'] as String);
          return true;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );
    await tester.pumpWidget(const MaterialApp(home: WidgetsPage()));
    for (final name in [
      'Exam countdown',
      'Next class',
      'Continue reading',
      'Search & quick add',
      'Favorites shelf',
    ]) {
      await tester.ensureVisible(find.text(name));
      await tester.tap(find.text(name));
      await tester.pump();
    }
    expect(calls, ['exam', 'class', 'reading', 'search', 'favorites']);
  });

  testWidgets('shows a fallback when pinning is unavailable', (tester) async {
    const channel = MethodChannel('study_library/platform');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (_) async => false);
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );
    await tester.pumpWidget(const MaterialApp(home: WidgetsPage()));
    await tester.tap(find.text('Exam countdown'));
    await tester.pump();
    expect(
      find.textContaining('Could not open the add prompt'),
      findsOneWidget,
    );
  });

  testWidgets('fits a narrow screen with large text', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: libraryTheme(Brightness.light),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: const WidgetsPage(),
      ),
    );

    await tester.scrollUntilVisible(
      find.text('Favorites shelf'),
      160,
      scrollable: find.byType(Scrollable),
    );
    await tester.pumpAndSettle();
    final lastRow = tester.getRect(find.text('Favorites shelf'));
    final viewport = tester.getRect(find.byType(ListView));
    expect(lastRow.top, greaterThanOrEqualTo(viewport.top));
    expect(lastRow.bottom, lessThanOrEqualTo(viewport.bottom));
    expect(tester.takeException(), isNull);
  });
}
