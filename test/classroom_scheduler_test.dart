import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:googleapis_auth/googleapis_auth.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/features/classroom_sync/classroom_scheduler.dart';
import 'package:study_library/features/classroom_sync/google_classroom_clients.dart';

class _FakeSession extends GoogleClassroomSession {
  _FakeSession({this.throwOnUse = false});

  final bool throwOnUse;
  bool used = false;

  @override
  Future<void> initialize() async {}

  @override
  Future<AuthClient?> silentClient() async {
    used = true;
    if (throwOnUse) throw StateError('silent auth failed');
    return null;
  }
}

Future<LibraryStore> openStore(Directory directory) async {
  final store = LibraryStore(directory, factory: databaseFactoryFfi);
  await store.initialize();
  return store;
}

/// A real query against the store; the old background task closed this shared
/// database in its finally block, which made every later query throw.
Future<void> expectDatabaseUsable(LibraryStore store) async {
  expect(await store.db.query('meta'), isNotEmpty);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);

  test(
    'background sync keeps the library database usable without silent auth',
    () async {
      final directory = await Directory.systemTemp.createTemp('studli-bg-sync');
      final store = await openStore(directory);
      try {
        await store.setSetting('classroomConnected', true, notify: false);

        await runClassroomBackgroundSync(store, session: _FakeSession());

        await expectDatabaseUsable(store);
        expect(store.settings['classroomNeedsReconnect'], isTrue);
      } finally {
        await store.db.close();
        await directory.delete(recursive: true);
      }
    },
  );

  test(
    'background sync keeps the library database usable when silent auth throws',
    () async {
      final directory = await Directory.systemTemp.createTemp('studli-bg-sync');
      final store = await openStore(directory);
      try {
        await store.setSetting('classroomConnected', true, notify: false);

        final result = await runClassroomBackgroundSync(
          store,
          session: _FakeSession(throwOnUse: true),
        );

        await expectDatabaseUsable(store);
        expect(result, isFalse);
        expect(store.settings['classroomNeedsReconnect'], isNot(true));
      } finally {
        await store.db.close();
        await directory.delete(recursive: true);
      }
    },
  );

  test('background sync leaves an unconnected library untouched', () async {
    final directory = await Directory.systemTemp.createTemp('studli-bg-sync');
    final store = await openStore(directory);
    try {
      final session = _FakeSession();

      await runClassroomBackgroundSync(store, session: session);

      expect(session.used, isFalse);
      await expectDatabaseUsable(store);
      expect(store.settings['classroomNeedsReconnect'], isNot(true));
    } finally {
      await store.db.close();
      await directory.delete(recursive: true);
    }
  });
}
