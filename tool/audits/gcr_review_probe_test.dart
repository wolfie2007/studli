// HISTORICAL: these reproduce the pre-rebuild behavior, and are not release gates.
// Current regression coverage lives in test/gcr_hub_test.dart and related tests.
// Observational probes for the 2026-10-22 GCR review, not desired-behavior
// regression tests. These deliberately document the current defects. Run with:
// flutter test tool/audits/gcr_review_probe_test.dart --reporter expanded
// All fixtures use disposable host storage; no Google account or emulator data.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:googleapis/classroom/v1.dart' as api;
import 'package:googleapis_auth/googleapis_auth.dart';
import 'package:http/testing.dart';
import 'package:http/http.dart' as http;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/core/platform_bridge.dart';
import 'package:study_library/features/classroom_sync/classroom_controller.dart';
import 'package:study_library/features/classroom_sync/classroom_models.dart';
import 'package:study_library/features/classroom_sync/classroom_sync_page.dart';
import 'package:study_library/features/classroom_sync/google_classroom_clients.dart';
import 'package:study_library/features/classroom_sync/sync_engine.dart';
import 'package:study_library/features/classroom_sync/sync_repository.dart';
import 'package:study_library/features/classroom_sync/sync_service.dart';
import 'package:study_library/ui/design.dart';

const course = ClassroomCourse(id: 'course', name: 'Biology');
const attachment = RemoteAttachment(
  remoteFileId: 'file',
  courseId: 'course',
  sourceItemId: 'post',
  sourceKind: 'Material',
  title: 'Lecture',
  mimeType: 'application/pdf',
);

class Gateway implements ClassroomGateway {
  List<RemoteAttachment> attachments = [attachment];
  int enumerations = 0;
  @override
  Future<List<ClassroomCourse>> listActiveStudentCourses() async => [course];
  @override
  Future<List<RemoteAttachment>> listAttachments(String courseId) async {
    enumerations++;
    return attachments;
  }
}

class Drive implements DriveGateway {
  int downloads = 0;
  Object? hydrationError;
  @override
  Future<RemoteAttachment> hydrate(RemoteAttachment item) async {
    if (hydrationError != null) throw hydrationError!;
    return item;
  }

  @override
  Future<void> download(RemoteAttachment item, String destinationPath) async {
    downloads++;
    await File(destinationPath).writeAsString('%PDF-1.4\n%%EOF');
  }
}

class Session implements ClassroomSession {
  @override
  Future<AuthClient> connect() async => client();
  @override
  Future<AuthClient?> silentClient() async => client();
  @override
  Future<void> disconnect() async {}
  AuthClient client() => authenticatedClient(
    MockClient((_) async => http.Response('', 200)),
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);
  late Directory directory;
  late LibraryStore store;
  late ClassroomSyncRepository repository;
  late String subject;
  var freeBytes = 1024 * 1024 * 1024;
  setUp(() async {
    freeBytes = 1024 * 1024 * 1024;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          PlatformBridge.channel,
          (call) async => call.method == 'freeSpace' ? freeBytes : null,
        );
    directory = await Directory.systemTemp.createTemp('studli-gcr-review-');
    store = LibraryStore(directory, factory: databaseFactoryFfiNoIsolate);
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
    await store.setSetting('classroomConnected', true);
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

  test('review probe: a supplied preview is re-enumerated', () async {
    final gateway = Gateway();
    final sync = service(gateway, Drive());
    final preview = await sync.previewCourse(course.id);
    await sync.syncCourse((await repository.courses()).single, plan: preview);
    expect(gateway.enumerations, 2);
    await sync.close();
  });

  test(
    'review probe: native document source size rejects valid PDF export bytes',
    () async {
      final gateway = Gateway()
        ..attachments = [
          const RemoteAttachment(
            remoteFileId: 'doc',
            courseId: 'course',
            sourceItemId: 'post',
            sourceKind: 'Material',
            title: 'Google Doc',
            mimeType: 'application/vnd.google-apps.document',
            size: 12345,
          ),
        ];
      final sync = service(gateway, Drive());
      final result = await sync.syncCourse((await repository.courses()).single);
      expect(result.failed, 1);
      expect((await repository.details()).single['status'], 'failed');
      expect(await store.materials(subjectId: subject), isEmpty);
      // The precise size mismatch is also incorrectly replaced by a Drive error.
      expect(
        (await repository.details()).single['error'],
        contains('Google Drive'),
      );
      await sync.close();
    },
  );

  test('review probe: unsupported-only course reports up to date', () async {
    final gateway = Gateway()
      ..attachments = [
        const RemoteAttachment(
          remoteFileId: 'zip',
          courseId: 'course',
          sourceItemId: 'post',
          sourceKind: 'Material',
          title: 'Course pack',
          mimeType: 'application/zip',
        ),
      ];
    final sync = service(gateway, Drive());
    final result = await sync.syncCourse((await repository.courses()).single);
    expect(result.phase, ClassroomSyncPhase.upToDate);
    expect(result.total, 0);
    expect((await repository.details()).single['status'], 'unsupported');
    await sync.close();
  });

  test(
    'review probe: missing metadata is generic failed rather than missing',
    () async {
      final drive = Drive()
        ..hydrationError = const SyncHttpFailure(
          'File not found',
          statusCode: 404,
        );
      final sync = service(Gateway(), drive);
      final result = await sync.syncCourse((await repository.courses()).single);
      expect(result.total, 0);
      expect(result.failed, 1);
      final row = (await repository.details()).single;
      expect(row['status'], 'failed');
      expect(row['error'], contains('Try syncing again'));
      await sync.close();
    },
  );

  test(
    'review probe: reset preserves a tombstone the dialog says it clears',
    () async {
      await repository.setItemStatus(
        attachment,
        RemoteItemStatus.done,
        localDocId: 'missing-local',
      );
      await store.db.update('remote_items', {'deletedByUser': 1});
      await repository.resetCourseMemory(course.id);
      expect((await repository.details()).single['deletedByUser'], 1);
    },
  );

  test('review probe: missing local record still reports up to date', () async {
    await repository.setItemStatus(
      attachment,
      RemoteItemStatus.done,
      localDocId: 'missing-local',
    );
    final drive = Drive();
    final sync = service(Gateway(), drive);
    final result = await sync.syncCourse((await repository.courses()).single);
    expect(result.phase, ClassroomSyncPhase.upToDate);
    expect(drive.downloads, 0);
    expect(await store.materials(subjectId: subject), isEmpty);
    await sync.close();
  });

  test(
    'review probe: low storage persists but controller remains ready for review',
    () async {
      freeBytes = 1;
      final controller = ClassroomSyncController(
        store,
        session: Session(),
        serviceFactory: (_, _) => service(Gateway(), Drive()),
      );
      await controller.load();
      await controller.sync((await repository.courses()).single);
      expect((await repository.courses()).single.status, 'storageLow');
      expect(controller.phase, ClassroomSyncPhase.awaitingConfirmation);
      controller.dispose();
      await controller.shutdownComplete;
    },
  );

  test(
    'review probe: API returns other attachment kinds but adapter drops them',
    () async {
      final requests = <Uri>[];
      final client = MockClient((request) async {
        requests.add(request.url);
        if (request.url.path.endsWith('/courseWorkMaterials')) {
          return http.Response(
            jsonEncode({
              'courseWorkMaterial': [
                {
                  'id': 'post',
                  'title': 'Lecture',
                  'materials': [
                    {
                      'driveFile': {
                        'driveFile': {'id': 'file', 'title': 'Lecture.pdf'},
                      },
                    },
                    {
                      'link': {
                        'url': 'https://example.org/reading',
                        'title': 'Reading',
                      },
                    },
                    {
                      'youtubeVideo': {'id': 'video', 'title': 'Lecture video'},
                    },
                    {
                      'form': {
                        'formUrl': 'https://example.org/quiz',
                        'title': 'Quiz',
                      },
                    },
                  ],
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response(
          '{}',
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
      final gateway = GoogleClassroomGateway(api.ClassroomApi(client));
      final attachments = await gateway.listAttachments('course');
      expect(attachments.map((a) => a.remoteFileId), ['file']);
      expect(
        requests.first.queryParameters['fields'],
        isNot(contains('youtube')),
      );
      client.close();
    },
  );

  testWidgets('review probe: collapsed course hides its saved failure', (
    tester,
  ) async {
    await tester.runAsync(
      () => repository.setCourseState(
        course.id,
        'partialFailure',
        error: 'Review fixture: 2 changed versions',
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: libraryTheme(Brightness.light),
        home: ClassroomSyncPage(store: store),
      ),
    );
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    // Text exists in an offstage-size subtree, but takes zero visible space.
    final error = find.text('Review fixture: 2 changed versions');
    expect(error, findsOneWidget);
    expect(
      tester
          .hitTestOnBinding(tester.getCenter(error))
          .path
          .any((entry) => entry.target == tester.renderObject(error)),
      isFalse,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('review probe: details has no retry control', (tester) async {
    await tester.runAsync(
      () => repository.setItemStatus(
        attachment,
        RemoteItemStatus.failed,
        error: 'Review fixture: network failed',
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: libraryTheme(Brightness.light),
        home: ClassroomSyncDetailsPage(store: store),
      ),
    );
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.textContaining('failed ·'), findsOneWidget);
    expect(find.textContaining('Retry'), findsNothing);
    expect(find.byType(FilledButton), findsNothing);
    expect(find.byType(OutlinedButton), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('review probe: narrow large-text status actions overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: libraryTheme(Brightness.light),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: ClassroomSyncPage(store: store),
      ),
    );
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    final errors = <Object>[];
    Object? error;
    while ((error = tester.takeException()) != null) {
      errors.add(error!);
    }
    // Report actual layout results without asserting that broken layout is desired.
    debugPrint('GCR narrow/2x layout exceptions: ${errors.length} $errors');
    expect(
      errors.any((e) => e.toString().contains('RenderFlex overflowed')),
      isTrue,
    );
    await tester.pumpWidget(const SizedBox());
  });

  test(
    'review probe: course refresh ends up to date with no course ever downloaded',
    () async {
      await repository.setCourseEnabled(
        course,
        enabled: false,
        subjectId: subject,
      );
      final controller = ClassroomSyncController(
        store,
        session: Session(),
        serviceFactory: (_, _) => service(Gateway(), Drive()),
      );
      await controller.load();
      await controller.syncAll();
      expect(controller.phase, ClassroomSyncPhase.upToDate);
      expect((await repository.courses()).single.lastSync, isNull);
      controller.dispose();
      await controller.shutdownComplete;
    },
  );
}
