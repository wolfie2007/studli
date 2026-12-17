import 'dart:io';
import 'dart:convert';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/core/indexer.dart';
import 'package:study_library/core/models.dart';
import 'package:study_library/main.dart';
import 'package:study_library/ui/note_editor.dart';
import 'package:study_library/ui/design.dart';
import 'package:study_library/ui/reader_page.dart';
import 'package:study_library/ui/search_page.dart';

/// Writes one preview image.
///
/// Windows can still hold a mapped section on a file it wrote a moment ago,
/// and the write is then refused with "a file with a user-mapped section
/// open". A second attempt lands.
Future<void> writePreview(String name, List<int> bytes) async {
  final file = File('docs/studli-previews/$name.png');
  for (var attempt = 0; attempt < 3; attempt++) {
    try {
      await file.writeAsBytes(bytes, flush: true);
      return;
    } on FileSystemException {
      if (attempt == 2) rethrow;
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }
  }
}

void main() {
  testWidgets('Studli navigation, real fonts, extreme text and adaptive previews', (
    tester,
  ) async {
    debugDisableShadows = false;
    addTearDown(() => debugDisableShadows = true);
    for (final family in ['Satoshi', 'CabinetGrotesk']) {
      final loader = FontLoader(
        family == 'Satoshi' ? 'Satoshi' : 'Cabinet Grotesk',
      );
      for (final weight
          in family == 'Satoshi' ? [400, 500, 700] : [500, 700, 800]) {
        loader.addFont(rootBundle.load('assets/fonts/$family-$weight.ttf'));
      }
      await loader.load();
    }
    sqfliteFfiInit();
    late Directory directory;
    late LibraryStore store;
    await tester.runAsync(() async {
      directory = await Directory.systemTemp.createTemp('studli-ui');
      store = LibraryStore(directory, factory: databaseFactoryFfiNoIsolate);
      await store.initialize();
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
      tester.platformDispatcher.clearTextScaleFactorTestValue();
    });
    final key = GlobalKey();
    Future<void> settle() async {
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
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(store.lock.pendingOperations, 0);
      await tester.pump(const Duration(milliseconds: 400));
    }

    Future<void> capture(String name) async {
      await settle();
      expect(tester.takeException(), isNull, reason: name);
      await tester.runAsync(() async {
        final boundary =
            key.currentContext!.findRenderObject() as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 1);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await Directory('docs/studli-previews').create(recursive: true);
        await writePreview(name, bytes!.buffer.asUint8List());
        image.dispose();
      });
    }

    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: StudyLibraryApp(store: store, indexer: indexer),
      ),
    );
    await settle();
    await tester.pump(const Duration(seconds: 2));
    await capture('onboarding');
    await tester.runAsync(() async {
      await store.saveProfile({'name': '', 'complete': true});
      for (final e in [
        ('Operating Systems', 'ink'),
        ('Linear Algebra', 'orange'),
        ('Advanced Digital Signal Processing and Applications', 'paper'),
        ('Data Structures', 'paper'),
        ('Probability', 'ink'),
        ('Databases', 'paper'),
      ]) {
        await store.saveSubject(e.$1, cover: e.$2);
      }
      final id = (await store.subjects())
          .firstWhere((s) => s.name == 'Data Structures')
          .id;
      await store.saveNote(
        subjectId: id,
        title: 'Sorting cheat sheet',
        body:
            'Merge sort divides a sequence and merges the sorted halves. Binary trees help organize data.',
      );
      final note = await store.saveNote(
        subjectId: id,
        title: 'Banker’s algorithm: exam notes',
        body:
            'Need = Max − Allocation. Grant a request only if the state after granting is still safe.',
      );
      await store.toggleFavorite((await store.item(note))!);
      await store.reorderSubjects(
        (await store.subjects()).map((s) => s.id).toList(),
      );
    });
    await capture('library');
    await tester.tap(find.text('Data Structures').first);
    await capture('subject');
    expect(find.bySemanticsLabel('Library'), findsWidgets);
    expect(find.bySemanticsLabel('Settings'), findsWidgets);
    expect(
      tester.getRect(find.bySemanticsLabel('Settings').first).bottom,
      lessThanOrEqualTo(844),
    );
    await tester.tap(find.text('Banker’s algorithm: exam notes').first);
    await capture('note');
    await tester.tap(find.bySemanticsLabel('Style'));
    await capture('note-format');
    await tester.tap(find.byTooltip('Back to tools'));
    await settle();
    await tester.tap(find.byTooltip('Back').first);
    await settle();
    await tester.tap(find.byTooltip('Back').first);
    await settle();
    await tester.tap(find.text('Search your library').first);
    await settle();
    await tester.enterText(find.byType(TextField).first, 'binary treess');
    await capture('search');
    expect(find.text('Sorting cheat sheet'), findsOneWidget);
    // The floating chrome steps aside while a text field has focus, so the
    // keyboard is dismissed first and the tab is switched after it (V6).
    FocusManager.instance.primaryFocus?.unfocus();
    await settle();
    await tester.tap(find.byTooltip('Back').first);
    await settle();
    await tester.tap(find.bySemanticsLabel('Favourites').first);
    await capture('favorites');
    expect(tester.testTextInput.isVisible, isFalse);
    for (final (type, label) in <(String?, String)>[
      (null, 'All'),
      ('pdf', 'PDFs'),
      ('note', 'Notes'),
      ('image', 'Images'),
    ]) {
      final filters = find.byType(TypeFilters).hitTestable();
      final button = find
          .ancestor(
            of: find.descendant(of: filters, matching: find.text(label)),
            matching: find.byType(InkWell),
          )
          .first;
      final bounds = tester.getRect(button);
      await tester.tapAt(Offset(bounds.left + 8, bounds.top + 8));
      await settle();
      expect(tester.widget<TypeFilters>(filters).value, type);
    }
    await tester.tap(find.bySemanticsLabel('Settings').first);
    await capture('settings');
    expect(tester.testTextInput.isVisible, isFalse);
    await tester.runAsync(() => store.setSetting('theme', 'dark'));
    await tester.pump();
    await capture('settings-dark');
    await tester.tap(find.bySemanticsLabel('Library').first);
    await capture('library-dark');
    await tester.tap(find.text('Data Structures').first);
    await settle();
    await tester.tap(find.text('Banker’s algorithm: exam notes').first);
    await capture('note-dark');
    await tester.tap(find.byTooltip('Back').first);
    await settle();
    await tester.tap(find.byTooltip('Back').first);
    await settle();
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    await capture('library-large-dark');
    tester.view.physicalSize = const Size(844, 390);
    await capture('library-landscape');
    tester.view.physicalSize = const Size(1024, 768);
    await capture('library-tablet');
    await tester.runAsync(() => store.setSetting('theme', 'light'));
    await capture('library-tablet-light');
    tester.view.physicalSize = const Size(320, 640);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    await capture('library-small-large');
    // Keep the subject clear of the floating navigation at double text size.
    await Scrollable.ensureVisible(
      tester.element(find.text('Operating Systems').first),
      alignment: 0.5,
    );
    await settle();
    await tester.tap(find.text('Operating Systems').first);
    await capture('subject-small-large');
    await tester.tap(find.byTooltip('Add material').first);
    await capture('add-material-small-large');
    await tester.tap(find.byTooltip('Close').first);
    await settle();
    await tester.tap(find.byTooltip('Back').first);
    await settle();
    await tester.tap(find.bySemanticsLabel('Settings').first);
    await capture('settings-small-large');
    await tester.scrollUntilVisible(
      find.text('About Studli'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.ensureVisible(find.text('About Studli'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('About Studli'));
    await capture('about-small-large');
    tester.view.physicalSize = const Size(390, 844);
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    late String checklistId;
    const checklistText =
        'Before the exam:\n☐ Review the four necessary conditions\n☐ Compare prevention and avoidance\nBanker’s algorithm checks whether the next state remains safe.';
    await tester.runAsync(() async {
      checklistId = await store.saveNote(
        subjectId: (await store.subjects()).first.id,
        title: 'Deadlock revision',
        body: checklistText,
        document: jsonEncode({
          'spans': [
            {'start': 0, 'end': 15, 'kind': 'bold'},
            {
              'start': checklistText.indexOf('Banker'),
              'end': checklistText.indexOf('Banker') + 18,
              'kind': 'highlight',
            },
          ],
          'attachments': [],
        }),
      );
    });
    final checklistItem = await tester.runAsync(() => store.item(checklistId));
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: libraryTheme(Brightness.light),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        NoteEditorPage(store: store, item: checklistItem!),
                  ),
                ),
                child: const Text('Open checklist note'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open checklist note'));
    await capture('note-checklist');
    expect(find.byType(LivingInkCheckbox), findsNWidgets(2));
    await tester.tap(find.byType(LivingInkCheckbox).first);
    await settle();
    expect(
      tester
          .widget<LivingInkCheckbox>(find.byType(LivingInkCheckbox).first)
          .checked,
      isTrue,
    );
    // Tapping the row text edits in place; the dock stays out of the way.
    await tester.tap(
      find.textContaining('Review the four necessary conditions').first,
    );
    await settle();
    final bodyField = find.byWidgetPredicate(
      (w) => w is TextField && w.controller is NoteTextController,
    );
    final controller =
        tester.widget<TextField>(bodyField).controller! as NoteTextController;
    controller.selection = TextSelection(
      baseOffset: controller.text.indexOf('☑'),
      extentOffset: controller.text.indexOf('\nBanker'),
    );
    await tester.tap(find.bySemanticsLabel('Numbers'));
    await settle();
    expect(
      controller.text,
      contains(
        '1. Review the four necessary conditions\n2. Compare prevention and avoidance',
      ),
    );
    final marker = controller.spans.singleWhere(
      (s) => s['kind'] == 'highlight',
    );
    expect(
      controller.text.substring(marker['start'] as int, marker['end'] as int),
      'Banker’s algorithm',
    );
    await tester.tap(find.text('Done'));
    await settle();
    await tester.runAsync(() async {
      expect(
        (await store.item(checklistId))!.body,
        contains('2. Compare prevention'),
      );
    });
    await tester.pumpWidget(const SizedBox.shrink());
    debugDisableShadows = true;
  });
  testWidgets('reader overlay chrome floats and the page reclaims space', (
    tester,
  ) async {
    debugDisableShadows = false;
    addTearDown(() => debugDisableShadows = true);
    sqfliteFfiInit();
    late Directory directory;
    late LibraryStore store;
    await tester.runAsync(() async {
      directory = await Directory.systemTemp.createTemp('studli-reader-ui');
      store = LibraryStore(directory, factory: databaseFactoryFfiNoIsolate);
      await store.initialize();
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, 1160, 1640),
        Paint()..color = const Color(0xFFFFFFFF),
      );
      final line = Paint()..color = const Color(0xFFDDDAD2);
      for (var i = 0; i < 24; i++) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(120, 160.0 + i * 56, 920 - (i % 5) * 140, 18),
            const Radius.circular(9),
          ),
          line,
        );
      }
      final image = await recorder.endRecording().toImage(1160, 1640);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      await File(
        store.fileFor('reader-page').path,
      ).writeAsBytes(data!.buffer.asUint8List());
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
    final key = GlobalKey();
    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 60)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> capture(String name) async {
      await settle();
      expect(tester.takeException(), isNull, reason: name);
      await tester.runAsync(() async {
        final boundary =
            key.currentContext!.findRenderObject() as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 1);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await Directory('docs/studli-previews').create(recursive: true);
        await writePreview(name, bytes!.buffer.asUint8List());
        image.dispose();
      });
    }

    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: libraryTheme(Brightness.light),
          home: ReaderPage(
            store: store,
            indexer: indexer,
            item: MaterialItem({
              'id': 'reader-image',
              'subjectId': 'subject',
              'subjectName': 'Operating Systems',
              'title': 'Memory management',
              'filename': 'memory-management.png',
              'type': 'image',
              'fileId': 'reader-page',
              'added': DateTime.now().millisecondsSinceEpoch,
            }),
          ),
        ),
      ),
    );
    await capture('reader-image');
    final dynamic state = tester.state(find.byType(ReaderPage));
    state.toggleChrome();
    await capture('reader-image-chrome-hidden');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    debugDisableShadows = true;
  });
  test('note formatting ranges follow insertion and deletion', () {
    final c = NoteTextController()..text = 'Safe state';
    c.selection = const TextSelection(baseOffset: 0, extentOffset: 4);
    c.toggleStyle('highlight');
    c.value = const TextEditingValue(
      text: 'A Safe state',
      selection: TextSelection.collapsed(offset: 2),
    );
    expect(c.spans.single['start'], 2);
    expect(c.spans.single['end'], 6);
    c.value = const TextEditingValue(
      text: 'A state',
      selection: TextSelection.collapsed(offset: 2),
    );
    expect(c.spans, isEmpty);
    c.dispose();
  });
  testWidgets('large navigation retains four accessible destinations', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        theme: libraryTheme(Brightness.dark),
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: Scaffold(
            bottomNavigationBar: StudliNav(selected: 0, onTap: (_) {}),
          ),
        ),
      ),
    );
    expect(find.bySemanticsLabel('Library'), findsWidgets);
    expect(find.bySemanticsLabel('Settings'), findsWidgets);
    expect(tester.takeException(), isNull);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    semantics.dispose();
  });
}
