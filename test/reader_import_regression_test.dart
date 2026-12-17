import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart' hide DataRow;
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:study_library/core/indexer.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/core/models.dart';
import 'package:study_library/core/platform_bridge.dart';
import 'package:study_library/ui/design.dart';
import 'package:study_library/ui/import_page.dart';
import 'package:study_library/ui/motion_image_viewer.dart';
import 'package:study_library/ui/reader_page.dart';

class ImportStore extends LibraryStore {
  ImportStore(super.root) : super(factory: databaseFactoryFfiNoIsolate);
  // Reader contracts here isolate subscriptions/search ordering; persistence
  // commands are exercised with real connections in persistence_remediation.
  @override
  Future<void> updateItem(String id, DataRow changes) async {}
  @override
  Future<void> setSetting(
    String key,
    Object? val, {
    bool notify = true,
  }) async {}
  int commits = 0;
  final notifiers = <String, ObservedNotifier>{};
  @override
  void notifyItemChanged(String id) => notifiers[id]?.emit();
  @override
  ObservedNotifier itemNotifier(String id) =>
      notifiers.putIfAbsent(id, ObservedNotifier.new);
  @override
  void releaseItemNotifier(String id) {}
  @override
  Future<String?> importFile(
    IncomingFile source, {
    required String subjectId,
    String? title,
    String details = '',
    bool keepDuplicate = false,
    bool replaceDuplicate = false,
    String? digest,
    String? relinkId,
    String? operationId,
    Future<void> Function()? validateCommit,
  }) async {
    commits++;
    return saveNote(
      subjectId: subjectId,
      title: title ?? 'Imported',
      body: 'saved',
    );
  }
}

class ObservedNotifier extends ChangeNotifier {
  void emit() => notifyListeners();
  bool get listening => hasListeners;
}

class DelayedPages implements Database {
  final requests = <Completer<List<Map<String, Object?>>>>[];
  @override
  Future<List<Map<String, Object?>>> query(
    String table, {
    bool? distinct,
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? groupBy,
    String? having,
    String? orderBy,
    int? limit,
    int? offset,
  }) {
    final request = Completer<List<Map<String, Object?>>>();
    requests.add(request);
    return request.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  sqfliteFfiInit();
  late Directory directory;
  late ImportStore store;
  late String subject;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('studli-ui-contract');
    store = ImportStore(directory);
    await store.initialize();
    subject = await store.saveSubject('Physics');
  });
  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(PlatformBridge.channel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(PlatformBridge.runtime, null);
    await store.close();
    await directory.delete(recursive: true);
  });

  test(
    'page writes skip stale sessions, replacements and unchanged pages',
    () async {
      final id = await store.saveNote(
        subjectId: subject,
        title: 'Reading',
        body: 'Text',
      );
      await store.db.update(
        'materials',
        {'opened': 12, 'type': 'pdf'},
        where: 'id=?',
        whereArgs: [id],
      );
      var changes = 0;
      store.itemNotifier(id).addListener(() => changes++);
      Future<void> write({int opened = 12, String? file, String? generation}) =>
          store.saveReadingPage(
            id: id,
            opened: opened,
            fileId: file,
            generationPath: generation ?? store.generation.path,
            page: 4,
          );
      await write(opened: 11);
      await write(file: 'replaced');
      await write(generation: 'old');
      expect((await store.item(id))!.page, 1);
      await write();
      await write();
      expect((await store.item(id))!.page, 4);
      expect(changes, 1);
      await store.setSettings({'resumeItem': id});
      await store.clearReaderResume(id, store.generation.path, 11);
      expect(store.settings['resumeItem'], id);
      await store.clearReaderResume(id, store.generation.path, 12);
      expect(store.settings['resumeItem'], isNull);
      expect((await store.importedItems([id, id, 'unknown'])).single.id, id);
    },
  );

  testWidgets('one import owns delayed preflight and snapshots fields', (
    tester,
  ) async {
    final space = Completer<int>();
    var checks = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(PlatformBridge.runtime, (call) async {
          if (call.method == 'freeSpace') {
            checks++;
            return space.future;
          }
          return null;
        });
    final source = File('${directory.path}/selection.pdf')
      ..writeAsStringSync('fixture');
    await tester.pumpWidget(
      MaterialApp(
        theme: libraryTheme(Brightness.light),
        home: ImportPage(
          store: store,
          subjectId: subject,
          onSaved: () {},
          files: [
            IncomingFile(
              path: source.path,
              name: 'Lecture.pdf',
              size: 7,
              type: 'pdf',
            ),
          ],
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
    final dynamic state = tester.state(find.byType(ImportPage));
    final Future<void> first = state.save();
    final Future<void> second = state.save();
    expect(state.busy, isTrue);
    expect(store.commits, 0);
    await tester.pump();
    expect(checks, 1);
    space.complete(100 * 1024 * 1024);
    for (var i = 0; i < 50 && state.busy; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(state.busy, isFalse);
    await first;
    await second;
    expect(store.commits, 1);
    expect(await tester.runAsync(() => store.count()), 1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'disposing during preflight cancels commit and retains source until done',
    (tester) async {
      final space = Completer<int>();
      var cleared = false;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(PlatformBridge.runtime, (call) async {
            if (call.method == 'freeSpace') return space.future;
            return null;
          });
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(PlatformBridge.channel, (call) async {
            if (call.method == 'clearIncoming') cleared = true;
            return null;
          });
      final source = File('${directory.path}/selection.pdf')
        ..writeAsStringSync('fixture');
      await tester.pumpWidget(
        MaterialApp(
          home: ImportPage(
            store: store,
            subjectId: subject,
            onSaved: () {},
            files: [
              IncomingFile(
                path: source.path,
                name: 'Lecture.pdf',
                size: 7,
                type: 'pdf',
              ),
            ],
          ),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
      final dynamic state = tester.state(find.byType(ImportPage));
      final Future<void> pending = state.save();
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
      expect(cleared, isFalse);
      space.complete(100 * 1024 * 1024);
      for (var i = 0; i < 50 && !cleared; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(cleared, isTrue);
      await pending;
      expect(store.commits, 0);
      expect(cleared, isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'reader paging binds only current image and disposes bound listener',
    (tester) async {
      MaterialItem image(String id) => MaterialItem({
        'id': id,
        'type': 'image',
        'subjectId': subject,
        'subjectName': 'Physics',
        'title': id,
        'fileId': id,
        'filename': '$id.png',
        'page': 1,
        'state': 'ready',
      });
      final a = image('a'), b = image('b');
      final pixel = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVQIHWP4z8DwHwAFgAI/ScLbtAAAAABJRU5ErkJggg==',
      );
      await tester.runAsync(() async {
        await store.fileFor('a').writeAsBytes(pixel);
        await store.fileFor('b').writeAsBytes(pixel);
      });
      final indexer = LibraryIndexer(store)..paused = true;
      await tester.pumpWidget(
        MaterialApp(
          theme: libraryTheme(Brightness.light),
          home: ReaderPage(store: store, indexer: indexer, item: a),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
      expect(store.itemNotifier('a').listening, isTrue);
      final viewer = tester.widget<MotionImageViewer>(
        find.byType(MotionImageViewer),
      );
      viewer.onChanged!(b);
      await tester.pump();
      expect(store.itemNotifier('a').listening, isFalse);
      expect(store.itemNotifier('b').listening, isTrue);
      await tester.pumpWidget(const SizedBox());
      expect(store.itemNotifier('b').listening, isFalse);
      indexer.close();
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
    },
  );

  testWidgets('reader find rejects reverse completion and pending clear', (
    tester,
  ) async {
    final id = (await tester.runAsync(
      () => store.saveNote(subjectId: subject, title: 'Document', body: 'text'),
    ))!;
    final item = MaterialItem({
      ...((await tester.runAsync(() => store.item(id)))!.data),
      'type': 'pdf',
      'fileId': 'absent.pdf',
    });
    final indexer = LibraryIndexer(store)..paused = true;
    await tester.pumpWidget(
      MaterialApp(
        home: ReaderPage(store: store, indexer: indexer, item: item),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pump();
    final dynamic state = tester.state(find.byType(ReaderPage));
    final database = store.db;
    final delayed = DelayedPages();
    store.db = delayed;
    state.find.text = 'old';
    final Future<void> old = state.runFind();
    state.find.text = 'new';
    final Future<void> latest = state.runFind();
    store.db = database;
    delayed.requests[1].complete([
      {'page': 2, 'text': 'new'},
    ]);
    await latest;
    delayed.requests[0].complete([
      {'page': 1, 'text': 'old'},
    ]);
    await old;
    expect(state.indexedMatches.single['page'], 2);
    store.db = delayed;
    state.find.text = 'pending';
    final Future<void> pending = state.runFind();
    state.find.clear();
    await state.runFind();
    store.db = database;
    delayed.requests[2].complete([
      {'page': 3, 'text': 'pending'},
    ]);
    await pending;
    expect(state.indexedMatches, isEmpty);
    await tester.pumpWidget(const SizedBox());
    indexer.close();
    for (var i = 0; i < 100 && store.lock.pendingOperations > 0; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    expect(store.lock.pendingOperations, 0);
  });
}
