import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:study_library/core/indexer.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/core/models.dart';
import 'package:study_library/core/platform_bridge.dart';
import 'package:study_library/features/timetable/timetable_pages.dart';
import 'package:study_library/features/timetable/timetable_repository.dart';
import 'package:study_library/services/deep_link_router.dart';
import 'package:study_library/ui/design.dart';
import 'package:study_library/ui/library_shell.dart';
import 'package:study_library/ui/note_editor.dart';
import 'package:study_library/ui/search_page.dart';

/// These tests hold the one rule behind the context-aware actions: a control
/// that already names what it does must not ask the same question again.
void main() {
  sqfliteFfiInit();

  late Directory directory;
  late LibraryStore store;
  late LibraryIndexer indexer;
  late Subject subject;
  final picks = <Map<String, Object?>>[];

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('studli-context');
    store = LibraryStore(directory, factory: databaseFactoryFfiNoIsolate);
    await store.initialize();
    final id = await store.saveSubject('Biology');
    subject = (await store.subjects()).firstWhere((s) => s.id == id);
    indexer = LibraryIndexer(store)..paused = true;
    picks.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(PlatformBridge.channel, (call) async {
          if (call.method == 'pick') {
            picks.add(
              Map<String, Object?>.from(call.arguments as Map<Object?, Object?>),
            );
            return const <dynamic>[];
          }
          return null;
        });
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(PlatformBridge.channel, null);
    indexer.close();
    await store.db.close();
    if (await directory.exists()) {
      try {
        await directory.delete(recursive: true);
      } catch (_) {}
    }
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(tester.takeException(), isNull);
  }

  Future<void> pumpSubject(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: libraryTheme(Brightness.light),
        home: Scaffold(
          body: MaterialsList(
            store: store,
            indexer: indexer,
            subject: subject,
            onAdd: ({subjectId}) async {},
          ),
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> chooseType(WidgetTester tester, String label) async {
    await tester.tap(
      find.descendant(
        of: find.byType(TypeFilters),
        matching: find.text(label),
      ),
    );
    await settle(tester);
  }

  testWidgets('the Notes tab adds a note in one tap, already on its subject', (
    tester,
  ) async {
    await pumpSubject(tester);
    await chooseType(tester, 'Notes');

    // The empty state and the app bar both name the action the tab implies.
    expect(find.widgetWithText(FilledButton, 'Write a note'), findsOneWidget);
    expect(find.byTooltip('Write a note'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Write a note'));
    await settle(tester);

    expect(find.byType(NoteEditorPage), findsOneWidget);
    expect(
      tester.widget<NoteEditorPage>(find.byType(NoteEditorPage)).subjectId,
      subject.id,
    );
  });

  testWidgets('the PDFs tab goes straight to a PDF-only picker', (tester) async {
    await pumpSubject(tester);
    await chooseType(tester, 'PDFs');

    expect(find.widgetWithText(FilledButton, 'Add PDFs'), findsOneWidget);
    await tester.tap(find.byTooltip('Add PDFs').first);
    await settle(tester);

    expect(picks, hasLength(1));
    expect(picks.single['pdfOnly'], isTrue);
    expect(picks.single['images'], isFalse);
    // No type menu stood between the tab and the picker.
    expect(find.text('Photos & screenshots'), findsNothing);
  });

  testWidgets('the Images tab goes straight to the photo picker', (
    tester,
  ) async {
    await pumpSubject(tester);
    await chooseType(tester, 'Images');

    expect(find.widgetWithText(FilledButton, 'Add images'), findsOneWidget);
    await tester.tap(find.byTooltip('Add images').first);
    await settle(tester);

    expect(picks, hasLength(1));
    expect(picks.single['images'], isTrue);
    expect(picks.single['pdfOnly'], isFalse);
  });

  testWidgets('the All tab keeps every material type available', (
    tester,
  ) async {
    await pumpSubject(tester);
    expect(find.byTooltip('Add material'), findsOneWidget);

    await tester.tap(find.byTooltip('Add material').first);
    await settle(tester);

    expect(find.text('Import PDFs'), findsOneWidget);
    expect(find.text('Photos & screenshots'), findsOneWidget);
    expect(find.text('Write a note'), findsOneWidget);
    expect(find.text('Import a folder'), findsOneWidget);
    expect(picks, isEmpty);
  });

  testWidgets('the Library add is one sheet, not two', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: libraryTheme(Brightness.light),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => addMenu(context, store, indexer),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await settle(tester);

    expect(find.text('Add to your library'), findsOneWidget);
    for (final label in [
      'Import PDFs',
      'Photos & screenshots',
      'Write a note',
      'Import a folder',
      'Create a subject',
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    // The intermediate "Add material" row is gone.
    expect(find.text('Add material'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('studli://app/import opens the picker without a menu', (
    tester,
  ) async {
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        theme: libraryTheme(Brightness.light),
        home: Scaffold(
          body: Builder(
            builder: (inner) {
              context = inner;
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );
    await DeepLinkRouter.handle(
      context,
      uriString: 'studli://app/import',
      store: store,
      indexer: indexer,
      onSelectTab: (_) {},
    );
    await settle(tester);

    expect(picks, hasLength(1));
    expect(picks.single['pdfOnly'], isTrue);
    expect(find.text('Import PDFs'), findsNothing);
  });

  testWidgets('sorting applies on tap and needs no Apply', (tester) async {
    await pumpSubject(tester);
    await tester.tap(find.byTooltip('Sort').first);
    await settle(tester);

    expect(find.text('Apply'), findsNothing);
    // The type tabs are not duplicated inside the sort sheet.
    expect(find.text('PDFs'), findsOneWidget);

    await tester.tap(find.text('Name A to Z'));
    await settle(tester);

    expect(find.text('Name A to Z'), findsNothing, reason: 'sheet closed');
    for (var i = 0; i < 20; i++) {
      if (store.settings['sort:${subject.id}'] == 'title') break;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(store.settings['sort:${subject.id}'], 'title');
  });

  testWidgets('the search filter sheet no longer repeats the type tabs', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: libraryTheme(Brightness.light),
        home: Scaffold(
          body: SearchPage(store: store, indexer: indexer, active: true),
        ),
      ),
    );
    await settle(tester);

    await tester.tap(find.byTooltip('Search filters'));
    await settle(tester);

    // One set of type tabs, the inline one, and the sheet still applies.
    expect(find.text('PDFs'), findsOneWidget);
    expect(find.text('Show results'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a class menu keeps only what the row does not', (tester) async {
    tester.view.physicalSize = const Size(411, 891);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = TimetableRepository(store);
    await tester.runAsync(() async {
      final term = await repo.ensureActiveTerm();
      await repo.saveClass(
        termId: term,
        title: 'Cell biology',
        room: 'D-1',
        day: DateTime.now().weekday,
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
    await settle(tester);

    await tester.tap(find.byTooltip('Class options').first);
    await settle(tester);

    expect(find.text('Edit this class'), findsNothing);
    expect(find.text('Add another class'), findsNothing);
    expect(find.text('Cancel just today'), findsOneWidget);
    expect(find.text('Delete this class'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a new note starts on the last subject that still exists', (
    tester,
  ) async {
    await tester.runAsync(() => store.setSetting('lastSubject', subject.id));
    await tester.pumpWidget(
      MaterialApp(
        theme: libraryTheme(Brightness.light),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => importKind(context, store, indexer, 'note'),
              child: const Text('new_note'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('new_note'));
    await settle(tester);
    expect(
      tester.widget<NoteEditorPage>(find.byType(NoteEditorPage)).subjectId,
      subject.id,
    );
  });

  testWidgets('a deleted last subject is not carried into a new note', (
    tester,
  ) async {
    await tester.runAsync(() => store.setSetting('lastSubject', 'gone'));
    await tester.pumpWidget(
      MaterialApp(
        theme: libraryTheme(Brightness.light),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => importKind(context, store, indexer, 'note'),
              child: const Text('new_note'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('new_note'));
    await settle(tester);
    expect(
      tester.widget<NoteEditorPage>(find.byType(NoteEditorPage)).subjectId,
      isNull,
    );
  });
}
