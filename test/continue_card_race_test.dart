import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:study_library/core/indexer.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/core/models.dart';
import 'package:study_library/ui/continue_card.dart';

class _DelayedStore extends LibraryStore {
  _DelayedStore()
    : super(Directory.systemTemp, factory: databaseFactoryFfiNoIsolate);
  final pending = Completer<MaterialItem?>();
  @override
  Future<MaterialItem?> item(String id) => pending.future;
  @override
  Future<void> setSetting(
    String key,
    Object? value, {
    bool notify = true,
  }) async {
    settings[key] = value;
    if (notify) notifyListeners();
  }
}

void main() {
  testWidgets('dismissed continue item cannot reappear after an old load', (
    tester,
  ) async {
    final store = _DelayedStore()..settings['continueItem'] = 'old';
    final indexer = LibraryIndexer(store, startupDeferred: true);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ContinueCard(store: store, indexer: indexer),
        ),
      ),
    );
    await store.setSetting('continueItem', null);
    store.pending.complete(
      MaterialItem({
        'id': 'old',
        'subjectId': 'subject',
        'type': 'note',
        'title': 'Old file',
        'filename': '',
        'details': '',
        'body': '',
        'size': 0,
        'hash': '',
        'added': 0,
        'modified': 0,
        'state': 'complete',
        'document': '{}',
      }),
    );
    await tester.pump();
    expect(find.textContaining('Old file'), findsNothing);
    expect(store.settings['continueItem'], isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    indexer.close();
  });
}
