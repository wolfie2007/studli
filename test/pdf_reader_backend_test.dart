// Regression: metadata edits must not invalidate PDF content extraction.
import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:study_library/core/extraction_engine.dart';
import 'package:study_library/core/indexer.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/core/models.dart';

class _BlockedExtraction implements ExtractionEngine {
  final entered = Completer<void>();
  final result = Completer<PageExtractionResult>();
  int closeCount = 0;

  @override
  Future<int> pageCount() async => 1;

  @override
  Future<PageExtractionResult> extract(int page) {
    entered.complete();
    return result.future;
  }

  @override
  Future<void> close() async => closeCount++;
}

class _RetainedDocument implements PdfDocument {
  bool disposed = false;
  @override
  String get sourceName => 'retained-reader-document';
  @override
  Future<void> dispose() async {
    disposed = true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _waitForIdle(LibraryIndexer indexer) async {
  await Future<void>(() async {
    while (indexer.running || indexer.jobs.isNotEmpty) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }).timeout(const Duration(seconds: 5));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  test(
    'opened PDF remains alive after the reader releases its listener',
    () async {
      final root = await Directory.systemTemp.createTemp(
        'studli-retained-pdf-',
      );
      final store = LibraryStore(root, factory: databaseFactoryFfi);
      await store.initialize();
      final subject = await store.saveSubject('Physics');
      final source = await File(
        '${root.path}/source.pdf',
      ).writeAsString('%PDF-1.4 retained fixture');
      final id = (await store.importFile(
        IncomingFile(
          path: source.path,
          name: 'source.pdf',
          size: await source.length(),
          type: 'pdf',
        ),
        subjectId: subject,
        title: 'Retained document',
      ))!;
      final engine = _BlockedExtraction();
      final indexer = LibraryIndexer(
        store,
        startupDeferred: true,
        extractionFactory: (_, _) => engine,
      );
      final document = _RetainedDocument();
      final reference = PdfDocumentRefByLoader(
        (_) async => document,
        key: PdfDocumentRefKey(root.path),
      );
      final listenable = reference.resolveListenable();
      void readerListener() {}
      listenable.addListener(readerListener);
      await listenable.load();
      final job = indexer.indexOpened((await store.item(id))!, reference);
      try {
        await engine.entered.future.timeout(const Duration(seconds: 5));
        listenable.removeListener(readerListener);
        expect(document.disposed, isFalse);
        engine.result.complete(
          const PageExtractionResult('Retained document searchable text'),
        );
        await job;
        expect((await store.item(id))!.state, 'complete');
        expect(document.disposed, isTrue);
      } finally {
        if (!engine.result.isCompleted) {
          engine.result.complete(const PageExtractionResult('Cleanup'));
        }
        await job;
        listenable.removeListener(readerListener);
        await indexer.shutdown();
        await store.close();
        await root.delete(recursive: true);
      }
    },
  );

  test(
    'favoriting during extraction preserves the job and searchable content',
    () async {
      final root = await Directory.systemTemp.createTemp(
        'studli-reader-audit-',
      );
      final store = LibraryStore(root, factory: databaseFactoryFfi);
      await store.initialize();
      final subject = await store.saveSubject('Biology');
      final input = await File(
        '${root.path}/fixture.pdf',
      ).writeAsString('%PDF-1.4 synthetic extraction fixture');
      final id = (await store.importFile(
        IncomingFile(
          path: input.path,
          name: 'fixture.pdf',
          size: await input.length(),
          type: 'pdf',
        ),
        subjectId: subject,
        title: 'Reader audit',
      ))!;
      final engine = _BlockedExtraction();
      final indexer = LibraryIndexer(
        store,
        startupDeferred: true,
        extractionFactory: (_, _) => engine,
      );

      try {
        indexer.releaseStartup();
        await engine.entered.future.timeout(const Duration(seconds: 5));
        final before = (await store.item(id))!;
        expect(before.state, 'indexing');

        // The completer holds extraction until the real metadata transaction
        // commits, so the revision mismatch is deterministic.
        await store.toggleFavorite(before);
        engine.result.complete(
          const PageExtractionResult('Searchable extracted document text'),
        );
        await _waitForIdle(indexer);

        final after = (await store.item(id))!;
        expect(after.favorite, isTrue);
        expect(after.data['revision'], (before.data['revision'] as int) + 1);
        expect(engine.closeCount, 1);
        expect(indexer.terminalError.value, isNull);
        expect(
          (await store.pageTexts(id)).single['text'],
          'Searchable extracted document text',
        );
        expect(after.state, 'complete');

        // A later kick does not repeat successful extraction.
        indexer.kick();
        await _waitForIdle(indexer);
        expect((await store.item(id))!.state, 'complete');
        expect(engine.closeCount, 1);
      } finally {
        if (!engine.result.isCompleted) {
          engine.result.complete(const PageExtractionResult('Cleanup'));
        }
        await indexer.shutdown();
        await store.close();
        await root.delete(recursive: true);
      }
    },
  );
}
