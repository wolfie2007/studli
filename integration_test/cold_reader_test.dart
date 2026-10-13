import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:study_library/core/indexer.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/main.dart';
import 'app_test.dart' show pdfFixture;

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'Cold saved reader survives store refresh during PDF initialization',
    (tester) async {
      final parent = await getApplicationSupportDirectory();
      final root = Directory(
        '${parent.path}/studli-cold-reader-${DateTime.now().microsecondsSinceEpoch}',
      );
      final store = LibraryStore(root);
      await store.initialize();
      final indexer = LibraryIndexer(store)..paused = true;
      addTearDown(() async {
        indexer.close();
        await store.db.close();
        await root.delete(recursive: true);
      });
      await store.saveProfile({'complete': true, 'name': ''});
      final subject = await store.saveSubject('Data Structures');
      // Seed a previously imported document without opening any PDF API in this
      // new process. This reproduces an app restart with a completed search index.
      final bytes = pdfFixture();
      await store.fileFor('cold-pdf').writeAsBytes(bytes, flush: true);
      final now = DateTime.now().millisecondsSinceEpoch;
      await store.db.insert('materials', {
        'id': 'cold-reader',
        'subjectId': subject,
        'type': 'pdf',
        'title': 'Cold revision',
        'filename': 'Cold revision.pdf',
        'details': '',
        'body': '',
        'fileId': 'cold-pdf',
        'size': bytes.length,
        'hash': sha256.convert(bytes).toString(),
        'added': now,
        'modified': now,
        'state': 'complete',
        'page': 2,
        'total': 2,
        'indexed': 2,
      });
      await store.setSetting('resumeItem', 'cold-reader');
      await tester.pumpWidget(StudyLibraryApp(store: store, indexer: indexer));
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        await Future<void>.delayed(const Duration(milliseconds: 100));
        if (find.text('2 / 2').evaluate().isNotEmpty) break;
      }
      expect(find.byType(PdfViewer), findsOneWidget);
      expect(find.text('2 / 2'), findsOneWidget);
      expect(tester.takeException(), isNull);
      final controller = tester
          .widget<PdfViewer>(find.byType(PdfViewer))
          .controller!;
      final rendered = await controller.document.pages[1].render(
        fullWidth: 420,
        fullHeight: 595,
        backgroundColor: 0xffffffff,
      );
      expect(rendered, isNotNull);
      final image = await rendered!.createImage();
      rendered.dispose();
      final pixels = await image.toByteData();
      expect(
        pixels!.buffer.asUint8List().where((v) => v < 128).length,
        greaterThan(100),
      );
      image.dispose();
      // The page counter becomes ready before the asynchronous raster cache.
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      await store.setSetting('motion', 'reduced');
      await tester.pumpAndSettle();
      expect(find.text('2 / 2'), findsOneWidget);
      await binding.convertFlutterSurfaceToImage();
      await tester.pumpAndSettle();
      await binding.takeScreenshot('android-cold-saved-pdf');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );
}
