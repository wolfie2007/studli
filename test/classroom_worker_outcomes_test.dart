import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:googleapis_auth/googleapis_auth.dart';
import 'package:http/http.dart' as http;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/core/platform_bridge.dart';
import 'package:study_library/features/classroom_sync/classroom_models.dart';
import 'package:study_library/features/classroom_sync/classroom_scheduler.dart';
import 'package:study_library/features/classroom_sync/google_classroom_clients.dart';
import 'package:study_library/features/classroom_sync/sync_engine.dart';
import 'package:study_library/features/classroom_sync/sync_repository.dart';
import 'package:study_library/features/classroom_sync/sync_service.dart';

const _course = ClassroomCourse(id: 'course', name: 'Course');

class _Transport extends http.BaseClient {
  int closes = 0;
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async =>
      http.StreamedResponse(Stream.value([]), 200);
  @override
  void close() => closes++;
}

class _Session implements ClassroomSession, RenewingClassroomSession {
  final entered = Completer<void>();
  final transports = <_Transport>[];
  Completer<AuthClient?>? held;
  int invalidations = 0;
  @override
  String accountId = 'account-a';
  @override
  Future<AuthClient?> silentClient() async {
    if (!entered.isCompleted) entered.complete();
    return held == null ? connect() : held!.future;
  }

  @override
  Future<AuthClient> connect() async {
    final transport = _Transport();
    transports.add(transport);
    return authenticatedClient(
      transport,
      AccessCredentials(
        AccessToken(
          'Bearer',
          'fixture',
          DateTime.now().toUtc().add(const Duration(hours: 1)),
        ),
        null,
        [],
      ),
      closeUnderlyingClient: true,
    );
  }

  @override
  Future<void> disconnect() async {}
  @override
  Future<void> invalidateAuthorization() async => invalidations++;
}

class _Classroom implements ClassroomGateway {
  final entered = Completer<void>();
  Completer<List<ClassroomCourse>>? held;
  DateTime? firstModified;
  @override
  Future<List<ClassroomCourse>> listActiveStudentCourses() async {
    if (!entered.isCompleted) entered.complete();
    return held == null ? [_course] : held!.future;
  }

  @override
  Future<List<RemoteAttachment>> listAttachments(String courseId) async =>
      List.generate(
        4,
        (index) => RemoteAttachment(
          remoteFileId: 'f$index',
          courseId: courseId,
          sourceItemId: 'post$index',
          sourceKind: 'Material',
          title: 'f$index.pdf',
          mimeType: 'application/pdf',
          modifiedTime: index == 0 ? firstModified : null,
        ),
      );
}

class _Drive implements DriveGateway {
  Object? failure;
  Object? hydrationFailure;
  final downloaded = <String>[];
  @override
  Future<RemoteAttachment> hydrate(RemoteAttachment item) async {
    if (item.remoteFileId == 'f0' && hydrationFailure != null) {
      throw hydrationFailure!;
    }
    return item;
  }

  @override
  Future<void> download(RemoteAttachment item, String path) async {
    downloaded.add(item.remoteFileId);
    if (item.remoteFileId == 'f0' && failure != null) throw failure!;
    await File(path).writeAsString('%PDF-1.4\n${item.remoteFileId}\n%%EOF');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);
  late Directory directory;
  late LibraryStore store;
  late LibraryStore worker;
  late ClassroomSyncRepository repository;
  setUp(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          PlatformBridge.runtime,
          (call) async =>
              call.method == 'freeSpace' ? 1024 * 1024 * 1024 : null,
        );
    directory = await Directory.systemTemp.createTemp(
      'studli-worker-outcomes-',
    );
    store = LibraryStore(directory, factory: databaseFactoryFfi);
    await store.initialize();
    repository = ClassroomSyncRepository(store);
    await repository.updateConnection({
      'classroomConnected': true,
      'classroomAccountId': 'account-a',
      'classroomNeedsReconnect': false,
    });
    worker = LibraryStore(directory, factory: databaseFactoryFfi);
    await worker.initialize(background: true);
  });
  tearDown(() async {
    await worker.close();
    await store.close();
    await directory.delete(recursive: true);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(PlatformBridge.runtime, null);
  });

  Future<void> replaceAccount() async {
    await repository.disconnect();
    await repository.updateConnection({
      'classroomConnected': true,
      'classroomAccountId': 'account-b',
      'classroomNeedsReconnect': false,
      'classroomBackgroundRetryCount': 2,
      'classroomLastBackgroundError': 'Current account diagnostic',
      'classroomBackgroundLastCourse': 'current-course',
    });
  }

  Future<void> expectNewAccountUntouched() async {
    final settings = await store.value('settings') as Map;
    expect(settings['classroomAccountId'], 'account-b');
    expect(settings['classroomNeedsReconnect'], false);
    expect(settings['classroomBackgroundRetryCount'], 2);
    expect(
      settings['classroomLastBackgroundError'],
      'Current account diagnostic',
    );
    expect(settings['classroomBackgroundLastCourse'], 'current-course');
  }

  for (final outcome in ['null', '401', '503', 'client']) {
    test('replaced account ignores obsolete silent auth $outcome', () async {
      final session = _Session()..held = Completer<AuthClient?>();
      var constructed = 0;
      final pending = runClassroomBackgroundSync(
        worker,
        session: session,
        serviceFactory: (s, _) {
          constructed++;
          return ClassroomSyncService(
            store: s,
            classroom: _Classroom(),
            drive: _Drive(),
          );
        },
      );
      await session.entered.future;
      await replaceAccount();
      if (outcome == 'null') {
        session.held!.complete(null);
      } else if (outcome == 'client') {
        session.held!.complete(await session.connect());
      } else {
        session.held!.completeError(
          SyncHttpFailure('old failure', statusCode: int.parse(outcome)),
        );
      }
      expect(await pending, true);
      await expectNewAccountUntouched();
      expect(constructed, 0);
      expect(session.invalidations, 0);
      expect(
        session.transports.every((transport) => transport.closes == 1),
        true,
      );
    });
  }

  test(
    'worker captures durable connection before native authorization',
    () async {
      await replaceAccount();
      final session = _Session()..accountId = 'account-b';
      var constructed = 0;
      expect(
        await runClassroomBackgroundSync(
          worker,
          session: session,
          serviceFactory: (s, _) {
            constructed++;
            expect(s.settings['classroomAccountId'], 'account-b');
            return ClassroomSyncService(
              store: s,
              classroom: _Classroom(),
              drive: _Drive(),
            );
          },
        ),
        true,
      );
      expect(constructed, 1);
      expect(
        (await store.value('settings') as Map)['classroomNeedsReconnect'],
        false,
      );
      expect(session.transports.single.closes, 1);
    },
  );

  test(
    'durable disconnection skips auth even with a stale connected cache',
    () async {
      await repository.disconnect();
      final session = _Session();
      expect(worker.settings['classroomConnected'], true);
      expect(await runClassroomBackgroundSync(worker, session: session), true);
      expect(session.entered.isCompleted, false);
    },
  );

  test(
    'replaced account ignores obsolete course enumeration failure',
    () async {
      final gateway = _Classroom()..held = Completer<List<ClassroomCourse>>();
      final session = _Session();
      final pending = runClassroomBackgroundSync(
        worker,
        session: session,
        serviceFactory: (s, _) => ClassroomSyncService(
          store: s,
          classroom: gateway,
          drive: _Drive(),
          retryPolicy: const RetryPolicy(maxAttempts: 1),
        ),
      );
      await gateway.entered.future;
      await replaceAccount();
      gateway.held!.completeError(
        const SyncHttpFailure('old token', statusCode: 401),
      );
      expect(await pending, true);
      await expectNewAccountUntouched();
      expect(session.invalidations, 0);
      expect(session.transports.single.closes, 1);
    },
  );

  Future<void> enableCourse() async {
    await repository.rememberCourses([_course]);
    await repository.setCourseEnabled(
      _course,
      enabled: true,
      subjectId: await store.saveSubject('Course'),
    );
    await repository.confirmFirstSync('course');
    await repository.setAutoSave('course', true);
  }

  Future<bool> runBatch(_Classroom classroom, _Drive drive) =>
      runClassroomBackgroundSync(
        worker,
        session: _Session(),
        serviceFactory: (s, _) => ClassroomSyncService(
          store: s,
          classroom: classroom,
          drive: drive,
          retryPolicy: const RetryPolicy(maxAttempts: 1),
        ),
      );

  test(
    'later batch keeps earlier failure and retries stop at the existing cap',
    () async {
      await enableCourse();
      final drive = _Drive()
        ..failure = const SyncHttpFailure('down', statusCode: 503);
      final finalPasses = <bool>[];
      for (var cycle = 0; cycle < 4; cycle++) {
        expect(await runBatch(_Classroom(), drive), false);
        finalPasses.add(await runBatch(_Classroom(), drive));
        expect((await repository.courses()).single.status, 'partialFailure');
        expect(
          (await repository.details()).firstWhere(
            (row) => row['remoteFileId'] == 'f0',
          )['status'],
          'failed',
        );
      }
      expect(finalPasses, [false, false, false, true]);
      expect(
        (await store.value('settings') as Map)['classroomBackgroundRetryCount'],
        4,
      );
      expect(drive.downloaded.where((id) => id != 'f0'), hasLength(3));
    },
  );

  test(
    'permanent refusal stays partial without a scheduler retry loop',
    () async {
      await enableCourse();
      final drive = _Drive()
        ..failure = const SyncHttpFailure('permission denied', statusCode: 403);
      expect(await runBatch(_Classroom(), drive), false);
      expect(await runBatch(_Classroom(), drive), true);
      expect((await repository.courses()).single.status, 'partialFailure');
      expect(
        (await repository.details()).firstWhere(
          (row) => row['remoteFileId'] == 'f0',
        )['status'],
        'unavailable',
      );
      expect(
        (await store.value('settings') as Map)['classroomBackgroundRetryCount'],
        0,
      );
    },
  );

  test(
    'later batch retains a saved snapshot update notice without retrying it',
    () async {
      await enableCourse();
      final gateway = _Classroom()..firstModified = DateTime.utc(2026, 1, 1);
      final initial = ClassroomSyncService(
        store: store,
        classroom: gateway,
        drive: _Drive(),
      );
      try {
        await initial.syncCourse((await repository.courses()).single);
      } finally {
        await initial.close();
      }
      final original = (await repository.details()).firstWhere(
        (row) => row['remoteFileId'] == 'f0',
      )['localDocId'];
      gateway.firstModified = DateTime.utc(2026, 1, 2);
      expect(await runBatch(gateway, _Drive()), false);
      expect(await runBatch(gateway, _Drive()), true);
      final linked = (await repository.courses()).single;
      expect(linked.status, 'partialFailure');
      expect(linked.error, contains('1 files changed'));
      final row = (await repository.details()).firstWhere(
        (row) => row['remoteFileId'] == 'f0',
      );
      expect(row['hasUpdate'], 1);
      expect(row['localDocId'], original);
    },
  );

  for (final status in [503, 403]) {
    test(
      'saved snapshot metadata $status persists across batches and recovers',
      () async {
        await enableCourse();
        final initial = ClassroomSyncService(
          store: store,
          classroom: _Classroom(),
          drive: _Drive(),
        );
        try {
          await initial.syncCourse((await repository.courses()).single);
        } finally {
          await initial.close();
        }
        final original = (await repository.details()).firstWhere(
          (row) => row['remoteFileId'] == 'f0',
        )['localDocId'];
        final drive = _Drive()
          ..hydrationFailure = SyncHttpFailure(
            'metadata failure',
            statusCode: status,
          );
        expect(await runBatch(_Classroom(), drive), false);
        expect(await runBatch(_Classroom(), drive), status != 503);
        expect((await repository.courses()).single.status, 'partialFailure');
        var row = (await repository.details()).firstWhere(
          (row) => row['remoteFileId'] == 'f0',
        );
        expect(row['status'], 'done');
        expect(row['localDocId'], original);
        expect(row['error'], isNotNull);
        expect(drive.downloaded, isEmpty);
        final healthy = _Drive();
        expect(await runBatch(_Classroom(), healthy), false);
        expect(await runBatch(_Classroom(), healthy), true);
        expect((await repository.courses()).single.status, 'upToDate');
        row = (await repository.details()).firstWhere(
          (row) => row['remoteFileId'] == 'f0',
        );
        expect(row['localDocId'], original);
        expect(row['error'], isNull);
        expect(healthy.downloaded, isEmpty);
        expect(
          await store.db.query(
            'meta',
            where: 'key LIKE ?',
            whereArgs: ['classroomMetadataFailures:%'],
          ),
          isEmpty,
        );
      },
    );
  }

  test(
    'metadata failure memory is pruned for missing sources, reset and disconnect',
    () async {
      await enableCourse();
      final items = await _Classroom().listAttachments('course');
      Future<void> fail() async {
        await repository.rememberInventory('course', items);
        await repository.recordHydrationFailure(
          HydrationFailure(
            items.first,
            const SyncHttpFailure('down', statusCode: 503),
          ),
        );
      }

      Future<List<Map<String, Object?>>> memory() => store.db.query(
        'meta',
        where: 'key LIKE ?',
        whereArgs: ['classroomMetadataFailures:%'],
      );
      await fail();
      expect(await memory(), hasLength(1));
      await repository.rememberInventory('course', items.skip(1).toList());
      expect(await memory(), isEmpty);
      await fail();
      await repository.resetCourseMemory('course');
      expect(await memory(), isEmpty);
      await fail();
      await repository.disconnect();
      expect(await memory(), isEmpty);
    },
  );

  test(
    'missing sources and deletion tombstones do not keep a course failing',
    () async {
      await enableCourse();
      final sync = ClassroomSyncService(
        store: store,
        classroom: _Classroom(),
        drive: _Drive(),
      );
      try {
        await sync.previewCourse('course');
      } finally {
        await sync.close();
      }
      await store.db.update(
        'remote_items',
        {'status': 'failed', 'sourceMissing': 1, 'hasUpdate': 1},
        where: 'remoteFileId=?',
        whereArgs: ['f0'],
      );
      await store.db.update(
        'remote_items',
        {'status': 'failed', 'deletedByUser': 1, 'hasUpdate': 1},
        where: 'remoteFileId=?',
        whereArgs: ['f1'],
      );
      await store.db.update(
        'remote_items',
        {'status': 'done'},
        where: 'remoteFileId IN (?,?)',
        whereArgs: ['f2', 'f3'],
      );
      final outcome = await repository.courseOutcomes('course');
      expect(outcome.failures, 0);
      expect(outcome.updates, 0);
      expect(outcome.pending, false);
      expect(outcome.retryable, false);
    },
  );
}
