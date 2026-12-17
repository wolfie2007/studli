import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart' hide DataRow;
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/core/models.dart';
import 'package:study_library/ui/design.dart';
import 'package:study_library/ui/settings_page.dart';

class _SettingsStore extends LibraryStore {
  _SettingsStore(super.root) : super(factory: databaseFactoryFfiNoIsolate);
  final pendingSave = Completer<void>();
  final writes = <Completer<void>>[];

  @override
  Future<void> setSetting(String key, Object? val, {bool notify = true}) async {
    final write = Completer<void>();
    writes.add(write);
    await write.future;
    settings[key] = val;
    if (notify) changed(domain: StoreChangeDomain.settings);
  }

  int saves = 0, scans = 0, totals = 0;

  @override
  Future<void> saveProfile(
    DataRow data, {
    List<String> starterSubjects = const [],
  }) {
    saves++;
    return pendingSave.future;
  }

  @override
  Future<int> storageBytes() async {
    scans++;
    return 1024;
  }

  @override
  Future<List<DataRow>> storageTotals() async {
    totals++;
    return [];
  }
}

void main() {
  sqfliteFfiInit();
  late Directory directory;
  late _SettingsStore store;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('studli-settings');
    store = _SettingsStore(directory);
    await store.initialize();
  });
  tearDown(() async {
    await store.close();
    await directory.delete(recursive: true);
  });

  test('progress counts the full queue while reading a bounded page', () async {
    final subject = await store.saveSubject('Physics');
    final id = await store.saveNote(
      subjectId: subject,
      title: 'Note',
      body: 'Text',
    );
    final note = (await store.db.query(
      'materials',
      where: 'id=?',
      whereArgs: [id],
    )).single;
    final batch = store.db.batch();
    for (var i = 0; i < 54; i++) {
      batch.insert('materials', {
        ...note,
        'id': 'file-$i',
        'title': 'File $i',
        'added': i,
        'type': 'pdf',
        'state': i < 50 ? 'complete' : 'queued',
        if (i == 53) 'deletedUntil': 100,
      });
    }
    await batch.commit();
    final result = await store.indexProgress(limit: 5);
    expect(result.files, hasLength(5));
    expect(result.files.first.id, 'file-52');
    expect(result.total, 53);
    expect(result.done, 50);
    expect(result.pending, 3);
  });

  testWidgets('preference switches follow taps while storage is busy', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SettingsPage(store: store)),
      ),
    );
    await tester.pumpAndSettle();
    final label = find.text('Typo tolerance');
    await tester.scrollUntilVisible(label, 240);
    final toggle = find.ancestor(
      of: label,
      matching: find.byType(SwitchListTile),
    );
    await tester.tap(label);
    await tester.pump();
    expect(tester.widget<SwitchListTile>(toggle).value, isFalse);
    await tester.tap(label);
    await tester.pump();
    expect(tester.widget<SwitchListTile>(toggle).value, isTrue);
    store.writes.first.complete();
    await tester.pump();
    expect(tester.widget<SwitchListTile>(toggle).value, isTrue);
    store.writes.last.complete();
    await tester.pumpAndSettle();
    expect(store.settings['typoTolerance'], isTrue);
    expect(store.totals, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a dialog can reverse during its entrance and return a result', (
    tester,
  ) async {
    bool? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await studliDialog<bool>(
                  context: context,
                  builder: (context) => AlertDialog(
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: const Text('Accept'),
                      ),
                    ],
                  ),
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 75));
    await tester.tap(find.text('Accept'));
    await tester.pumpAndSettle();
    expect(result, isTrue);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('storage details reuse both reads across rebuilds', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SettingsPage(store: store)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Library files'));
    await tester.pumpAndSettle();
    expect(find.byType(StoragePage), findsOneWidget);
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    expect(store.totals, 1);
    expect(store.scans, 1);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a dismissed profile save cannot pop Settings', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => Scaffold(body: SettingsPage(store: store)),
              ),
            ),
            child: const Text('Open settings'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open settings'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Your name'), 350);
    await tester.tap(find.text('Your name'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(store.saves, 1);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    store.pendingSave.complete();
    await tester.pumpAndSettle();
    expect(find.byType(SettingsPage), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
