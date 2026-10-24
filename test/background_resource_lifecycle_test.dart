import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart' hide DataRow;
import 'package:flutter_test/flutter_test.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:study_library/core/extraction_engine.dart';
import 'package:study_library/core/indexer.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/core/models.dart';
import 'package:study_library/core/search_engine.dart';
import 'package:study_library/ui/reader_page.dart';
import 'package:study_library/ui/search_page.dart';

class _BlockedDatabase implements Database {
  final requests = <Completer<List<Map<String, Object?>>>>[];
  @override
  Future<List<Map<String, Object?>>> rawQuery(
    String sql, [
    List<Object?>? arguments,
  ]) {
    final request = Completer<List<Map<String, Object?>>>();
    requests.add(request);
    return request.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ViewStore extends LibraryStore {
  _ViewStore()
    : super(Directory.systemTemp, factory: databaseFactoryFfiNoIsolate) {
    generation = Directory('${root.path}/studli-resource-view-test');
  }
  final pages = <Completer<List<DataRow>>>[];
  final document = MaterialItem({
    'id': 'reader',
    'subjectId': 'subject',
    'title': 'Document',
    'type': 'pdf',
    'fileId': 'absent-file',
    'added': 0,
    'state': 'complete',
  });
  @override
  Future<Object?> value(String key) async => null;
  @override
  Future<IndexStatus> indexStatus() async => const IndexStatus();
  @override
  Future<void> setSetting(
    String key,
    Object? val, {
    bool notify = true,
  }) async {}
  @override
  Future<void> updateItem(String id, DataRow changes) async {}
  @override
  Future<MaterialItem?> item(String id) async => document;
  @override
  Future<List<DataRow>> pageTexts(String id, {int? limit, int? offset}) {
    final request = Completer<List<DataRow>>();
    pages.add(request);
    return request.future;
  }
}

class _Document implements PdfDocument {
  bool disposed = false;
  @override
  String get sourceName => 'resource-test';
  @override
  Future<void> dispose() async => disposed = true;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Extraction implements ExtractionEngine {
  final entered = Completer<void>();
  final release = Completer<PageExtractionResult>();
  final void Function(int delta) activity;
  _Extraction(this.activity);
  @override
  Future<int> pageCount() async => 1;
  @override
  Future<PageExtractionResult> extract(int page) async {
    activity(1);
    entered.complete();
    try {
      return await release.future;
    } finally {
      activity(-1);
    }
  }

  @override
  Future<void> close() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  test(
    'canceled search stops after its outstanding database request',
    () async {
      final store = _ViewStore();
      final database = _BlockedDatabase();
      store.db = database;
      var canceled = false;
      final search = SearchEngine(
        store,
      ).search('alpha beta', isCanceled: () => canceled);
      final result = expectLater(search, throwsA(isA<SearchCanceled>()));
      expect(database.requests, hasLength(1));
      canceled = true;
      database.requests.single.complete([]);
      await result;
      expect(database.requests, hasLength(1));
      store.dispose();
    },
  );

  testWidgets('an indexer created while paused does not start native work', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    final store = _ViewStore();
    final indexer = LibraryIndexer(store, startupDeferred: true);
    indexer.releaseStartup();
    expect(indexer.paused, isTrue);
    expect(indexer.running, isFalse);
    await indexer.shutdown();
    store.dispose();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });

  testWidgets(
    'search serializes requests and skips superseded queued queries',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final store = _ViewStore();
      final database = _BlockedDatabase();
      store.db = database;
      final indexer = LibraryIndexer(store, startupDeferred: true);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SearchPage(store: store, indexer: indexer, active: true),
          ),
        ),
      );
      await tester.pump();
      final state = tester.state<SearchPageState>(find.byType(SearchPage));
      state.query.text = 'a';
      final old = state.run();
      await tester.pump();
      expect(database.requests, hasLength(1));
      state.query.text = 'b';
      final superseded = state.run();
      state.query.text = 'c';
      final latest = state.run();
      await tester.pump();
      expect(database.requests, hasLength(1));
      database.requests.first.complete([]);
      await tester.pump();
      expect(database.requests, hasLength(2));
      database.requests.last.complete([]);
      await tester.pump();
      await Future.wait([old, superseded, latest]);
      expect(database.requests, hasLength(2));
      expect(state.loading, isFalse);
      await tester.pumpWidget(const SizedBox());
      await indexer.shutdown();
      store.dispose();
    },
  );

  testWidgets(
    'backgrounding cancels search and resume refreshes current query',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final store = _ViewStore();
      final database = _BlockedDatabase();
      store.db = database;
      final indexer = LibraryIndexer(store, startupDeferred: true);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SearchPage(store: store, indexer: indexer, active: true),
          ),
        ),
      );
      await tester.pump();
      final state = tester.state<SearchPageState>(find.byType(SearchPage));
      state.query.text = 'alpha';
      final pending = state.run();
      await tester.pump();
      // Android reports the intermediate states; the listener asserts on a
      // resumed-to-paused shortcut, so walk the real sequence.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      database.requests.single.complete([]);
      await tester.pump();
      await pending;
      expect(database.requests, hasLength(1));
      expect(state.loading, isFalse);
      state.query.text = 'a';
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(database.requests, hasLength(2));
      database.requests.last.complete([]);
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
      await indexer.shutdown();
      store.dispose();
    },
  );

  testWidgets('reader pauses indexed Find and rejects the old page batch', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final store = _ViewStore();
    final indexer = LibraryIndexer(store, startupDeferred: true);
    await tester.pumpWidget(
      MaterialApp(
        home: ReaderPage(store: store, indexer: indexer, item: store.document),
      ),
    );
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 30));
    });
    await tester.pump();
    final dynamic state = tester.state(find.byType(ReaderPage));
    state.find.text = 'needle';
    final Future<void> pending = state.runFind();
    expect(store.pages, hasLength(1));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    store.pages.single.complete(
      List.generate(
        128,
        (i) => <String, Object?>{'page': i + 1, 'text': 'needle'},
      ),
    );
    await pending;
    await state.runFind();
    expect(store.pages, hasLength(1));
    expect(state.indexedMatches, isEmpty);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(store.pages, hasLength(2));
    store.pages.last.complete([
      {'page': 4, 'text': 'needle'},
    ]);
    await tester.pump();
    expect(state.indexedMatches.single['page'], 4);
    await tester.pumpWidget(const SizedBox());
    await indexer.shutdown();
    store.dispose();
  });

  test(
    'queue and reader jobs share one extraction slot; canceled waiters leave',
    () async {
      final root = await Directory.systemTemp.createTemp(
        'studli-extraction-slot-',
      );
      final store = LibraryStore(root, factory: databaseFactoryFfi);
      await store.initialize();
      final subject = await store.saveSubject('Biology');
      Future<MaterialItem> material(String title) async {
        final file = await File(
          '${root.path}/$title.pdf',
        ).writeAsString('%PDF-1.4 $title resource fixture');
        final id = (await store.importFile(
          IncomingFile(
            path: file.path,
            name: '$title.pdf',
            size: await file.length(),
            type: 'pdf',
          ),
          subjectId: subject,
          title: title,
        ))!;
        return (await store.item(id))!;
      }

      final first = await material('First');
      final queued = await material('Queued');
      final canceled = await material('Canceled');
      await store.db.update(
        'materials',
        {'state': 'failed'},
        where: 'id=?',
        whereArgs: [canceled.id],
      );
      var active = 0, maximum = 0;
      final engines = <String, _Extraction>{};
      final indexer = LibraryIndexer(
        store,
        startupDeferred: true,
        extractionFactory: (item, _) => engines.putIfAbsent(
          item.id,
          () => _Extraction((delta) {
            active += delta;
            if (active > maximum) maximum = active;
          }),
        ),
      );
      final document = _Document();
      final reference = PdfDocumentRefByLoader(
        (_) async => document,
        key: PdfDocumentRefKey(root.path),
      );
      final listenable = reference.resolveListenable();
      void keepAlive() {}
      listenable.addListener(keepAlive);
      await listenable.load();
      Future<void>? firstJob, canceledJob;
      try {
        firstJob = indexer.indexOpened(first, reference);
        for (var i = 0; i < 200 && !engines.containsKey(first.id); i++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
        await engines[first.id]!.entered.future.timeout(
          const Duration(seconds: 5),
        );
        indexer.releaseStartup();
        final cancellation = IndexingCancellation();
        canceledJob = indexer.indexOpened(
          canceled,
          reference,
          cancellation: cancellation,
        );
        cancellation.cancel();
        await canceledJob.timeout(const Duration(seconds: 5));
        expect(engines.keys, [first.id]);
        engines[first.id]!.release.complete(
          const PageExtractionResult('First searchable document'),
        );
        await firstJob;
        for (var i = 0; i < 200 && !engines.containsKey(queued.id); i++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
        await engines[queued.id]!.entered.future.timeout(
          const Duration(seconds: 5),
        );
        expect(maximum, 1);
        expect(engines.containsKey(canceled.id), isFalse);
        engines[queued.id]!.release.complete(
          const PageExtractionResult('Queued searchable document'),
        );
        while (indexer.running) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
        expect((await store.item(queued.id))!.state, 'complete');
      } finally {
        for (final engine in engines.values) {
          if (!engine.release.isCompleted) {
            engine.release.complete(const PageExtractionResult('Cleanup'));
          }
        }
        await firstJob;
        await canceledJob;
        await indexer.shutdown();
        listenable.removeListener(keepAlive);
        await store.close();
        await root.delete(recursive: true);
      }
    },
  );
}
