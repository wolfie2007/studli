import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:googleapis/classroom/v1.dart' as api;
import 'package:googleapis_auth/googleapis_auth.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/core/platform_bridge.dart';
import 'package:study_library/features/classroom_sync/classroom_config.dart';
import 'package:study_library/features/classroom_sync/classroom_models.dart';
import 'package:study_library/features/classroom_sync/google_classroom_clients.dart';
import 'package:study_library/features/classroom_sync/sync_engine.dart';
import 'package:study_library/features/classroom_sync/sync_repository.dart';
import 'package:study_library/features/classroom_sync/sync_service.dart';

RemoteAttachment attachment(String id, {int? size}) => RemoteAttachment(
  remoteFileId: id,
  courseId: 'course',
  sourceItemId: 'post',
  sourceKind: 'Material',
  title: '$id.pdf',
  mimeType: 'application/pdf',
  size: size,
);

class _Classroom implements ClassroomGateway {
  final List<RemoteAttachment> items;
  _Classroom(this.items);
  @override
  Future<List<ClassroomCourse>> listActiveStudentCourses() async => [
    const ClassroomCourse(id: 'course', name: 'Course'),
  ];
  @override
  Future<List<RemoteAttachment>> listAttachments(String courseId) async =>
      items;
}

class _Drive implements DriveGateway {
  final hydrated = <String>[];
  final downloaded = <String>[];
  Future<RemoteAttachment> Function(RemoteAttachment)? hold;
  @override
  Future<RemoteAttachment> hydrate(RemoteAttachment item) async {
    hydrated.add(item.remoteFileId);
    return hold == null ? item : await hold!(item);
  }

  @override
  Future<void> download(RemoteAttachment item, String path) async {
    downloaded.add(item.remoteFileId);
    await File(path).writeAsString('%PDF-1.4\n${item.remoteFileId}\n%%EOF');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);

  test('known oversized binaries never issue a network request', () async {
    var requests = 0;
    final transport = MockClient((_) async {
      requests++;
      return http.Response('', 200);
    });
    final client = authenticatedClient(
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
    final item = attachment('large', size: ClassroomConfig.maxFileBytes + 1);
    final plan = const ClassroomDiffEngine().diff(
      remote: [item],
      stored: [],
      localDocumentsByMd5: {},
    );
    expect(plan.downloads, isEmpty);
    expect(plan.unavailable, [item]);
    await expectLater(
      GoogleDriveGateway(client).download(item, 'unused'),
      throwsA(isA<SyncFileTooLarge>()),
    );
    expect(requests, 0);
    client.close();
  });

  test('paginated inventory resumes after the last committed page', () async {
    final requests = <Uri>[];
    final transport = MockClient((request) async {
      requests.add(request.url);
      final path = request.url.path;
      final Object response;
      if (path.endsWith('/topics')) {
        response = {'topic': <Object>[]};
      } else if (path.endsWith('/courseWorkMaterials')) {
        final second = request.url.queryParameters['pageToken'] == 'next';
        response = {
          'courseWorkMaterial': [
            {
              'id': second ? 'p2' : 'p1',
              'title': 'Post',
              'materials': [
                {
                  'driveFile': {
                    'driveFile': {'id': second ? 'f2' : 'f1', 'title': 'File'},
                  },
                },
              ],
            },
          ],
          if (!second) 'nextPageToken': 'next',
        };
      } else {
        response = <String, Object>{};
      }
      return http.Response(
        jsonEncode(response),
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    var saved = <String, Object?>{};
    var pages = 0;
    await expectLater(
      GoogleClassroomGateway(api.ClassroomApi(transport)).resumeAttachments(
        'course',
        checkpoint: {},
        save: (state) async {
          saved = Map<String, Object?>.from(
            jsonDecode(jsonEncode(state)) as Map,
          );
          pages++;
        },
        shouldYield: () => pages == 2,
      ),
      throwsA(isA<SyncYielded>()),
    );
    final resumed = await GoogleClassroomGateway(api.ClassroomApi(transport))
        .resumeAttachments(
          'course',
          checkpoint: saved,
          save: (_) async {},
          shouldYield: () => false,
        );
    expect(resumed.map((item) => item.remoteFileId), ['f1', 'f2']);
    expect(requests.where((uri) => uri.path.endsWith('/topics')), hasLength(1));
    expect(
      requests.where(
        (uri) =>
            uri.path.endsWith('/courseWorkMaterials') &&
            uri.queryParameters['pageToken'] == null,
      ),
      hasLength(1),
    );
    transport.close();
  });

  group('durable worker batches', () {
    late Directory directory;
    late LibraryStore store;
    late ClassroomSyncRepository repository;
    setUp(() async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            PlatformBridge.runtime,
            (call) async =>
                call.method == 'freeSpace' ? 1024 * 1024 * 1024 : null,
          );
      directory = await Directory.systemTemp.createTemp('studli-sync-budget-');
      store = LibraryStore(directory, factory: databaseFactoryFfi);
      await store.initialize();
      repository = ClassroomSyncRepository(store);
      const course = ClassroomCourse(id: 'course', name: 'Course');
      await repository.rememberCourses([course]);
      await repository.setCourseEnabled(
        course,
        enabled: true,
        subjectId: await store.saveSubject('Course'),
      );
      await repository.confirmFirstSync('course');
    });
    tearDown(() async {
      await store.close();
      await directory.delete(recursive: true);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(PlatformBridge.runtime, null);
    });
    ClassroomSyncService service(_Drive drive, List<RemoteAttachment> items) =>
        ClassroomSyncService(
          store: store,
          classroom: _Classroom(items),
          drive: drive,
          retryPolicy: const RetryPolicy(maxAttempts: 1),
        );

    test(
      'next engine imports the next batch without redownloading done files',
      () async {
        final items = List.generate(4, (index) => attachment('file$index'));
        final firstDrive = _Drive();
        final first = service(firstDrive, items)
          ..enableBackground(budget: const Duration(minutes: 1));
        await first.syncCourse((await repository.courses()).single);
        expect(firstDrive.downloaded.toSet(), {'file0', 'file1', 'file2'});
        expect((await repository.backgroundCheckpoint('course'))['offset'], 3);
        await first.close();
        await store.close();
        store = LibraryStore(directory, factory: databaseFactoryFfi);
        await store.initialize();
        repository = ClassroomSyncRepository(store);
        final nextDrive = _Drive();
        final next = service(nextDrive, items)
          ..enableBackground(budget: const Duration(minutes: 1));
        await next.syncCourse((await repository.courses()).single);
        expect(nextDrive.hydrated, ['file3']);
        expect(nextDrive.downloaded, ['file3']);
        expect(await repository.backgroundCheckpoint('course'), isEmpty);
        expect(await store.db.query('materials'), hasLength(4));
        await next.close();
      },
    );

    test('deadline keeps completed metadata for the next worker', () async {
      final held = Completer<RemoteAttachment>();
      final entered = Completer<void>();
      final items = [attachment('first'), attachment('second')];
      final firstDrive = _Drive()
        ..hold = (item) async {
          if (item.remoteFileId == 'second') {
            entered.complete();
            return held.future;
          }
          return item;
        };
      final first = service(firstDrive, items)
        ..enableBackground(budget: const Duration(seconds: 1));
      final pending = first.syncCourse((await repository.courses()).single);
      final assertion = expectLater(pending, throwsA(isA<SyncCanceled>()));
      await entered.future;
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      held.complete(items.last);
      await assertion;
      expect(first.backgroundYielded, true);
      expect(
        (await repository.backgroundCheckpoint('course'))['metadata'],
        contains('first'),
      );
      await first.close();
      final nextDrive = _Drive();
      final next = service(nextDrive, items)
        ..enableBackground(budget: const Duration(minutes: 1));
      await next.syncCourse((await repository.courses()).single);
      expect(nextDrive.hydrated, ['second']);
      expect(nextDrive.downloaded.toSet(), {'first', 'second'});
      await next.close();
    });

    test(
      'permanent size refusal is unavailable and survives later passes',
      () async {
        final item = attachment(
          'large',
          size: ClassroomConfig.maxFileBytes + 1,
        );
        for (var attempt = 0; attempt < 2; attempt++) {
          final drive = _Drive();
          final sync = service(drive, [item]);
          await sync.syncCourse((await repository.courses()).single);
          expect(drive.downloaded, isEmpty);
          expect((await repository.details()).single['status'], 'unavailable');
          expect(
            (await repository.details()).single['error'],
            contains('250 MB'),
          );
          await sync.close();
        }
      },
    );
  });
}
