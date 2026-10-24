import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/core/indexer.dart';
import 'package:study_library/core/models.dart';
import 'package:study_library/ui/design.dart';
import 'package:study_library/ui/reader_page.dart';
import 'app_test.dart' show pdfFixture;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'Fit PDF snap: slow return, velocity commit, zoom pan and reversal',
    (tester) async {
      final support = await getApplicationSupportDirectory();
      final root = await Directory(
        '${support.path}/pdf-motion-'
        '${DateTime.now().microsecondsSinceEpoch}',
      ).create();
      final store = LibraryStore(root);
      await store.initialize();
      final indexer = LibraryIndexer(store)..paused = true;
      addTearDown(() async {
        indexer.close();
        await store.db.close();
        await root.delete(recursive: true);
      });
      final subject = await store.saveSubject('PDF motion');
      final file = await File(
        '${root.path}/two.pdf',
      ).writeAsBytes(pdfFixture());
      final id = (await store.importFile(
        IncomingFile(
          path: file.path,
          name: 'two.pdf',
          size: await file.length(),
          type: 'pdf',
        ),
        subjectId: subject,
        title: 'Two pages',
      ))!;
      final item = (await store.item(id))!;
      await tester.pumpWidget(
        MaterialApp(
          theme: libraryTheme(Brightness.light),
          home: ReaderPage(store: store, indexer: indexer, item: item),
        ),
      );
      await tester.pumpAndSettle();
      final viewer = find.byType(PdfViewer);
      for (var i = 0; i < 80; i++) {
        if (viewer.evaluate().isNotEmpty &&
            tester.widget<PdfViewer>(viewer).controller!.isReady) {
          break;
        }
        await tester.pump(const Duration(milliseconds: 100));
      }
      final pdf = tester.widget<PdfViewer>(viewer).controller!;
      expect(pdf.isReady, isTrue);
      await tester.tap(find.byTooltip('File actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Flip horizontally'));
      await tester.pumpAndSettle();
      final fit = pdf.calcMatrixForFit(pageNumber: 1)!.getMaxScaleOnAxis();
      expect(pdf.currentZoom, closeTo(fit, .02));
      final center = tester.getRect(viewer).center;
      final slow = await tester.startGesture(center);
      await slow.moveBy(const Offset(-45, 0));
      await tester.pump(const Duration(milliseconds: 250));
      await slow.up();
      await tester.pumpAndSettle();
      expect(pdf.pageNumber, 1);
      await tester.flingFrom(center, const Offset(-90, 0), 1700);
      await tester.pumpAndSettle();
      expect(pdf.pageNumber, 2);
      Future<void> doubleTap() async {
        await tester.tapAt(center);
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tapAt(center);
        await tester.pumpAndSettle();
      }

      await doubleTap();
      expect(pdf.currentZoom, greaterThan(fit * 1.5));
      await tester.dragFrom(center, const Offset(-100, 0));
      await tester.pumpAndSettle();
      expect(pdf.pageNumber, 2, reason: 'Zoomed horizontal drag must pan.');
      await doubleTap();
      expect(pdf.currentZoom, closeTo(fit, .02));
      await pdf.goTo(
        pdf.calcMatrixForFit(pageNumber: 1),
        duration: Duration.zero,
      );
      await tester.pumpAndSettle();
      await tester.flingFrom(center, const Offset(-90, 0), 1700);
      await tester.pump(const Duration(milliseconds: 35));
      await tester.flingFrom(center, const Offset(160, 0), 1700);
      await tester.pumpAndSettle();
      expect(pdf.pageNumber, 1);
      expect(tester.takeException(), isNull);
      debugPrint('PDF_FIT_SNAP_PASSED');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );
}
