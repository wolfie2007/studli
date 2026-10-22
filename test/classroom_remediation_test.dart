import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:googleapis_auth/googleapis_auth.dart';
import 'package:http/http.dart' as http;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/core/models.dart';
import 'package:study_library/core/platform_bridge.dart';
import 'package:study_library/features/classroom_sync/classroom_controller.dart';
import 'package:study_library/features/classroom_sync/classroom_models.dart';
import 'package:study_library/features/classroom_sync/classroom_scheduler.dart';
import 'package:study_library/features/classroom_sync/google_classroom_clients.dart';
import 'package:study_library/features/classroom_sync/sync_engine.dart';
import 'package:study_library/features/classroom_sync/sync_repository.dart';
import 'package:study_library/features/classroom_sync/sync_service.dart';

const course = ClassroomCourse(id: 'course', name: 'Biology');
RemoteAttachment remote({
  String id = 'remote',
  String? md5,
  DateTime? modified,
}) => RemoteAttachment(
  remoteFileId: id,
  courseId: 'course',
  sourceItemId: 'post',
  sourceKind: 'Material',
  title: 'Lecture',
  mimeType: 'application/pdf',
  md5Checksum: md5,
  modifiedTime: modified,
);

class Gateway implements ClassroomGateway {
  List<ClassroomCourse> courses = [course];
  List<RemoteAttachment> attachments = [remote()];
  Future<List<ClassroomCourse>> Function()? enumerate;
  @override
  Future<List<ClassroomCourse>> listActiveStudentCourses() async =>
      enumerate != null ? enumerate!() : courses;
  @override
  Future<List<RemoteAttachment>> listAttachments(String courseId) async =>
      attachments;
}

class Drive implements DriveGateway {
  Future<RemoteAttachment> Function(RemoteAttachment)? hydration;
  int downloads = 0;
  @override
  Future<RemoteAttachment> hydrate(RemoteAttachment item) async =>
      hydration != null ? hydration!(item) : item;
  @override
  Future<void> download(RemoteAttachment item, String destinationPath) async {
    downloads++;
    await File(destinationPath).writeAsString('%PDF-1.4\n%%EOF');
  }
}

class Transport extends http.BaseClient {
  int closes = 0;
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async =>
      http.StreamedResponse(Stream.value([]), 200);
  @override
  void close() {
    closes++;
  }
}

class Session implements ClassroomSession, RenewingClassroomSession {
  final transports = <Transport>[];
  int invalidations = 0;
  @override
  String accountId = 'account';
  AuthClient client() {
    final transport = Transport();
    transports.add(transport);
    return authenticatedClient(
      transport,
      AccessCredentials(
        AccessToken(
          'Bearer',
          'token',
          DateTime.now().toUtc().add(const Duration(hours: 1)),
        ),
        null,
        [],
      ),
      closeUnderlyingClient: true,
    );
  }

  @override
  Future<AuthClient> connect() async => client();
  @override
  Future<AuthClient?> silentClient() async => client();
  @override
  Future<void> invalidateAuthorization() async {
    invalidations++;
  }

  @override
  Future<void> disconnect() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);
  late Directory directory;
  late LibraryStore store;
  late ClassroomSyncRepository repository;
  late String subject;
  setUp(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          PlatformBridge.channel,
          (call) async =>
              call.method == 'freeSpace' ? 1024 * 1024 * 1024 : null,
        );
    directory = await Directory.systemTemp.createTemp(
      'studli-classroom-remediation-',
    );
    store = LibraryStore(directory, factory: databaseFactoryFfi);
    await store.initialize();
    subject = await store.saveSubject('Biology');
    repository = ClassroomSyncRepository(store);
    await repository.rememberCourses([course]);
    await repository.setCourseEnabled(
      course,
      enabled: true,
      subjectId: subject,
    );
    await repository.confirmFirstSync(course.id);
  });
  tearDown(() async {
    await store.close();
    await directory.delete(recursive: true);
  });
  ClassroomSyncService service(Gateway gateway, Drive drive) =>
      ClassroomSyncService(
        store: store,
        classroom: gateway,
        drive: drive,
        retryPolicy: const RetryPolicy(maxAttempts: 1),
      );

  test(
    'metadata outage is a durable failure, never unsupported or up to date',
    () async {
      final drive = Drive()
        ..hydration = (_) async =>
            throw const SyncHttpFailure('service down', statusCode: 503);
      final sync = service(Gateway(), drive);
      final plan = await sync.previewCourse(course.id);
      expect(plan.hydrationFailures, hasLength(1));
      expect(plan.unsupported, isEmpty);
      final result = await sync.syncCourse((await repository.courses()).single);
      expect(result.phase, ClassroomSyncPhase.partialFailure);
      expect(result.failed, 1);
      final row = (await repository.details()).single;
      expect(row['status'], 'failed');
      expect(row['mimeType'], 'application/pdf');
      expect(drive.downloads, 0);
      await sync.close();
    },
  );

  test('401 metadata error propagates without fabricated metadata', () async {
    final sync = service(
      Gateway(),
      Drive()
        ..hydration = (_) async =>
            throw const SyncHttpFailure('invalid token', statusCode: 401),
    );
    await expectLater(
      sync.previewCourse(course.id),
      throwsA(isA<SyncHttpFailure>()),
    );
    expect(await repository.details(), isEmpty);
    await sync.close();
  });

  test(
    'shutdown joins held hydration and suppresses post-cancel stream writes',
    () async {
      final started = Completer<void>();
      final held = Completer<RemoteAttachment>();
      final sync = service(
        Gateway(),
        Drive()
          ..hydration = (_) {
            started.complete();
            return held.future;
          },
      );
      final events = <SyncProgress>[];
      final subscription = sync.progress.listen(events.add);
      final pending = sync.previewCourse(course.id);
      final assertion = expectLater(pending, throwsA(isA<SyncCanceled>()));
      await started.future;
      var closed = false;
      final closing = sync.close().then((_) {
        closed = true;
      });
      await Future<void>.delayed(Duration.zero);
      expect(closed, isFalse);
      final count = events.length;
      held.complete(remote());
      await assertion;
      await closing;
      expect(events, hasLength(count));
      await subscription.cancel();
      await expectLater(
        sync.previewCourse(course.id),
        throwsA(isA<SyncCanceled>()),
      );
    },
  );

  test(
    'complete membership refresh disables removed courses and preserves local material',
    () async {
      final note = await store.saveNote(
        subjectId: subject,
        title: 'Retained',
        body: 'My notes',
      );
      await repository.rememberCourses(const []);
      final missing = (await repository.courses()).single;
      expect(missing.course.courseState, 'INACCESSIBLE');
      expect(missing.enabled, isFalse);
      expect(await store.item(note), isNotNull);
      await repository.rememberCourses([course]);
      expect((await repository.courses()).single.course.courseState, 'ACTIVE');
    },
  );

  test(
    'lease excludes a second worker and invalidation rejects its late status write',
    () async {
      final owner = await repository.acquireLease(course.id);
      final other = ClassroomSyncRepository(store);
      await expectLater(
        other.acquireLease(course.id),
        throwsA(isA<SyncUnavailable>()),
      );
      repository.leaseOwner = owner;
      repository.leaseCourse = course.id;
      await other.invalidateCourse(course.id);
      await expectLater(
        repository.setItemStatus(
          remote(),
          RemoteItemStatus.done,
          localDocId: 'late',
        ),
        throwsA(isA<SyncCanceled>()),
      );
      expect(await repository.details(), isEmpty);
      final nextOwner = await other.acquireLease(course.id);
      await repository.releaseLease(course.id, owner);
      await other.checkLease(course.id, nextOwner);
      await other.releaseLease(course.id, nextOwner);
    },
  );

  test(
    'remote revision notices preserve imported bytes and annotated snapshot identity',
    () async {
      final file = File('${directory.path}/original.pdf');
      await file.writeAsString('%PDF-1.4\n%%EOF');
      final localId = await store.importFile(
        IncomingFile(
          path: file.path,
          name: 'original.pdf',
          size: await file.length(),
          type: 'pdf',
        ),
        subjectId: subject,
        title: 'Original',
      );
      await repository.setItemStatus(
        remote(md5: 'old'),
        RemoteItemStatus.done,
        localDocId: localId,
      );
      final drive = Drive();
      final sync = service(
        Gateway()..attachments = [remote(md5: 'new')],
        drive,
      );
      final result = await sync.syncCourse((await repository.courses()).single);
      expect(result.phase, ClassroomSyncPhase.partialFailure);
      expect(drive.downloads, 0);
      final row = (await repository.details()).single;
      expect(row['localDocId'], localId);
      expect(row['md5Checksum'], 'old');
      expect(row['error'], contains('snapshot'));
      expect(await store.item(localId!), isNotNull);
      await sync.close();
    },
  );

  test(
    'remapped snapshots copy once into destination and remain in original subject',
    () async {
      final target = await store.saveSubject('Destination');
      final file = File('${directory.path}/original.pdf');
      await file.writeAsString('%PDF-1.4\n%%EOF');
      final localId = await store.importFile(
        IncomingFile(
          path: file.path,
          name: 'original.pdf',
          size: await file.length(),
          type: 'pdf',
        ),
        subjectId: subject,
        title: 'Original',
      );
      await repository.setItemStatus(
        remote(),
        RemoteItemStatus.done,
        localDocId: localId,
      );
      await repository.setCourseEnabled(
        course,
        enabled: true,
        subjectId: target,
      );
      final sync = service(Gateway(), Drive());
      await sync.syncCourse((await repository.courses()).single);
      await sync.syncCourse((await repository.courses()).single);
      expect(await store.materials(subjectId: target), hasLength(1));
      expect(await store.materials(subjectId: subject), hasLength(1));
      final row = (await repository.details()).single;
      expect(
        (await store.item(row['localDocId'] as String))!.subjectId,
        target,
      );
      await sync.close();
    },
  );

  test(
    'account replacement fences held connection and explicit reconnect adopts epoch',
    () async {
      final entered = Completer<void>(), release = Completer<void>();
      var calls = 0;
      final gateway = Gateway()
        ..enumerate = () async {
          if (++calls == 1) {
            entered.complete();
            await release.future;
          }
          return [course];
        };
      final controller = ClassroomSyncController(
        store,
        session: Session(),
        serviceFactory: (_, _) => service(gateway, Drive()),
      );
      try {
        final connecting = controller.connect();
        await entered.future;
        await repository
            .disconnect(); // Same account-epoch boundary as replace.
        release.complete();
        await connecting;
        expect(store.settings['classroomConnected'], false);
        expect(await store.db.query('classroom_courses'), isEmpty);
        await controller.connect();
        expect(controller.error, isNull);
        expect(store.settings['classroomConnected'], true);
        expect(await store.db.query('classroom_courses'), hasLength(1));
      } finally {
        if (!release.isCompleted) release.complete();
        controller.dispose();
        await controller.shutdownComplete;
      }
    },
  );

  test(
    'foreground invalidates rejected token once and closes replaced clients',
    () async {
      final session = Session();
      var calls = 0;
      final gateway = Gateway()
        ..enumerate = () async {
          if (++calls == 1) {
            throw const SyncHttpFailure('invalid token', statusCode: 401);
          }
          return [course];
        };
      final controller = ClassroomSyncController(
        store,
        session: session,
        serviceFactory: (_, _) => service(gateway, Drive()),
      );
      await controller.connect();
      expect(controller.error, isNull);
      expect(calls, 2);
      expect(session.invalidations, 1);
      expect(session.transports.first.closes, 1);
      controller.dispose();
      await controller.shutdownComplete;
      expect(
        session.transports.every((transport) => transport.closes == 1),
        isTrue,
      );
    },
  );

  test(
    'repeated 401 stops after bounded retry and persists reconnect',
    () async {
      final session = Session();
      var calls = 0;
      final controller = ClassroomSyncController(
        store,
        session: session,
        serviceFactory: (_, _) => service(
          Gateway()
            ..enumerate = () async {
              calls++;
              throw const SyncHttpFailure('invalid token', statusCode: 401);
            },
          Drive(),
        ),
      );
      await controller.connect();
      expect(calls, 2);
      expect(session.invalidations, 1);
      expect(controller.phase, ClassroomSyncPhase.needsReconnect);
      expect(store.settings['classroomNeedsReconnect'], isTrue);
      expect(
        session.transports.every((transport) => transport.closes == 1),
        isTrue,
      );
      controller.dispose();
      await controller.shutdownComplete;
    },
  );

  test(
    'dispose while native authorization is outstanding drains and closes the result',
    () async {
      final session = _HeldSession();
      final controller = ClassroomSyncController(store, session: session);
      final pending = controller.connect();
      controller.dispose();
      final transport = Transport();
      session.held.complete(
        authenticatedClient(
          transport,
          AccessCredentials(
            AccessToken(
              'Bearer',
              'token',
              DateTime.now().toUtc().add(const Duration(hours: 1)),
            ),
            null,
            [],
          ),
          closeUnderlyingClient: true,
        ),
      );
      await pending;
      await controller.shutdownComplete;
      expect(transport.closes, 1);
      expect(store.settings['classroomConnected'], isNot(true));
    },
  );

  test(
    'background auth failure persists reconnect and does not report healthy success',
    () async {
      await store.setSetting('classroomConnected', true);
      final session = Session();
      final result = await runClassroomBackgroundSync(
        store,
        session: session,
        serviceFactory: (_, _) => service(
          Gateway()
            ..enumerate = () async =>
                throw const SyncHttpFailure('invalid token', statusCode: 401),
          Drive(),
        ),
      );
      expect(result, isTrue); // User recovery, no scheduler hot loop.
      expect(store.settings['classroomNeedsReconnect'], isTrue);
      expect(session.invalidations, 1);
      expect(session.transports.single.closes, 1);
    },
  );

  test(
    'expired lease can be replaced and old owner cannot release the successor',
    () async {
      final previous = await repository.acquireLease(course.id);
      await store.db.update(
        'classroom_sync_leases',
        {'expiresAt': 0},
        where: 'courseId=?',
        whereArgs: [course.id],
      );
      final next = await ClassroomSyncRepository(store).acquireLease(course.id);
      expect(next, isNot(previous));
      await repository.releaseLease(course.id, previous);
      await repository.checkLease(course.id, next);
      await repository.releaseLease(course.id, next);
    },
  );

  test(
    'native-document modification time notices preserve snapshot identity without MD5',
    () {
      final before = DateTime.utc(2026, 10, 1);
      final changed = DateTime.utc(2026, 10, 2);
      final plan = const ClassroomDiffEngine().diff(
        remote: [remote(modified: changed)],
        stored: [
          StoredRemoteItem(
            remoteFileId: 'remote',
            courseId: course.id,
            status: RemoteItemStatus.done,
            localDocId: 'original',
            modifiedTime: before,
          ),
        ],
        localDocumentsByMd5: {},
      );
      expect(plan.changedSnapshots.single.remoteFileId, 'remote');
      expect(plan.downloads, isEmpty);
    },
  );

  test(
    'restored persisted failure is visible after controller recreation',
    () async {
      await store.setSetting('classroomConnected', true);
      await repository.setCourseState(
        course.id,
        'partialFailure',
        error: 'Unresolved file',
      );
      final controller = ClassroomSyncController(store, session: Session());
      await controller.load();
      expect(controller.phase, ClassroomSyncPhase.partialFailure);
      controller.dispose();
      await controller.shutdownComplete;
    },
  );

  test('background retry is bounded and keeps durable diagnostic', () async {
    await store.setSetting('classroomConnected', true);
    final results = <bool>[];
    for (var i = 0; i < 4; i++) {
      results.add(
        await runClassroomBackgroundSync(
          store,
          session: Session(),
          serviceFactory: (_, _) => service(
            Gateway()
              ..enumerate = () async =>
                  throw const SyncHttpFailure('down', statusCode: 503),
            Drive(),
          ),
        ),
      );
    }
    expect(results, [false, false, false, true]);
    expect(store.settings['classroomLastBackgroundError'], isNotNull);
  });

  test(
    'background service outage requests scheduler backoff without clearing reconnect',
    () async {
      await store.setSetting('classroomConnected', true);
      await store.setSetting('classroomNeedsReconnect', true);
      final result = await runClassroomBackgroundSync(
        store,
        session: Session(),
        serviceFactory: (_, _) => service(
          Gateway()
            ..enumerate = () async =>
                throw const SyncHttpFailure('down', statusCode: 503),
          Drive(),
        ),
      );
      expect(result, isFalse);
      expect(store.settings['classroomNeedsReconnect'], isTrue);
    },
  );
}

class _HeldSession implements ClassroomSession {
  final held = Completer<AuthClient>();
  @override
  Future<AuthClient> connect() => held.future;
  @override
  Future<AuthClient?> silentClient() => held.future;
  @override
  Future<void> disconnect() async {}
}
