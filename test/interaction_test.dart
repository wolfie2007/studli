import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/core/indexer.dart';
import 'package:study_library/core/models.dart';
import 'package:study_library/ui/design.dart';
import 'package:study_library/ui/library_shell.dart';
import 'package:study_library/ui/note_editor.dart';
import 'package:study_library/ui/search_page.dart';
import 'package:study_library/ui/subject_forms.dart';

void main() {
  testWidgets(
    'starred file actions, searchable move destination and delete Undo',
    (tester) async {
      sqfliteFfiInit();
      late Directory directory;
      late LibraryStore store;
      late String note, target;
      await tester.runAsync(() async {
        directory = await Directory.systemTemp.createTemp('studli-actions');
        store = LibraryStore(directory, factory: databaseFactoryFfiNoIsolate);
        await store.initialize();
        final source = await store.saveSubject('Biology');
        target = await store.saveSubject('Computer Architecture');
        note = await store.saveNote(
          subjectId: source,
          title: 'Cell revision',
          body: 'Mitochondria make energy.',
        );
        await store.toggleFavorite((await store.item(note))!);
      });
      final indexer = LibraryIndexer(store)..paused = true;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      Future<void> settle() async {
        for (var i = 0; i < 10; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 40)),
          );
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(tester.takeException(), isNull);
      }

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
            body: MaterialsList(
              store: store,
              indexer: indexer,
              favorites: true,
              onAdd: ({subjectId}) async {},
            ),
          ),
        ),
      );
      await settle();
      expect(find.byTooltip('Actions for Cell revision'), findsOneWidget);
      await tester.tap(find.byTooltip('Actions for Cell revision'));
      await settle();
      await tester.tap(find.text('Move to another subject'));
      await settle();
      await tester.tap(
        find.descendant(
          of: find.byType(SubjectSelector),
          matching: find.text('Biology'),
        ),
      );
      await settle();
      await tester.enterText(
        find.byWidgetPredicate(
          (w) => w is TextField && w.decoration?.hintText == 'Find a subject',
        ),
        'arch',
      );
      await tester.pump();
      await tester.tap(find.text('Computer Architecture'));
      await settle();
      await tester.tap(find.text('Move material'));
      await settle();
      await tester.runAsync(() async {
        final moved = (await store.item(note))!;
        expect(moved.subjectId, target);
        expect(moved.favorite, isTrue);
        expect(moved.body, 'Mitochondria make energy.');
      });
      await tester.tap(find.byTooltip('Actions for Cell revision'));
      await settle();
      await tester.ensureVisible(find.text('Delete material'));
      await tester.tap(find.text('Delete material'));
      await settle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete material'));
      await settle();
      expect(find.text('Cell revision'), findsNothing);
      // Allow the snackbar entrance after the asynchronous storage commit.
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Undo'));
      await settle();
      expect(find.text('Cell revision'), findsOneWidget);
      await tester.runAsync(() async {
        expect((await store.item(note))!.favorite, isTrue);
        expect((await store.item(note))!.subjectId, target);
      });
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('materials list scroll physics follow the platform', (
    tester,
  ) async {
    sqfliteFfiInit();
    late Directory directory;
    late LibraryStore store;
    await tester.runAsync(() async {
      directory = await Directory.systemTemp.createTemp('studli-physics');
      store = LibraryStore(directory, factory: databaseFactoryFfiNoIsolate);
      await store.initialize();
    });
    final indexer = LibraryIndexer(store)..paused = true;
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(() async {
      debugDefaultTargetPlatformOverride = null;
      indexer.close();
      await tester.runAsync(() async {
        await store.db.close();
        await directory.delete(recursive: true);
      });
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    Future<ScrollPhysics?> parentPhysics() async {
      await tester.pumpWidget(
        MaterialApp(
          theme: libraryTheme(Brightness.light),
          home: Scaffold(
            body: MaterialsList(
              store: store,
              indexer: indexer,
              favorites: true,
              onAdd: ({subjectId}) async {},
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
      for (final list in tester.widgetList<ListView>(find.byType(ListView))) {
        final physics = list.physics;
        if (physics is AlwaysScrollableScrollPhysics) return physics.parent;
      }
      return null;
    }

    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(await parentPhysics(), isA<ClampingScrollPhysics>());
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(await parentPhysics(), isA<BouncingScrollPhysics>());
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('a search result can be starred without a long press', (
    tester,
  ) async {
    sqfliteFfiInit();
    late Directory directory;
    late LibraryStore store;
    late String noteId;
    await tester.runAsync(() async {
      directory = await Directory.systemTemp.createTemp('studli-search');
      store = LibraryStore(directory, factory: databaseFactoryFfiNoIsolate);
      await store.initialize();
      final subject = await store.saveSubject('Biology');
      noteId = await store.saveNote(
        subjectId: subject,
        title: 'Cell revision',
        body: 'Mitochondria make energy.',
      );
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
    Future<void> settle() async {
      for (var i = 0; i < 8; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await tester.pumpWidget(
      MaterialApp(
        theme: libraryTheme(Brightness.light),
        home: Scaffold(
          body: SearchPage(store: store, indexer: indexer, active: true),
        ),
      ),
    );
    await settle();
    await tester.enterText(
      find.byWidgetPredicate(
        (w) =>
            w is TextField && w.decoration?.hintText == 'Search your library',
      ),
      'Mitochondria',
    );
    await tester.pump(const Duration(milliseconds: 400));
    await settle();
    expect(find.text('Cell revision'), findsOneWidget);
    // The result header carries its own actions (U2).
    expect(find.byTooltip('Add to favorites'), findsOneWidget);
    expect(find.byTooltip('More actions'), findsOneWidget);
    await tester.tap(find.byTooltip('Add to favorites'));
    await settle();
    await tester.runAsync(() async {
      expect((await store.item(noteId))!.favorite, isTrue);
    });
  });

  testWidgets(
    'the note editor keeps saved content and saves a draft before leaving',
    (tester) async {
      sqfliteFfiInit();
      late Directory directory;
      late LibraryStore store;
      late MaterialItem note;
      await tester.runAsync(() async {
        directory = await Directory.systemTemp.createTemp('studli-note');
        store = LibraryStore(directory, factory: databaseFactoryFfiNoIsolate);
        await store.initialize();
        final subject = await store.saveSubject('Biology');
        final id = await store.saveNote(
          subjectId: subject,
          title: 'Cell revision',
          body: 'Mitochondria make energy.',
        );
        note = (await store.item(id))!;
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
      Future<void> settle() async {
        for (var i = 0; i < 8; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 40)),
          );
          await tester.pump(const Duration(milliseconds: 100));
        }
        for (var i = 0; i < 100 && store.lock.pendingOperations > 0; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump(const Duration(milliseconds: 50));
        }
        expect(store.lock.pendingOperations, 0);
      }

      await tester.pumpWidget(
        MaterialApp(
          theme: libraryTheme(Brightness.light),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => NoteEditorPage(store: store, item: note),
                  ),
                ),
                child: const Text('Open note'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open note'));
      await settle();
      await tester.enterText(
        find.byWidgetPredicate(
          (w) => w is TextField && w.decoration?.hintText == 'Untitled note',
        ),
        'Cell revision edited',
      );
      await tester.pump(const Duration(milliseconds: 600));
      await settle();
      // Back keeps the draft and leaves the saved note alone.
      await tester.tap(find.byTooltip('Back').first);
      await settle();
      expect(find.text('Open note'), findsOneWidget);
      await tester.runAsync(() async {
        final saved = (await store.item(note.id))!;
        expect(saved.body, 'Mitochondria make energy.');
        expect(saved.title, 'Cell revision');
        final draft = await store.value('draft:${note.id}') as Map?;
        expect(draft?['title'], 'Cell revision edited');
      });
    },
  );
}
