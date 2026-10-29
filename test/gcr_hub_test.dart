import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/core/platform_bridge.dart';
import 'package:study_library/features/classroom_sync/classroom_controller.dart';
import 'package:study_library/features/classroom_sync/classroom_models.dart';
import 'package:study_library/features/classroom_sync/classroom_scheduler.dart';
import 'package:study_library/features/classroom_sync/sync_repository.dart';
import 'package:study_library/features/classroom_sync/sync_service.dart';
import 'classroom_remediation_test.dart' as fixture;

class RevisionDrive extends fixture.Drive {
  String revision = 'first';
  @override
  Future<void> download(RemoteAttachment item, String destinationPath) async {
    downloads++;
    await File(destinationPath).writeAsString('%PDF-1.4\n%$revision\n%%EOF');
  }
}

class ConsentDrive extends fixture.Drive {
  bool granted = false;
  @override
  Future<void> download(RemoteAttachment item, String destinationPath) async {
    if (item.isOfficeDocument && !granted) {
      throw const OfficeConversionConsentRequired();
    }
    await super.download(item, destinationPath);
  }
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
          PlatformBridge.runtime,
          (call) async =>
              call.method == 'freeSpace' ? 1024 * 1024 * 1024 : null,
        );
    directory = await Directory.systemTemp.createTemp('studli-hub-test-');
    store = LibraryStore(directory, factory: databaseFactoryFfi);
    await store.initialize();
    subject = await store.saveSubject('Biology');
    repository = ClassroomSyncRepository(store);
    await repository.rememberCourses([fixture.course]);
    await repository.setCourseEnabled(
      fixture.course,
      enabled: true,
      subjectId: subject,
    );
    await repository.confirmFirstSync('course');
    await store.setSetting('classroomConnected', true);
    await store.setSetting('classroomAccountId', 'account');
  });
  tearDown(() async {
    await store.close();
    await directory.delete(recursive: true);
  });
  test(
    'Google editor PDF export is not compared to source editor size',
    () async {
      final gateway = fixture.Gateway()
        ..attachments = [
          const RemoteAttachment(
            remoteFileId: 'doc',
            courseId: 'course',
            sourceItemId: 'post',
            sourceKind: 'Material',
            title: 'Notes',
            mimeType: 'application/vnd.google-apps.document',
            size: 99999,
          ),
        ];
      final service = ClassroomSyncService(
        store: store,
        classroom: gateway,
        drive: fixture.Drive(),
      );
      final result = await service.syncCourse(
        (await repository.courses()).single,
      );
      expect(result.failed, 0);
      expect(await store.materials(subjectId: subject), hasLength(1));
      await service.close();
    },
  );
  test('changing destination preserves a disabled course preference', () async {
    await repository.setCourseEnabled(
      fixture.course,
      enabled: false,
      subjectId: subject,
    );
    final target = await store.saveSubject('Combined');
    final controller = ClassroomSyncController(
      store,
      session: fixture.Session(),
    );
    await controller.mapSubject((await repository.courses()).single, target);
    final saved = (await repository.courses()).single;
    expect(saved.enabled, isFalse);
    expect(saved.subjectId, target);
    controller.dispose();
    await controller.shutdownComplete;
  });
  test(
    'missing Office consent preserves PDF sync without worker retry or reconnect',
    () async {
      final gateway = fixture.Gateway()
        ..attachments = [
          fixture.remote(id: 'pdf'),
          fixture
              .remote(id: 'office')
              .withMetadata(
                title: 'Lecture.pptx',
                mimeType:
                    'application/vnd.openxmlformats-officedocument.presentationml.presentation',
              ),
        ];
      final drive = ConsentDrive();
      await repository.setAutoSave('course', true);
      final result = await runClassroomBackgroundSync(
        store,
        session: fixture.Session(),
        serviceFactory: (store, client) => ClassroomSyncService(
          store: store,
          classroom: gateway,
          drive: drive,
        ),
      );
      expect(result, isTrue);
      final rows = await repository.details();
      expect(
        rows.firstWhere((r) => r['remoteFileId'] == 'pdf')['status'],
        'done',
      );
      expect(
        rows.firstWhere((r) => r['remoteFileId'] == 'office')['status'],
        'unavailable',
      );
      expect(store.settings['classroomNeedsReconnect'], isNot(true));
      expect(store.settings['classroomBackgroundRetryCount'], 0);
      drive.granted = true;
      final service = ClassroomSyncService(
        store: store,
        classroom: gateway,
        drive: drive,
      );
      expect(
        (await service.syncCourse((await repository.courses()).single)).failed,
        0,
      );
      expect(
        (await repository.details()).every((r) => r['status'] == 'done'),
        isTrue,
      );
      await service.close();
    },
  );
  for (final mime in [
    'application/vnd.openxmlformats-officedocument.presentationml.presentation',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  ]) {
    test(
      'Office PDF import separates bytes, repeats safely and preserves old work: $mime',
      () async {
        RemoteAttachment source(String md5) => fixture.remote().withMetadata(
          title: 'Lecture.pptx',
          mimeType: mime,
          size: 99999,
          md5Checksum: md5,
          modifiedTime: DateTime.utc(2026, 10, 25),
        );
        final gateway = fixture.Gateway()
          ..attachments = [source('source-md5-v1')];
        final drive = RevisionDrive();
        Future<void> run() async {
          final service = ClassroomSyncService(
            store: store,
            classroom: gateway,
            drive: drive,
          );
          try {
            final result = await service.syncCourse(
              (await repository.courses()).single,
            );
            expect(result.failed, 0);
          } finally {
            await service.close();
          }
        }

        await run();
        final original = (await store.materials(subjectId: subject)).single;
        expect(original.type, 'pdf');
        expect(original.size, isNot(99999));
        expect(
          (await repository.details()).single['md5Checksum'],
          'source-md5-v1',
        );
        await store.setSetting('bookmarks:${original.id}', [1]);
        await run();
        expect(drive.downloads, 1);
        gateway.attachments = [source('source-md5-v2')];
        await run();
        expect(drive.downloads, 1);
        expect((await repository.details()).single['hasUpdate'], 1);
        await repository.requestFile('course', 'remote');
        drive.revision = 'second';
        await run();
        final materials = await store.materials(subjectId: subject);
        expect(materials, hasLength(2));
        expect(materials.any((m) => m.id == original.id), isTrue);
        expect(store.settings['bookmarks:${original.id}'], [1]);
        expect(
          (await repository.details()).single['md5Checksum'],
          'source-md5-v2',
        );
      },
    );
  }
  test('low storage result reaches the controller immediately', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          PlatformBridge.runtime,
          (call) async => call.method == 'freeSpace' ? 1 : null,
        );
    final controller = ClassroomSyncController(
      store,
      session: fixture.Session(),
      serviceFactory: (s, _) => ClassroomSyncService(
        store: s,
        classroom: fixture.Gateway(),
        drive: fixture.Drive(),
      ),
    );
    await controller.load();
    await controller.sync((await repository.courses()).single);
    expect(controller.phase, ClassroomSyncPhase.storageLow);
    controller.dispose();
    await controller.shutdownComplete;
  });

  test(
    'checking a manual course discovers files without downloading them',
    () async {
      final drive = fixture.Drive();
      final controller = ClassroomSyncController(
        store,
        session: fixture.Session(),
        serviceFactory: (s, _) => ClassroomSyncService(
          store: s,
          classroom: fixture.Gateway(),
          drive: drive,
        ),
      );
      await controller.syncAll();
      expect(drive.downloads, 0);
      expect((await repository.details()).single['status'], 'pending');
      expect(controller.previews['course']!.fileCount, 1);
      controller.dispose();
      await controller.shutdownComplete;
    },
  );

  test(
    'missing local bytes are repaired without losing material identity or bookmarks',
    () async {
      final gateway = fixture.Gateway();
      final drive = RevisionDrive();
      Future<void> run() async {
        final service = ClassroomSyncService(
          store: store,
          classroom: gateway,
          drive: drive,
        );
        expect(
          (await service.syncCourse(
            (await repository.courses()).single,
          )).failed,
          0,
        );
        await service.close();
      }

      await run();
      final original = (await store.materials(subjectId: subject)).single;
      await store.setSetting('bookmarks:${original.id}', [1]);
      await store.fileFor(original.fileId!).delete();
      await run();
      final repaired = (await store.materials(subjectId: subject)).single;
      expect(repaired.id, original.id);
      expect(await store.fileFor(repaired.fileId!).exists(), isTrue);
      expect(store.settings['bookmarks:${original.id}'], [1]);
      expect(drive.downloads, 2);
    },
  );

  test(
    'acknowledging one update does not hide later revisions; saving keeps old work',
    () async {
      final gateway = fixture.Gateway()
        ..attachments = [fixture.remote(modified: DateTime.utc(2026, 10, 1))];
      final drive = RevisionDrive();
      Future<void> run() async {
        final service = ClassroomSyncService(
          store: store,
          classroom: gateway,
          drive: drive,
        );
        await service.syncCourse((await repository.courses()).single);
        await service.close();
      }

      await run();
      final original = (await store.materials(subjectId: subject)).single;
      await store.setSetting('bookmarks:${original.id}', [1]);
      gateway.attachments = [
        fixture.remote(modified: DateTime.utc(2026, 10, 2)),
      ];
      await run();
      expect((await repository.details()).single['hasUpdate'], 1);
      await repository.acknowledgeVersion('course', 'remote');
      await run();
      expect((await repository.details()).single['hasUpdate'], 0);
      gateway.attachments = [
        fixture.remote(modified: DateTime.utc(2026, 10, 3)),
      ];
      await run();
      expect((await repository.details()).single['hasUpdate'], 1);
      drive.revision = 'second';
      await repository.requestFile('course', 'remote');
      await run();
      final items = await store.materials(subjectId: subject);
      expect(items, hasLength(2));
      expect(items.any((i) => i.id == original.id), isTrue);
      expect(store.settings['bookmarks:${original.id}'], [1]);
      expect(
        (await repository.details()).single['localDocId'],
        isNot(original.id),
      );
      expect(await store.db.query('classroom_versions'), hasLength(1));
    },
  );

  test(
    'source occurrences reconcile only after successful full listing',
    () async {
      final gateway = fixture.Gateway()
        ..attachments = [
          fixture.remote(),
          const RemoteAttachment(
            remoteFileId: 'remote',
            courseId: 'course',
            sourceItemId: 'second-post',
            sourceKind: 'Classwork',
            title: 'Repeated attachment',
            mimeType: 'application/pdf',
          ),
        ];
      final drive = fixture.Drive();
      final first = ClassroomSyncService(
        store: store,
        classroom: gateway,
        drive: drive,
      );
      await first.syncCourse((await repository.courses()).single);
      await first.close();
      expect(drive.downloads, 1);
      expect((await repository.details()).single['occurrences'], 2);
      gateway.attachments = [];
      final next = ClassroomSyncService(
        store: store,
        classroom: gateway,
        drive: drive,
      );
      await next.syncCourse((await repository.courses()).single);
      await next.close();
      expect((await repository.details()).single['sourceMissing'], 1);
      expect(await store.materials(subjectId: subject), hasLength(1));
    },
  );

  test(
    'per-file action saves only the requested file and preserves exclusions',
    () async {
      final gateway = fixture.Gateway()
        ..attachments = [fixture.remote(), fixture.remote(id: 'other')];
      final drive = fixture.Drive();
      final service = ClassroomSyncService(
        store: store,
        classroom: gateway,
        drive: drive,
      );
      await service.syncCourse(
        (await repository.courses()).single,
        onlyIds: {'remote'},
      );
      expect(drive.downloads, 1);
      final row = (await repository.details()).firstWhere(
        (r) => r['remoteFileId'] == 'remote',
      );
      await store.deleteItem(row['localDocId'] as String);
      await expectLater(
        repository.requestFile('course', 'remote'),
        throwsA(isA<FormatException>()),
      );
      await repository.requestFile('course', 'remote', restore: true);
      expect(
        (await repository.details()).firstWhere(
          (r) => r['remoteFileId'] == 'remote',
        )['deletedByUser'],
        0,
      );
      await service.close();
    },
  );

  test(
    'review must be repeated when a teacher changes the approved batch',
    () async {
      final gateway = fixture.Gateway();
      final drive = fixture.Drive();
      final service = ClassroomSyncService(
        store: store,
        classroom: gateway,
        drive: drive,
      );
      final plan = await service.previewCourse('course');
      gateway.attachments = [
        fixture.remote(),
        fixture.remote(id: 'newly-added'),
      ];
      await expectLater(
        service.syncCourse((await repository.courses()).single, plan: plan),
        throwsA(isA<SyncUnavailable>()),
      );
      expect(drive.downloads, 0);
      await service.close();
    },
  );

  test(
    'new bytes never inherit bookmarks from a missing older version',
    () async {
      final drive = RevisionDrive();
      final gateway = fixture.Gateway()
        ..attachments = [fixture.remote(modified: DateTime.utc(2026, 10, 1))];
      final service = ClassroomSyncService(
        store: store,
        classroom: gateway,
        drive: drive,
      );
      await service.syncCourse((await repository.courses()).single);
      final old = (await store.materials(subjectId: subject)).single;
      await store.setSetting('bookmarks:${old.id}', [3]);
      await store.fileFor(old.fileId!).delete();
      drive.revision = 'new bytes';
      gateway.attachments = [
        fixture.remote(modified: DateTime.utc(2026, 10, 2)),
      ];
      await service.syncCourse((await repository.courses()).single);
      final linked = (await repository.details()).single['localDocId'];
      expect(linked, isNot(old.id));
      expect(
        (await store.db.query('classroom_versions')).single['versionKey'],
        DateTime.utc(2026, 10, 1).millisecondsSinceEpoch.toString(),
      );
      expect(
        (await store.db.query('classroom_versions')).single['localDocId'],
        old.id,
      );
      expect(store.settings['bookmarks:${old.id}'], [3]);
      await service.close();
    },
  );

  test('per-file retry cannot take a running worker lease', () async {
    final service = ClassroomSyncService(
      store: store,
      classroom: fixture.Gateway(),
      drive: fixture.Drive(),
    );
    await service.previewCourse('course');
    final owner = await repository.acquireLease('course');
    await expectLater(
      repository.requestFile('course', 'remote'),
      throwsA(isA<SyncUnavailable>()),
    );
    await repository.checkLease('course', owner);
    await repository.releaseLease('course', owner);
    await service.close();
  });

  test(
    'low space leaves course destination and saved pointers unchanged',
    () async {
      final service = ClassroomSyncService(
        store: store,
        classroom: fixture.Gateway(),
        drive: fixture.Drive(),
      );
      await service.syncCourse((await repository.courses()).single);
      final before = (await repository.details()).single['localDocId'];
      final target = await store.saveSubject('New destination');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            PlatformBridge.runtime,
            (call) async => call.method == 'freeSpace' ? 1 : null,
          );
      final controller = ClassroomSyncController(
        store,
        session: fixture.Session(),
      );
      await controller.mapSubject((await repository.courses()).single, target);
      expect((await repository.courses()).single.subjectId, subject);
      expect((await repository.details()).single['localDocId'], before);
      expect(controller.error.toString(), contains('space'));
      controller.dispose();
      await controller.shutdownComplete;
      await service.close();
    },
  );

  test(
    'activity keeps failures after retry succeeds and interrupted work recovers',
    () async {
      final item = fixture.remote();
      await repository.rememberInventory('course', [item]);
      await repository.setItemStatus(
        item,
        RemoteItemStatus.failed,
        error: 'Offline',
      );
      await repository.setItemStatus(item, RemoteItemStatus.done);
      expect(
        (await repository.activity()).map((r) => r['status']),
        containsAll(['failed', 'done']),
      );
      await repository.setItemStatus(item, RemoteItemStatus.downloading);
      await repository.setCourseState('course', 'syncing');
      final owner = await repository.acquireLease('course');
      await repository.recoverInterrupted();
      expect((await repository.details()).single['status'], 'downloading');
      await repository.releaseLease('course', owner);
      await repository.recoverInterrupted();
      expect((await repository.details()).single['status'], 'pending');
      expect(
        (await repository.details()).single['error'],
        contains('interrupted'),
      );
    },
  );

  test('checking during another save preserves its live state', () async {
    await repository.setCourseState('course', 'syncing');
    final owner = await repository.acquireLease('course');
    final controller = ClassroomSyncController(
      store,
      session: fixture.Session(),
      serviceFactory: (s, _) => ClassroomSyncService(
        store: s,
        classroom: fixture.Gateway(),
        drive: fixture.Drive(),
      ),
    );
    await controller.syncAll();
    expect((await repository.courses()).single.status, 'syncing');
    await repository.checkLease('course', owner);
    await repository.releaseLease('course', owner);
    controller.dispose();
    await controller.shutdownComplete;
  });

  test('review fingerprint includes revisions of locally duplicated files', () {
    SyncPlan plan(String revision) => SyncPlan(
      contentDuplicates: {
        'remote': ContentDuplicate(fixture.remote(md5: revision), 'local'),
      },
    );
    expect(plan('first').fingerprint, isNot(plan('second').fingerprint));
  });

  test(
    'source-only materials are inventoried and never passed to Drive hydration',
    () async {
      final gateway = fixture.Gateway()
        ..attachments = [
          const RemoteAttachment(
            remoteFileId: 'link',
            courseId: 'course',
            sourceItemId: 'post',
            sourceKind: 'Material',
            title: 'Reading',
            mimeType: 'text/link',
            kind: 'link',
            url: 'https://example.org',
            postBody: 'Read before class',
          ),
        ];
      final drive = fixture.Drive()
        ..hydration = (_) => throw StateError('must not hydrate links');
      final service = ClassroomSyncService(
        store: store,
        classroom: gateway,
        drive: drive,
      );
      final plan = await service.previewCourse('course');
      expect(plan.unsupported, hasLength(1));
      expect(plan.hydrationFailures, isEmpty);
      expect(
        (await repository.details()).single['latestMetadata'],
        contains('Read before class'),
      );
      expect(drive.downloads, 0);
      await service.close();
    },
  );
}
