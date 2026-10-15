import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/core/indexer.dart';
import 'package:study_library/ui/design.dart';
import 'package:study_library/ui/library_shell.dart';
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
      await tester.tap(find.text('Use this subject'));
      await settle();
      await tester.tap(find.text('Move file'));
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
      await tester.tap(find.text('Delete file'));
      await settle();
      expect(find.text('Cell revision'), findsNothing);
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
}
