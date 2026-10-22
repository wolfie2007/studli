import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/core/models.dart';
import 'package:study_library/core/indexer.dart';
import 'package:study_library/core/extraction_engine.dart';

class FakeExtraction implements ExtractionEngine {
  int closed = 0;
  bool fail = true;
  final calls = <int>[];
  @override
  Future<int> pageCount() async => 3;
  @override
  Future<PageExtractionResult> extract(int page) async {
    calls.add(page);
    if (page == 2 && fail) {
      return const PageExtractionResult(
        'usable short text',
        errorCode: 'temporaryOcrFailure',
      );
    }
    return PageExtractionResult(
      page == 3 ? '' : 'searchable complete page $page',
    );
  }

  @override
  Future<void> close() async {
    closed++;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  test(
    'blank pages succeed, transient OCR retains text and retries failed page only',
    () async {
      final root = await Directory.systemTemp.createTemp(
        'studli-index-result-',
      );
      final store = LibraryStore(root, factory: databaseFactoryFfi);
      await store.initialize();
      final subject = await store.saveSubject('Biology');
      final input = await File(
        '${root.path}/fixture.pdf',
      ).writeAsString('%PDF-1.4 synthetic fixture');
      final id = (await store.importFile(
        IncomingFile(
          path: input.path,
          name: 'fixture.pdf',
          size: await input.length(),
          type: 'pdf',
        ),
        subjectId: subject,
        title: 'Pages',
      ))!;
      final fake = FakeExtraction();
      final indexer = LibraryIndexer(
        store,
        startupDeferred: true,
        extractionFactory: (_, _) => fake,
      );
      Future<void> finish() async {
        for (var i = 0; i < 500; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
          if (!indexer.running) return;
        }
        fail('Indexer did not settle');
      }

      try {
        indexer.releaseStartup();
        await finish();
        expect((await store.item(id))!.state, 'failed');
        expect(
          (await store.db.query(
            'pages',
            where: 'materialId=? AND page=2',
            whereArgs: [id],
          )).single['text'],
          'usable short text',
        );
        final results = await store.db.query(
          'page_extractions',
          orderBy: 'page',
        );
        expect(results.map((r) => r['status']), [
          'success',
          'failed',
          'success',
        ]);
        fake.fail = false;
        await indexer.retry(id);
        await finish();
        expect(fake.calls, [1, 2, 3, 2]);
        expect(fake.closed, 2);
        expect((await store.item(id))!.state, 'partial');
        expect(
          (await store.db.query(
            'page_extractions',
            where: 'page=2',
          )).single['attempt'],
          2,
        );
        expect(indexer.terminalError.value, isNull);
      } finally {
        indexer.close();
        await store.close();
        await root.delete(recursive: true);
      }
    },
  );
}
