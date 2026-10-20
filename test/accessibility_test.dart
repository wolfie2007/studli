import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:study_library/core/indexer.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/main.dart';

void main() {
  testWidgets('the subject header is a heading and the add action is announced once', (
    tester,
  ) async {
    sqfliteFfiInit();
    late Directory directory;
    late LibraryStore store;
    late String subjectId;
    await tester.runAsync(() async {
      directory = await Directory.systemTemp.createTemp('studli-ax');
      store = LibraryStore(directory, factory: databaseFactoryFfiNoIsolate);
      await store.initialize();
      subjectId = await store.saveSubject('Cell biology');
      await store.saveNote(
        subjectId: subjectId,
        title: 'Lecture notes',
        body: 'Mitochondria make energy.',
      );
      await store.saveProfile({'name': 'Rizwan', 'complete': true});
    });
    final indexer = LibraryIndexer(store)..paused = true;
    tester.view.physicalSize = const Size(411, 891);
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
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      StudyLibraryApp(store: store, indexer: indexer),
    );
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.tap(find.text('Cell biology').first);
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(tester.takeException(), isNull);

    // The header is structure, not another control (AX2).
    final header = tester.getSemantics(find.text('Cell biology').first);
    expect(header.flagsCollection.isHeader, isTrue);
    expect(header.flagsCollection.isButton, isFalse);

    // The add action is announced once, on the real button.
    expect(find.bySemanticsLabel('Add material'), findsOneWidget);

    handle.dispose();
  });
}
