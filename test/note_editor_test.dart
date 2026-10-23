import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/ui/design.dart';
import 'package:study_library/ui/note_editor.dart';

void main() {
  sqfliteFfiInit();

  late Directory directory;
  late LibraryStore store;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('studli-note');
    store = LibraryStore(directory, factory: databaseFactoryFfiNoIsolate);
    await store.initialize();
  });

  tearDown(() async {
    await store.db.close();
    if (await directory.exists()) await directory.delete(recursive: true);
  });

  Future<void> settle(WidgetTester tester) async {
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

  testWidgets('the dock names four tools and style opens a two-row bar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: libraryTheme(Brightness.light),
        home: NoteEditorPage(store: store),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('Style'), findsOneWidget);
    expect(find.bySemanticsLabel('Highlight'), findsOneWidget);
    expect(find.bySemanticsLabel('Checklist'), findsOneWidget);
    expect(find.bySemanticsLabel('Images'), findsOneWidget);
    expect(find.text('Edit note text'), findsNothing);
    expect(find.text('Text style'), findsNothing);

    await tester.tap(find.bySemanticsLabel('Style'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Bold'), findsOneWidget);
    expect(find.bySemanticsLabel('Underline'), findsOneWidget);
    expect(find.bySemanticsLabel('Heading'), findsOneWidget);
    expect(find.bySemanticsLabel('Undo'), findsOneWidget);
    expect(find.bySemanticsLabel('Redo'), findsOneWidget);

    await tester.tap(
      find.byWidgetPredicate(
        (w) => w is TextField && w.controller is NoteTextController,
      ),
    );
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Hide keyboard'));
    await tester.pump();
    expect(find.bySemanticsLabel('Hide keyboard'), findsNothing);
  });

  testWidgets('the style bar holds at 320 dp with 2x text', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        theme: libraryTheme(Brightness.light),
        home: NoteEditorPage(store: store),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('Style'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Bold'), findsOneWidget);
    expect(find.bySemanticsLabel('Clear formatting'), findsOneWidget);
    expect(find.bySemanticsLabel('Undo'), findsOneWidget);
    expect(find.bySemanticsLabel('Redo'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a title-only note saves without a body', (tester) async {
    late String subject;
    await tester.runAsync(() async {
      subject = await store.saveSubject('Biology');
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: libraryTheme(Brightness.light),
        home: _Launcher(
          page: NoteEditorPage(store: store, subjectId: subject),
        ),
      ),
    );
    await tester.tap(find.text('Open note'));
    await settle(tester);
    await tester.enterText(
      find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.hintText == 'Untitled note',
      ),
      'Title only',
    );
    await tester.tap(find.text('Done'));
    await settle(tester);
    expect(find.text('Open note'), findsOneWidget);
    await tester.runAsync(() async {
      final items = await store.subjects();
      expect(items, isNotEmpty);
      final notes = await store.materials(subjectId: subject);
      expect(notes, hasLength(1));
      expect(notes.single.title, 'Title only');
      expect(notes.single.body, isEmpty);
    });
  });
}

class _Launcher extends StatelessWidget {
  final Widget page;
  const _Launcher({required this.page});

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Builder(
      builder: (context) => TextButton(
        onPressed: () =>
            Navigator.push(context, MaterialPageRoute(builder: (_) => page)),
        child: const Text('Open note'),
      ),
    ),
  );
}
