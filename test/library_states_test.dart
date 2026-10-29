import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:study_library/core/indexer.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/ui/design.dart';
import 'package:study_library/ui/library_shell.dart';

void main() {
  sqfliteFfiInit();

  late Directory directory;
  late LibraryStore store;
  late LibraryIndexer indexer;

  /// The Library has looping artwork, so it never truly settles. The app's
  /// own tests pump it by hand.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 60)),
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

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('studli-states');
    store = LibraryStore(directory, factory: databaseFactoryFfiNoIsolate);
    await store.initialize();
    indexer = LibraryIndexer(store)..paused = true;
  });

  tearDown(() async {
    indexer.close();
    await store.close();
    if (await directory.exists()) await directory.delete(recursive: true);
  });

  group('the favorites pane', () {
    testWidgets('tells nothing yet from nothing matched', (tester) async {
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
              favorites: true,
              onAdd: ({subjectId}) async {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Nothing saved yet: an invitation, not a search that failed.
      expect(find.text('No favorites yet.'), findsOneWidget);
      expect(find.text('Clear search'), findsNothing);

      await tester.enterText(find.byType(TextField), 'zzz');
      await tester.pumpAndSettle();
      expect(find.textContaining('zzz'), findsWidgets);
      expect(find.text('Clear search'), findsOneWidget);
      expect(find.text('No favorites yet.'), findsNothing);

      // The reset puts the pane back.
      await tester.tap(find.text('Clear search'));
      await tester.pumpAndSettle();
      expect(find.text('No favorites yet.'), findsOneWidget);
      expect(find.text('Clear search'), findsNothing);
    });

    testWidgets('says when a type filter is what is hiding everything', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.runAsync(() async {
        final subject = await store.saveSubject('Biology');
        final note = await store.saveNote(
          subjectId: subject,
          title: 'Cell revision',
          body: 'Mitochondria make energy.',
        );
        await store.toggleFavorite((await store.item(note))!);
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
      await tester.pumpAndSettle();
      expect(find.text('Cell revision'), findsOneWidget);

      // Filter to PDFs: the note is hidden, and the pane says so.
      await tester.tap(find.text('PDFs'));
      await tester.pumpAndSettle();
      expect(find.textContaining('No PDFs in your favorites.'), findsOneWidget);
      expect(find.text('Show all types'), findsOneWidget);

      await tester.tap(find.text('Show all types'));
      await tester.pumpAndSettle();
      expect(find.text('Cell revision'), findsOneWidget);
    });
  });

  group('the library header', () {
    testWidgets(
      'connected shortcut and continue row fit a narrow large-text header',
      (tester) async {
        tester.view.physicalSize = const Size(320, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.runAsync(() async {
          final subject = await store.saveSubject('Biology');
          final note = await store.saveNote(
            subjectId: subject,
            title: 'A very long document title to keep reading',
            body: 'Text',
          );
          await store.setSetting('continueItem', note);
          await store.setSetting('classroomConnected', true);
        });
        await tester.pumpWidget(
          MaterialApp(
            theme: libraryTheme(Brightness.light),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: Scaffold(
              body: LibraryHome(
                store: store,
                indexer: indexer,
                onAdd: ({subjectId}) async {},
              ),
            ),
          ),
        );
        await settle(tester);
        expect(find.bySemanticsLabel('Google Classroom'), findsOneWidget);
        expect(find.byTooltip('Hide continue reading'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('offers to continue the last material', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.runAsync(() async {
        final subject = await store.saveSubject('Biology');
        final note = await store.saveNote(
          subjectId: subject,
          title: 'Cell revision',
          body: 'Mitochondria make energy.',
        );
        await store.setSetting('continueItem', note);
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: libraryTheme(Brightness.light),
          home: Scaffold(
            body: LibraryHome(
              store: store,
              indexer: indexer,
              onAdd: ({subjectId}) async {},
            ),
          ),
        ),
      );
      await settle(tester);

      expect(find.textContaining('Continue'), findsOneWidget);
      expect(find.textContaining('Cell revision'), findsOneWidget);
      expect(find.textContaining('your note'), findsNothing);

      // The card can be put away, and then it stays away.
      await tester.tap(find.byTooltip('Hide continue reading'));
      await settle(tester);
      expect(find.textContaining('Continue'), findsNothing);
      expect(store.settings['continueItem'], isNull);
    });

    testWidgets('says nothing about continuing when nothing was read', (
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
            body: LibraryHome(
              store: store,
              indexer: indexer,
              onAdd: ({subjectId}) async {},
            ),
          ),
        ),
      );
      await settle(tester);
      expect(find.textContaining('Continue'), findsNothing);
    });
  });

  group('the search rows', () {
    test('a deleted material leaves no tokens or pages behind', () async {
      final subject = await store.saveSubject('Biology');
      final note = await store.saveNote(
        subjectId: subject,
        title: 'Cell revision',
        body: 'Mitochondria make energy.',
      );
      expect(
        await store.db.query(
          'tokens',
          where: 'materialId=?',
          whereArgs: [note],
        ),
        isNotEmpty,
      );

      await store.deleteItem(note);
      // The undo window closes.
      await store.db.update(
        'materials',
        {'deletedUntil': 0},
        where: 'id=?',
        whereArgs: [note],
      );
      await store.purgeDeleted();

      expect(
        await store.db.query(
          'tokens',
          where: 'materialId=?',
          whereArgs: [note],
        ),
        isEmpty,
      );
      expect(
        await store.db.query('pages', where: 'materialId=?', whereArgs: [note]),
        isEmpty,
      );
    });

    test('rows without a material are swept away', () async {
      final subject = await store.saveSubject('Biology');
      final note = await store.saveNote(
        subjectId: subject,
        title: 'Cell revision',
        body: 'Mitochondria make energy.',
      );
      // A row left behind by an older build, written while the foreign keys
      // were not enforced.
      await store.db.execute('PRAGMA foreign_keys=OFF');
      await store.db.insert('tokens', {
        'token': 'orphan',
        'materialId': 'no-such-material',
        'page': 0,
        'field': 'title',
      });
      await store.db.execute('PRAGMA foreign_keys=ON');
      await store.pruneSearchRows();
      expect(
        await store.db.query(
          'tokens',
          where: 'materialId=?',
          whereArgs: ['no-such-material'],
        ),
        isEmpty,
      );
      // The rows that belong to a material are left alone.
      expect(
        await store.db.query(
          'tokens',
          where: 'materialId=?',
          whereArgs: [note],
        ),
        isNotEmpty,
      );
    });
  });
}
