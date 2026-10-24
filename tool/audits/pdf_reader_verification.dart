// Native reader verification and a persistent emulator preview. Screenshots
// use adb screencap/pull; do not convert Flutter's surface while resizing it.
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:study_library/core/indexer.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/core/models.dart';
import 'package:study_library/ui/design.dart';
import 'package:study_library/ui/reader_page.dart';
import 'package:study_library/ui/pdf_reader_controls.dart';

List<int> readerFixture() {
  const count = 12;
  final font = count + 3;
  final objects = <String>[
    '<< /Type /Catalog /Pages 2 0 R >>',
    '<< /Type /Pages /Kids [${List.generate(count, (i) => '${i + 3} 0 R').join(' ')}] /Count $count >>',
    for (var i = 0; i < count; i++)
      '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 420 595] /Resources << /Font << /F1 $font 0 R >> >> /Contents ${font + i + 1} 0 R >>',
    '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',
    for (var i = 0; i < count; i++)
      (() {
        final text = StringBuffer(
          'BT /F1 22 Tf 36 500 Td (Data structures) Tj ET\nBT /F1 11 Tf 36 474 Td (Revision ${i + 1}) Tj ET\n',
        );
        for (var line = 0; line < 12; line++) {
          final copy = i == 1
              ? 'A diagram of linked nodes and ordered values.'
              : line == 2
              ? 'Binary trees organize data.'
              : 'Each node connects a value to its next branch.';
          text.writeln('BT /F1 12 Tf 36 ${425 - line * 23} Td ($copy) Tj ET');
        }
        text.writeln(
          '0.8 0.8 0.8 RG 36 108 m 384 108 l S\nBT /F1 10 Tf 36 80 Td (Lecture notes - page ${i + 1}) Tj ET',
        );
        final stream = text.toString();
        return '<< /Length ${stream.length} >>\nstream\n${stream}endstream';
      })(),
  ];
  var result = '%PDF-1.4\n';
  final offsets = <int>[0];
  for (var i = 0; i < objects.length; i++) {
    offsets.add(result.length);
    result += '${i + 1} 0 obj\n${objects[i]}\nendobj\n';
  }
  final xref = result.length;
  result += 'xref\n0 ${objects.length + 1}\n0000000000 65535 f \n';
  for (final offset in offsets.skip(1)) {
    result += '${offset.toString().padLeft(10, '0')} 00000 n \n';
  }
  result +=
      'trailer\n<< /Size ${objects.length + 1} /Root 1 0 R >>\nstartxref\n$xref\n%%EOF';
  return ascii.encode(result);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('PDF toolbar, mixed search, bookmarks and stable viewport', (
    tester,
  ) async {
    final support = await getApplicationSupportDirectory();
    final root = await Directory(
      '${support.path}/pdf-reader-verification',
    ).create(recursive: true);
    final store = LibraryStore(root);
    await store.initialize();
    final indexer = LibraryIndexer(store)..paused = true;
    final subjects = await store.subjects();
    final subject = subjects.isEmpty
        ? await store.saveSubject('Data Structures')
        : subjects.first.id;
    final materials = await store.db.query('materials', limit: 1);
    String id;
    if (materials.isEmpty) {
      final file = await File(
        '${root.path}/revision.pdf',
      ).writeAsBytes(readerFixture());
      id = (await store.importFile(
        IncomingFile(
          path: file.path,
          name: 'revision.pdf',
          size: await file.length(),
          type: 'pdf',
        ),
        subjectId: subject,
        title: 'Data structures',
      ))!;
    } else {
      id = materials.first['id'] as String;
    }
    await store.setSetting('bookmarks:$id', <int>[]);
    await store.updateItem(id, {'page': 1});
    await store.db.update(
      'materials',
      {'indexed': 0, 'state': 'queued'},
      where: 'id=?',
      whereArgs: [id],
    );
    await store.db.delete('pages', where: 'materialId=?', whereArgs: [id]);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: libraryTheme(Brightness.light),
        darkTheme: libraryTheme(Brightness.dark),
        home: ReaderPage(
          store: store,
          indexer: indexer,
          item: (await store.item(id))!,
        ),
      ),
    );
    Future<void> frames([int count = 15]) async {
      for (var i = 0; i < count; i++) {
        await tester.pump(const Duration(milliseconds: 60));
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    }

    for (var i = 0; i < 80; i++) {
      await frames(1);
      final found = find.byType(PdfViewer);
      if (found.evaluate().isNotEmpty &&
          tester.widget<PdfViewer>(found).controller!.isReady &&
          find.byType(PdfReaderToolbar).evaluate().isNotEmpty) {
        break;
      }
    }
    await frames();
    final controller = tester
        .widget<PdfViewer>(find.byType(PdfViewer))
        .controller!;
    expect(controller.isReady, isTrue);
    final dynamic state = tester.state(find.byType(ReaderPage));
    final size = controller.viewSize;
    state.toggleChrome();
    await frames();
    expect(controller.viewSize, size);
    state.toggleChrome();
    await frames();
    final viewer = find.byType(PdfViewer);
    final center = tester.getRect(viewer).center;
    final beforeDrag = controller.value.clone();
    final drag = await tester.startGesture(center);
    await drag.moveBy(const Offset(0, -25));
    await frames(2);
    await drag.moveBy(const Offset(0, -70));
    await frames(2);
    expect(
      controller.viewSize,
      size,
      reason: 'The first drag must not resize the PDF.',
    );
    expect(
      controller.value.storage[13],
      isNot(closeTo(beforeDrag.storage[13], 1)),
    );
    await drag.up();
    state.goToPage(1);
    await frames();
    state.changeLayout();
    await frames();
    final fit = controller.currentZoom;
    final slow = await tester.startGesture(center);
    await slow.moveBy(const Offset(-35, 0));
    await frames(5);
    await slow.up();
    await frames();
    expect(controller.pageNumber, 1);
    await tester.flingFrom(center, const Offset(-90, 0), 1700);
    await frames();
    expect(controller.pageNumber, 2);
    await tester.flingFrom(center, const Offset(90, 0), 1700);
    await frames();
    expect(controller.pageNumber, 1);
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(center);
    await frames();
    expect(controller.currentZoom, greaterThan(fit * 1.5));
    await tester.dragFrom(center, const Offset(-60, 0));
    await frames();
    expect(
      controller.pageNumber,
      1,
      reason: 'A zoomed drag pans rather than turning the page.',
    );
    state.fitPage();
    await frames();
    expect(controller.currentZoom, closeTo(fit, .02));
    state.changeLayout();
    await frames();
    state.goToPage(1);
    if (!state.chromeVisible) state.toggleChrome();
    await frames();
    debugPrint('PDF_READER_MOTION_PASSED: drag, snap, reversal, zoom and pan');
    final pageField = find.byKey(const ValueKey('pdf-page-number'));
    await tester.tap(pageField);
    await tester.enterText(pageField, '7');
    await tester.testTextInput.receiveAction(TextInputAction.go);
    await frames(25);
    expect(controller.pageNumber, 7);
    expect(find.byType(BottomSheet), findsNothing);
    expect(controller.viewSize, size);
    await tester.tap(find.byTooltip('Bookmark page'));
    await frames();
    expect(store.settings['bookmarks:$id'], [7]);
    expect(find.byTooltip('Remove page bookmark'), findsOneWidget);
    await tester.tap(find.byTooltip('Next page'));
    await frames();
    expect(controller.pageNumber, 8);
    await tester.tap(find.byTooltip('Previous page'));
    await frames();
    expect(controller.pageNumber, 7);
    await tester.tap(find.byTooltip('File actions'));
    await frames();
    await tester.tap(find.text('Pages & bookmarks'));
    await frames();
    expect(find.byType(PdfPageBrowser), findsOneWidget);
    await tester.tap(find.text('Bookmarks'));
    await frames();
    await tester.tap(
      find.descendant(
        of: find.byType(PdfPageBrowser),
        matching: find.text('7'),
      ),
    );
    await frames();
    expect(find.byType(PdfPageBrowser), findsNothing);
    await tester.tap(find.byTooltip('Find in this PDF'));
    await frames();
    await tester.enterText(find.byKey(const ValueKey('pdf-find')), 'Binary');
    await frames(50);
    expect(state.matches.length, 11);
    state.goToPage(10);
    await frames();
    final beforeRefresh = controller.value.clone();
    await store.db.insert('pages', {
      'materialId': id,
      'page': 2,
      'text': 'Binary trees from a scanned page',
    });
    await store.db.update(
      'materials',
      {'indexed': 1, 'state': 'complete'},
      where: 'id=?',
      whereArgs: [id],
    );
    store.notifyItemChanged(id);
    await frames(50);
    expect(
      state.matches.length,
      12,
      reason: 'New OCR pages join an already active native query.',
    );
    expect(
      controller.value.storage[13],
      closeTo(beforeRefresh.storage[13], 1),
      reason: 'OCR refresh must not navigate away from the reading position.',
    );
    state.selectMatch(0);
    await frames();
    state.nextMatch(1);
    await frames();
    expect(
      controller.pageNumber,
      2,
      reason: 'The OCR-only page is in next/previous navigation.',
    );
    state.find.text = 'Each';
    state.scheduleFind();
    await state.runFind(reuseNative: true);
    await frames(50);
    expect(
      state.searcher.matches,
      isNotEmpty,
      reason: 'An indexing refresh cannot swallow a new native query.',
    );
    await tester.tap(find.byTooltip('Close search'));
    await frames();
    expect(state.hasMatches, isFalse);
    expect(state.find.text, isEmpty);
    state.goToPage(1);
    await frames();
    expect(tester.takeException(), isNull);
    debugPrint(
      'PDF_READER_VERIFIED: direct typing, stable viewport, bookmarks, mixed search',
    );
    // Leave the native reader alive for adb-only light/dark, scaling, keyboard
    // and motion inspection after the test driver has disconnected.
    debugPrint('PDF_READER_QA_READY');
  });
}
