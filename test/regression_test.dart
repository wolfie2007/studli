import 'dart:convert';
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

    test(
      'material edits notify the relevant item, not the whole library',
      () async {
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
      },
    );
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
          home: Scaffold(
            body: SearchPage(store: store, indexer: indexer),
          ),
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
            body: SearchPage(store: store, indexer: indexer, subject: subject),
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
          home: Scaffold(
            body: SearchPage(store: store, indexer: indexer),
          ),
        ),
      );
      await _settle(tester);
      await tester.enterText(find.byType(TextField).first, 'photosynthesis');
      await tester.pump();

      final field = tester.getRect(find.byType(TextField));
      final input = tester.getRect(find.byType(EditableText));
      final icon = tester.getRect(
        find
            .byWidgetPredicate((w) => w is AppIcon && w.icon == AppIcons.search)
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
      expect(
        find.byType(StudliFrost),
        findsNothing,
        reason: 'a missing PDF has one recovery surface, not an opening dock',
      );
      var rect = tester.getRect(surface);
      expect(rect.top, 56, reason: 'page clears the floating toolbar');
      expect(
        rect.bottom,
        844,
        reason: 'recovery has no duplicate dock taking its space',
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
    testWidgets('word count follows the note body while typing', (
      tester,
    ) async {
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

      await tester.enterText(
        find.byWidgetPredicate(
          (widget) =>
              widget is TextField && widget.controller is NoteTextController,
        ),
        'alpha beta gamma',
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('3 words'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets(
      'note editor renders a screenshot attachment and removes it from actions',
      (tester) async {
        late Directory directory;
        late LibraryStore store;
        late String subject;
        late MaterialItem noteItem;

        await tester.runAsync(() async {
          directory = await Directory.systemTemp.createTemp('note_attach_test');
          store = LibraryStore(directory, factory: databaseFactoryFfiNoIsolate);
          await store.initialize();
          subject = await store.saveSubject('Physics');

          final imgFile = File('${directory.path}/test_board.png');
          await imgFile.writeAsBytes(const [
            0x89,
            0x50,
            0x4e,
            0x47,
            0x0d,
            0x0a,
            0x1a,
            0x0a,
            0x00,
            0x00,
            0x00,
            0x0d,
            0x49,
            0x48,
            0x44,
            0x52,
            0x00,
            0x00,
            0x00,
            0x01,
            0x00,
            0x00,
            0x00,
            0x01,
            0x08,
            0x06,
            0x00,
            0x00,
            0x00,
            0x1f,
            0x15,
            0xc4,
            0x89,
            0x00,
            0x00,
            0x00,
            0x0a,
            0x49,
            0x44,
            0x41,
            0x54,
            0x78,
            0x9c,
            0x63,
            0x00,
            0x01,
            0x00,
            0x00,
            0x05,
            0x00,
            0x01,
            0x0d,
            0x0a,
            0x2d,
            0xb4,
            0x00,
            0x00,
            0x00,
            0x00,
            0x49,
            0x45,
            0x4e,
            0x44,
            0xae,
            0x42,
            0x60,
            0x82,
          ]);
          final imgId = (await store.importFile(
            IncomingFile(
              path: imgFile.path,
              name: 'diagram.png',
              size: await imgFile.length(),
              type: 'image',
            ),
            subjectId: subject,
            title: 'Diagram',
          ))!;
          final img = (await store.item(imgId))!;
          final noteId = await store.saveNote(
            subjectId: subject,
            title: 'Wave Equations',
            body: 'Check the attached graph.',
            document: jsonEncode({
              'spans': [],
              'attachments': [
                {'hash': img.hash, 'name': 'Diagram'},
              ],
            }),
          );
          noteItem = (await store.item(noteId))!;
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
            home: NoteEditorPage(store: store, item: noteItem),
          ),
        );
        await _settle(tester);

        expect(find.text('Diagram'), findsOneWidget);
        expect(find.byTooltip('Image actions'), findsOneWidget);

        await tester.tap(find.byTooltip('Image actions'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Remove from note'));
        await tester.pumpAndSettle();

        expect(find.text('Diagram'), findsNothing);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  });
}
