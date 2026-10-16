import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:study_library/core/indexer.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/core/models.dart';
import 'package:study_library/ui/design.dart';
import 'package:study_library/ui/note_editor.dart';
import 'package:study_library/ui/reader_page.dart';
import 'package:study_library/ui/search_page.dart';

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 40)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(tester.takeException(), isNull);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('library notification routing', () {
    late Directory directory;
    late LibraryStore store;
    late String subject;
    setUpAll(sqfliteFfiInit);
    setUp(() async {
      directory = await Directory.systemTemp.createTemp('studli-routing');
      store = LibraryStore(directory, factory: databaseFactoryFfi);
      await store.initialize();
      subject = await store.saveSubject('Biology');
    });
    tearDown(() async {
      await store.db.close();
      await directory.delete(recursive: true);
    });

    test(
      'indexing progress does not broadcast unrelated store notifications',
      () async {
        var general = 0, subjects = 0, items = 0, progress = 0;
        store.addListener(() => general++);
        store.subjectsNotifier.addListener(() => subjects++);
        final id = await store.saveNote(
          subjectId: subject,
          title: 'Lecture',
          body: 'alpha beta gamma',
        );
        store.itemNotifier(id).addListener(() => items++);

        final indexer = LibraryIndexer(store, startupDeferred: true);
        indexer.progressNotifier.addListener(() => progress++);
        general = 0;
        subjects = 0;
        items = 0;

        indexer.notifyProgress();
        await Future<void>.delayed(const Duration(milliseconds: 400));
        expect(progress, 1);
        expect(general, 0, reason: 'indexing must not reload every screen');
        expect(subjects, 0, reason: 'indexing must not reload subjects');
        expect(items, 0, reason: 'no material id was passed for this tick');

        indexer.notifyProgress(id);
        await Future<void>.delayed(const Duration(milliseconds: 400));
        expect(progress, 2);
        expect(items, 1, reason: 'only the indexed material should refresh');
        expect(subjects, 0);
        expect(general, 0);

        indexer.close();
      },
    );

    test('material edits notify the relevant item, not the whole library', () async {
      final id = await store.saveNote(
        subjectId: subject,
        title: 'Lecture',
        body: 'alpha beta gamma',
      );
      final item = store.itemNotifier(id);
      var items = 0, subjects = 0, general = 0;
      item.addListener(() => items++);
      store.subjectsNotifier.addListener(() => subjects++);
      store.addListener(() => general++);

      await store.updateItem(id, {'page': 4});
      expect(items, 1);
      expect(subjects, 0);
      expect(general, 0);

      await store.updateItem(id, {'opened': 123});
      expect(items, 2);
      expect(subjects, 0);
      expect(general, 0);

      await store.updateItem(id, {'title': 'Renamed lecture'});
      expect(items, 3);
      expect(subjects, 1, reason: 'a real edit changes the library');
      expect(general, 1);

      store.notifyItemChanged(id);
      expect(items, 4);
      expect(subjects, 1);
    });
  });

  group('search state regressions', () {
    testWidgets('changing the query leaves exact-search mode', (tester) async {
      late Directory directory;
      late LibraryStore store;
      await tester.runAsync(() async {
        directory = await Directory.systemTemp.createTemp('studli-search');
        store = LibraryStore(directory, factory: databaseFactoryFfiNoIsolate);
        await store.initialize();
        await store.saveSubject('Biology');
      });
      final indexer = LibraryIndexer(store)..paused = true;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(() async {
        indexer.close();
        await tester.runAsync(() async {
          await store.db.close();
          await directory.delete(recursive: true);
        });
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: libraryTheme(Brightness.light),
          home: Scaffold(body: SearchPage(store: store, indexer: indexer)),
        ),
      );
      await _settle(tester);
      final state = tester.state<SearchPageState>(find.byType(SearchPage));
      state.exact = true;
      await tester.enterText(find.byType(TextField).first, 'photosynthesis');
      expect(state.exact, isFalse);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('Clear filters in the search sheet resets the subject scope', (
      tester,
    ) async {
      late Directory directory;
      late LibraryStore store;
      late Subject subject;
      await tester.runAsync(() async {
        directory = await Directory.systemTemp.createTemp('studli-filters');
        store = LibraryStore(directory, factory: databaseFactoryFfiNoIsolate);
        await store.initialize();
        await store.saveSubject('Biology');
        await store.saveSubject('Chemistry');
        subject = (await store.subjects()).first;
      });
      final indexer = LibraryIndexer(store)..paused = true;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(() async {
        indexer.close();
        await tester.runAsync(() async {
          await store.db.close();
          await directory.delete(recursive: true);
        });
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: libraryTheme(Brightness.light),
          home: Scaffold(
            body: SearchPage(
              store: store,
              indexer: indexer,
              subject: subject,
            ),
          ),
        ),
      );
      await _settle(tester);
      final state = tester.state<SearchPageState>(find.byType(SearchPage));
      expect(state.subjectId, subject.id);

      final pending = state.filters();
      await _settle(tester);
      await tester.tap(find.text('Clear filters'));
      await _settle(tester);
      await tester.tap(find.text('Show results'));
      await _settle(tester);
      await pending;
      expect(state.subjectId, isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  group('search field layout', () {
    testWidgets('typed text keeps its width beside the leading icon', (
      tester,
    ) async {
      late Directory directory;
      late LibraryStore store;
      await tester.runAsync(() async {
        directory = await Directory.systemTemp.createTemp('studli-field');
        store = LibraryStore(directory, factory: databaseFactoryFfiNoIsolate);
        await store.initialize();
        await store.saveSubject('Biology');
      });
      final indexer = LibraryIndexer(store)..paused = true;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(() async {
        indexer.close();
        await tester.runAsync(() async {
          await store.db.close();
          await directory.delete(recursive: true);
        });
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: libraryTheme(Brightness.light),
          home: Scaffold(body: SearchPage(store: store, indexer: indexer)),
        ),
      );
      await _settle(tester);
      await tester.enterText(find.byType(TextField).first, 'photosynthesis');
      await tester.pump();

      final field = tester.getRect(find.byType(TextField));
      final input = tester.getRect(find.byType(EditableText));
      final icon = tester.getRect(
        find
            .byWidgetPredicate(
              (w) => w is AppIcon && w.icon == AppIcons.search,
            )
            .first,
      );
      expect(
        input.width,
        greaterThan(field.width * .5),
        reason: 'the prefix icon must not swallow the input area',
      );
      expect(input.left, greaterThan(field.left + 30));
      expect(icon.left, lessThan(input.left));
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  group('reader chrome overlay', () {
    testWidgets('hiding the chrome lets the page reclaim the bars’ space', (
      tester,
    ) async {
      late Directory directory;
      late LibraryStore store;
      late String subject;
      await tester.runAsync(() async {
        directory = await Directory.systemTemp.createTemp('studli-reader');
        store = LibraryStore(directory, factory: databaseFactoryFfiNoIsolate);
        await store.initialize();
        subject = await store.saveSubject('Biology');
      });
      final indexer = LibraryIndexer(store)..paused = true;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(() async {
        indexer.close();
        await tester.runAsync(() async {
          await store.db.close();
          await directory.delete(recursive: true);
        });
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: libraryTheme(Brightness.light),
          home: ReaderPage(
            store: store,
            indexer: indexer,
            item: MaterialItem({
              'id': 'missing-pdf',
              'subjectId': subject,
              'subjectName': 'Biology',
              'title': 'Lecture 1',
              'filename': 'lecture-1.pdf',
              'type': 'pdf',
              'fileId': 'missing-file',
              'added': DateTime.now().millisecondsSinceEpoch,
            }),
          ),
        ),
      );
      await _settle(tester);

      final dynamic state = tester.state(find.byType(ReaderPage));
      final surface = find.byType(ListView);
      expect(find.byType(StudliFrost), findsOneWidget);
      final dockHeight = tester.getSize(find.byType(StudliFrost)).height + 24;
      var rect = tester.getRect(surface);
      expect(rect.top, 56, reason: 'page clears the floating toolbar');
      expect(
        rect.bottom,
        closeTo(844 - dockHeight, 1),
        reason: 'page clears the measured dock, not a hardcoded height',
      );

      state.toggleChrome();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      rect = tester.getRect(surface);
      expect(
        rect.top,
        inExclusiveRange(0, 56),
        reason: 'the surface expands smoothly instead of jumping',
      );
      await tester.pumpAndSettle();
      rect = tester.getRect(surface);
      expect(rect.top, 0);
      expect(rect.bottom, 844, reason: 'full-bleed reading once chrome hides');

      state.toggleChrome();
      await tester.pumpAndSettle();
      expect(tester.getRect(surface).top, 56);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 80)),
      );
    });
  });

  group('note editor regressions', () {
    testWidgets('word count follows the note body while typing', (tester) async {
      late Directory directory;
      late LibraryStore store;
      late String subject;
      await tester.runAsync(() async {
        directory = await Directory.systemTemp.createTemp('studli-editor');
        store = LibraryStore(directory, factory: databaseFactoryFfiNoIsolate);
        await store.initialize();
        subject = await store.saveSubject('Biology');
      });
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(() async {
        await tester.runAsync(() async {
          await store.db.close();
          await directory.delete(recursive: true);
        });
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: libraryTheme(Brightness.light),
          home: NoteEditorPage(store: store, subjectId: subject),
        ),
      );
      await _settle(tester);
      expect(find.text('0 words'), findsOneWidget);

      await tester.enterText(find.byType(TextField).at(1), 'alpha beta gamma');
      await tester.pump();
      expect(find.text('3 words'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });
}
