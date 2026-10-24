import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/core/indexer.dart';
import 'package:study_library/core/models.dart';
import 'package:study_library/core/search_engine.dart';
import 'package:study_library/core/backup_service.dart';
import 'package:study_library/core/platform_bridge.dart';
import 'package:study_library/main.dart';
import 'package:study_library/ui/design.dart';
import 'package:study_library/ui/reader_page.dart';
import 'package:study_library/ui/motion_image_viewer.dart';
import 'locked_fixture.dart';

bool readerAtPage(WidgetTester tester, int page) {
  final field = find.byKey(const ValueKey('pdf-page-number'));
  return field.evaluate().isNotEmpty &&
      tester.widget<TextField>(field).controller!.text == page.toString();
}

List<int> pdfFixture() {
  final objects = <String>[
    '<< /Type /Catalog /Pages 2 0 R >>',
    '<< /Type /Pages /Kids [3 0 R 4 0 R] /Count 2 >>',
    '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 420 595] /Resources << /Font << /F1 5 0 R >> >> /Contents 6 0 R >>',
    '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 420 595] /Resources << /Font << /F1 5 0 R >> >> /Contents 7 0 R >>',
    '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',
    for (final text in [
      'Binary trees organize data. Revision page one.',
      'Mitochondria convert glucose to energy. Revision page two.',
    ])
      (() {
        final stream = 'BT /F1 16 Tf 30 520 Td ($text) Tj ET';
        return '<< /Length ${stream.length} >>\nstream\n$stream\nendstream';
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
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Android SQLite, PDF, offline OCR, search, backup and resume', (
    tester,
  ) async {
    final support = await getApplicationSupportDirectory();
    final root = await Directory(
      '${support.path}/studli-integration-${uuid.v4()}',
    ).create();
    var store = LibraryStore(root);
    await store.initialize();
    var indexer = LibraryIndexer(store)..paused = true;
    addTearDown(() async {
      await indexer.shutdown();
      await store.db.close();
      await root.delete(recursive: true);
    });
    await store.saveProfile({'name': '', 'complete': true});
    final subject = await store.saveSubject('Data Structures', cover: 'orange');
    for (final damaged in <String, List<int>>{
      'damaged.png': [137, 80, 78, 71, 13, 10, 26, 10, 1, 2, 3],
      'damaged.pdf': ascii.encode('%PDF-1.4\nThis is not a valid PDF.'),
    }.entries) {
      final file = File('${root.path}/${damaged.key}');
      await file.writeAsBytes(damaged.value);
      await expectLater(
        store.importFile(
          IncomingFile(
            path: file.path,
            name: damaged.key,
            size: await file.length(),
            type: damaged.key.endsWith('.pdf') ? 'pdf' : 'image',
          ),
          subjectId: subject,
          title: 'Damaged selection',
        ),
        throwsA(isA<FormatException>()),
      );
    }
    expect(await store.count(), 0);
    final source = File('${root.path}/two-pages.pdf');
    await source.writeAsBytes(pdfFixture());
    final id = (await store.importFile(
      IncomingFile(
        path: source.path,
        name: 'Trees and Graphs.pdf',
        size: await source.length(),
        type: 'pdf',
      ),
      subjectId: subject,
      title: 'Trees and Graphs',
    ))!;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..drawColor(Colors.white, BlendMode.src);
    final text = TextPainter(
      text: const TextSpan(
        text:
            'Mitochondria convert glucose\nto energy in cells.\nStudy revision whiteboard.',
        style: TextStyle(
          fontFamily: 'Satoshi',
          color: Colors.black,
          fontSize: 38,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: 900);
    text.paint(canvas, const Offset(30, 30));
    final picture = recorder.endRecording();
    final image = await picture.toImage(1000, 350);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final screenshot = File('${root.path}/whiteboard.png');
    await screenshot.writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
    picture.dispose();
    final imageId = (await store.importFile(
      IncomingFile(
        path: screenshot.path,
        name: 'whiteboard.png',
        size: await screenshot.length(),
        type: 'image',
      ),
      subjectId: subject,
      title: 'Lecture whiteboard',
    ))!;
    indexer.paused = false;
    indexer.kick();
    for (var i = 0; i < 160; i++) {
      await tester.pump(const Duration(milliseconds: 250));
      await Future<void>.delayed(const Duration(milliseconds: 250));
      if ((await store.item(id))!.state == 'complete' &&
          (await store.item(imageId))!.state == 'complete') {
        break;
      }
    }
    expect((await store.item(id))!.total, 2);
    expect((await store.item(id))!.state, 'complete');
    expect((await store.item(imageId))!.state, 'complete');
    expect(
      (await SearchEngine(
        store,
      ).search('mitocondria')).hits.map((h) => h.item.id),
      containsAll([id, imageId]),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: libraryTheme(Brightness.light),
        home: ReaderPage(
          store: store,
          indexer: indexer,
          item: (await store.item(id))!,
          matchPage: 2,
          matchQuery: 'Mitochondria',
        ),
      ),
    );
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    expect(find.byType(PdfViewer), findsOneWidget);
    expect(readerAtPage(tester, 2), isTrue);
    expect(tester.takeException(), isNull);
    await binding.convertFlutterSurfaceToImage();
    await tester.pumpAndSettle();
    await binding.takeScreenshot('android-pdf-match');
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await binding.takeScreenshot('android-pdf-large');
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    await tester.pumpAndSettle();
    final pageField = find.byKey(const ValueKey('pdf-page-number'));
    await tester.tap(pageField);
    await tester.enterText(pageField, '1');
    await tester.testTextInput.receiveAction(TextInputAction.go);
    await tester.pumpAndSettle();
    await Future<void>.delayed(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(readerAtPage(tester, 1), isTrue);
    // A missing-file reader must recover from the committed replacement even
    // while indexing is paused; no later index notification should be needed.
    indexer.paused = true;
    await store.fileFor((await store.item(id))!.fileId!).delete();
    final dynamic readerState = tester.state(find.byType(ReaderPage));
    await readerState.check();
    await tester.pump();
    expect(find.text('This file is unavailable.'), findsOneWidget);
    await store.relink(
      id,
      IncomingFile(
        path: source.path,
        name: 'Replacement.pdf',
        size: await source.length(),
        type: 'pdf',
      ),
    );
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      if (readerAtPage(tester, 1)) break;
    }
    expect(find.text('This file is unavailable.'), findsNothing);
    expect(readerAtPage(tester, 1), isTrue);
    expect(tester.takeException(), isNull);
    await store.toggleFavorite((await store.item(id))!);
    await indexer.shutdown();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    final service = BackupService(store);
    final backup = await service.export(full: false);
    final preview = await service.inspect(backup);
    await service.restore(preview, replace: true);
    await preview.dispose();
    expect((await store.item(id))!.favorite, isTrue);
    expect(
      await store.fileFor((await store.item(imageId))!.fileId!).exists(),
      isTrue,
    );
    await store.setSetting('resumeItem', id);
    await store.updateItem(id, {'page': 2});
    await store.db.close();
    store = LibraryStore(root);
    await store.initialize();
    indexer = LibraryIndexer(store)..paused = true;
    await tester.pumpWidget(StudyLibraryApp(store: store, indexer: indexer));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    expect(find.byType(PdfViewer), findsOneWidget);
    expect(find.byType(ReaderPage), findsOneWidget);
    expect(readerAtPage(tester, 2), isTrue);
    await binding.takeScreenshot('android-warm-resume');
    expect(await PlatformBridge.freeSpace(root.path), greaterThan(0));
    // Portable backups carry files and notes, then rebuild derived search text.
    indexer.paused = false;
    indexer.kick();
    for (var i = 0; i < 80; i++) {
      await tester.pump(const Duration(milliseconds: 250));
      await Future<void>.delayed(const Duration(milliseconds: 250));
      if ((await store.item(imageId))!.state == 'complete') break;
    }
    expect((await store.item(imageId))!.state, 'complete');
    await tester.pumpWidget(
      MaterialApp(
        theme: libraryTheme(Brightness.dark),
        home: ReaderPage(
          store: store,
          indexer: indexer,
          item: (await store.item(imageId))!,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(MotionImageViewer), findsOneWidget);
    await binding.takeScreenshot('android-image-dark');
    await tester.tap(find.text('View extracted text'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Extracted text can contain'), findsOneWidget);
    expect(
      find.textContaining('Mitochondria', findRichText: true),
      findsWidgets,
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    final locked = File('${root.path}/locked.pdf');
    await locked.writeAsBytes(base64Decode(lockedPdfBase64));
    final lockedId = (await store.importFile(
      IncomingFile(
        path: locked.path,
        name: 'Protected revision.pdf',
        size: await locked.length(),
        type: 'pdf',
      ),
      subjectId: subject,
      title: 'Protected revision',
    ))!;
    indexer.paused = false;
    indexer.kick();
    for (
      var i = 0;
      i < 40 && (await store.item(lockedId))!.state != 'failed';
      i++
    ) {
      await tester.pump(const Duration(milliseconds: 100));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    expect((await store.item(lockedId))!.state, 'failed');
    await tester.pumpWidget(
      MaterialApp(
        theme: libraryTheme(Brightness.light),
        home: ReaderPage(
          store: store,
          indexer: indexer,
          item: (await store.item(lockedId))!,
        ),
      ),
    );
    for (
      var i = 0;
      i < 20 && find.text('PDF password').evaluate().isEmpty;
      i++
    ) {
      await tester.pump(const Duration(milliseconds: 200));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    // The title and the field label share one name, so count prompts rather
    // than that string.
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'incorrect');
    await tester.tap(find.text('Open PDF'));
    for (
      var i = 0;
      i < 20 && find.textContaining('Incorrect password').evaluate().isEmpty;
      i++
    ) {
      await tester.pump(const Duration(milliseconds: 200));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    expect(find.textContaining('Incorrect password'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'studli-test');
    await tester.tap(find.text('Open PDF'));
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      await Future<void>.delayed(const Duration(milliseconds: 100));
      if ((await store.item(lockedId))!.state == 'complete') break;
    }
    expect(readerAtPage(tester, 1), isTrue);
    expect((await store.item(lockedId))!.state, 'complete');
    expect(jsonEncode(store.settings), isNot(contains('studli-test')));
    expect(tester.takeException(), isNull);
    await binding.takeScreenshot('android-protected-pdf');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
