import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/core/note_drafts.dart';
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
    await store.close();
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

  test(
    'legacy draft migration survives restart and a failed note save',
    () async {
      final subject = await store.saveSubject('Physics');
      final legacy = {
        'subjectId': subject,
        'body': 'Old notes',
        'document': '{"spans":[]}',
      };
      await store.putValue('draft:new', legacy);
      await store.putValue('draft:new:other', {
        'body': 'Second draft',
        'subjectId': subject,
      });
      final migrated = (await store.newDrafts()).singleWhere(
        (d) => d.id != 'other',
      );
      expect(await store.value('draft:new'), isNull);
      expect(await store.value('draft:new:${migrated.id}'), legacy);
      await store.close();
      store = LibraryStore(directory, factory: databaseFactoryFfiNoIsolate);
      await store.initialize();
      expect(
        (await store.newDrafts()).map((d) => d.id),
        unorderedEquals([migrated.id, 'other']),
      );
      await expectLater(
        store.saveNote(
          subjectId: 'deleted',
          title: 'Physics',
          body: 'Old notes',
          newDraftId: migrated.id,
        ),
        throwsFormatException,
      );
      expect(await store.value('draft:new:${migrated.id}'), legacy);
      await store.saveNote(
        subjectId: subject,
        title: 'Physics',
        body: 'Old notes',
        newDraftId: migrated.id,
      );
      expect((await store.newDrafts()).single.id, 'other');
    },
  );

  final bodyField = find.byWidgetPredicate(
    (w) => w is TextField && w.controller is NoteTextController,
  );

  test(
    'unreadable drafts cannot block healthy drafts or be silently removed',
    () async {
      await store.putValue('draft:new:good', {'body': 'Available'});
      await store.db.insert('meta', {'key': 'draft:new:bad', 'value': '{'});
      final drafts = await store.newDrafts();
      expect(drafts.singleWhere((d) => d.unavailable).id, 'bad');
      expect(drafts.singleWhere((d) => !d.unavailable).title, 'Available');
      expect(
        (await store.db.query(
          'meta',
          where: "key='draft:new:bad'",
        )).single['value'],
        '{',
      );
    },
  );

  testWidgets(
    'separate blank notes and explicit resume keep the right subject',
    (tester) async {
      final physics = await tester.runAsync(() => store.saveSubject('Physics'));
      final maths = await tester.runAsync(() => store.saveSubject('Maths'));
      Future<void> waitFor(Finder finder) async {
        for (var i = 0; i < 80 && finder.evaluate().isEmpty; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)),
          );
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(finder, findsOneWidget);
        await tester.pumpAndSettle();
      }

      Future<void> start(String subject) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: libraryTheme(Brightness.light),
            home: _Launcher(
              page: NoteEditorPage(store: store, subjectId: subject),
            ),
          ),
        );
        await tester.tap(find.text('Open note'));
        await waitFor(bodyField);
        expect(tester.widget<TextField>(bodyField).controller!.text, isEmpty);
      }

      for (final (subject, text) in [
        (physics!, 'Motion'),
        (maths!, 'Algebra'),
        (physics, 'Waves'),
      ]) {
        await start(subject);
        await tester.enterText(bodyField, text);
        await tester.pump();
        await tester.binding.handlePopRoute();
        await waitFor(find.text('Open note').hitTestable());
      }
      final drafts = await tester.runAsync(store.newDrafts);
      expect(drafts, hasLength(3));
      expect(drafts!.singleWhere((d) => d.title == 'Algebra').subjectId, maths);
      final context = tester.element(find.text('Open note'));
      final route = resumeNoteDraft(context, store);
      await waitFor(find.text('Algebra'));
      await tester.tap(find.text('Algebra'));
      await waitFor(find.text('Maths'));
      expect(tester.widget<TextField>(bodyField).controller!.text, 'Algebra');
      await tester.tap(find.text('Done'));
      await waitFor(find.text('Open note').hitTestable());
      await route;
      final remaining = await tester.runAsync(store.newDrafts);
      expect(
        remaining!.map((d) => d.title),
        unorderedEquals(['Motion', 'Waves']),
      );
      expect(
        (await tester.runAsync(
          () => store.materials(subjectId: maths),
        ))!.single.body,
        'Algebra',
      );
    },
  );

  testWidgets('failed draft writes keep the editor open until retry succeeds', (
    tester,
  ) async {
    await tester.runAsync(
      () => store.db.execute(
        "CREATE TRIGGER fail_draft BEFORE INSERT ON meta WHEN NEW.key LIKE 'draft:%' "
        "BEGIN SELECT RAISE(ABORT, 'disk full'); END",
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: libraryTheme(Brightness.light),
        home: _Launcher(page: NoteEditorPage(store: store)),
      ),
    );
    await tester.tap(find.text('Open note'));
    await settle(tester);
    await tester.enterText(bodyField, 'Keep this');
    await settle(tester);
    expect(find.text('Retry'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.byType(NoteEditorPage), findsOneWidget);
    await tester.runAsync(() => store.db.execute('DROP TRIGGER fail_draft'));
    await tester.tap(find.text('Retry'));
    await settle(tester);
    expect(find.text('Retry'), findsNothing);
    expect((await tester.runAsync(store.newDrafts))!.single.title, 'Keep this');
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('Open note'), findsOneWidget);
  });

  testWidgets('checklist controls reflect consecutive edits before autosave', (
    tester,
  ) async {
    final item = await tester.runAsync(() async {
      final subject = await store.saveSubject('Writing');
      final id = await store.saveNote(
        subjectId: subject,
        title: 'Tasks',
        body: '\u2610 One\n\u2610 Two',
      );
      return store.item(id);
    });
    await tester.pumpWidget(
      MaterialApp(
        home: NoteEditorPage(store: store, item: item!),
      ),
    );
    await settle(tester);
    final boxes = find.byType(LivingInkCheckbox);
    expect(boxes, findsNWidgets(2));
    await tester.tap(boxes.first);
    await tester.pump();
    await tester.tap(boxes.last);
    await tester.pump();
    expect(
      tester.widgetList<LivingInkCheckbox>(boxes).every((box) => box.checked),
      isTrue,
    );
    await settle(tester);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'format dock follows the keyboard and reverses without losing selection',
    (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpWidget(MaterialApp(home: NoteEditorPage(store: store)));
      await settle(tester);
      final field = find.byWidgetPredicate(
        (w) => w is TextField && w.controller is NoteTextController,
      );
      await tester.enterText(field, 'Keep this selection');
      final controller = tester.widget<TextField>(field).controller!;
      const selection = TextSelection(baseOffset: 0, extentOffset: 4);
      controller.selection = selection;
      tester.view.viewInsets = const FakeViewPadding(bottom: 260);
      await tester.pump();
      await tester.tap(find.bySemanticsLabel('Style'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(
        tester.getBottomLeft(find.byType(StudliFrost)).dy,
        lessThanOrEqualTo(480),
      );
      await tester.tap(find.byTooltip('Back to tools'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Style'), findsOneWidget);
      expect(controller.selection, selection);
      await settle(tester);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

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

  testWidgets(
    'clearing spans saves the draft, supports Undo and saves the note',
    (tester) async {
      late String noteId;
      await tester.runAsync(() async {
        final subject = await store.saveSubject('Biology');
        noteId = await store.saveNote(
          subjectId: subject,
          title: 'Styled note',
          body: 'Plain words',
          document: jsonEncode({
            'spans': [
              {'start': 0, 'end': 5, 'kind': 'bold'},
            ],
          }),
        );
      });
      final item = await tester.runAsync(() => store.item(noteId));
      await tester.pumpWidget(
        MaterialApp(
          theme: libraryTheme(Brightness.light),
          home: _Launcher(
            page: NoteEditorPage(store: store, item: item),
          ),
        ),
      );
      await tester.tap(find.text('Open note'));
      await settle(tester);
      await tester.tap(find.bySemanticsLabel('Style'));
      await tester.pumpAndSettle();
      final field = tester.widget<TextField>(
        find.byWidgetPredicate(
          (w) => w is TextField && w.controller is NoteTextController,
        ),
      );
      final controller = field.controller! as NoteTextController;
      for (var i = 0; i < 100; i++) {
        controller.selection = TextSelection.collapsed(offset: i % 10);
      }
      controller.value = controller.value.copyWith(
        composing: const TextRange(start: 0, end: 5),
      );
      controller.clearComposing();
      controller.selection = const TextSelection(
        baseOffset: 0,
        extentOffset: 5,
      );
      await settle(tester);

      Future<List> draftSpans() async {
        final draft = await store.value('draft:$noteId') as Map;
        return (jsonDecode(draft['document'] as String) as Map)['spans']
            as List;
      }

      expect(
        await tester.runAsync(() => store.value('draft:$noteId')),
        isNull,
        reason: 'Selecting text is not a document change.',
      );
      await tester.tap(find.bySemanticsLabel('Clear formatting'));
      await settle(tester);
      expect(controller.spans, isEmpty);
      await tester.runAsync(() async => expect(await draftSpans(), isEmpty));

      controller.selection = const TextSelection.collapsed(offset: 3);
      await tester.pump();
      await tester.tap(find.bySemanticsLabel('Undo'));
      await settle(tester);
      expect(controller.spans.single['kind'], 'bold');
      await tester.runAsync(
        () async => expect(await draftSpans(), hasLength(1)),
      );

      await tester.tap(find.bySemanticsLabel('Clear formatting'));
      await tester.pump();
      await tester.tap(find.text('Done'));
      await settle(tester);
      expect(find.text('Open note'), findsOneWidget);
      await tester.runAsync(() async {
        final saved = await store.item(noteId);
        expect((jsonDecode(saved!.document) as Map)['spans'], isEmpty);
        expect(await store.value('draft:$noteId'), isNull);
      });
    },
  );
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
