import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:googleapis_auth/googleapis_auth.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/core/models.dart';
import 'package:study_library/features/classroom_sync/classroom_controller.dart';
import 'package:study_library/features/classroom_sync/classroom_models.dart';
import 'package:study_library/features/classroom_sync/google_classroom_clients.dart';
import 'package:study_library/features/classroom_sync/sync_engine.dart';
import 'package:study_library/features/classroom_sync/sync_repository.dart';

/// A Google account side that always fails, so the controller's failure
/// handling can be tested without reaching Google (CS2).
class _FailingSession implements ClassroomSession {
  final Object error;
  _FailingSession(this.error);

  @override
  Future<AuthClient> connect() async => throw error;

  @override
  Future<AuthClient?> silentClient() async => throw error;

  @override
  Future<void> disconnect() async {}
}

RemoteAttachment attachment(
  String id, {
  String mime = 'application/pdf',
  String? md5,
  bool downloadable = true,
}) => RemoteAttachment(
  remoteFileId: id,
  courseId: 'course-1',
  sourceItemId: 'post-1',
  sourceKind: 'Material',
  title: 'Lecture $id',
  mimeType: mime,
  md5Checksum: md5,
  downloadable: downloadable,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);

  group('Classroom diff engine', () {
    test('downloads only new supported available files', () {
      final plan = const ClassroomDiffEngine().diff(
        remote: [
          attachment('new'),
          attachment('known'),
          attachment(
            'docx',
            mime:
                'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
          ),
          attachment('blocked', downloadable: false),
        ],
        stored: const [
          StoredRemoteItem(
            remoteFileId: 'known',
            courseId: 'course-1',
            localDocId: 'local-known',
            status: RemoteItemStatus.done,
          ),
        ],
        localDocumentsByMd5: const {},
      );
      expect(plan.downloads.map((item) => item.remoteFileId), ['new']);
      expect(plan.alreadyKnown.map((item) => item.remoteFileId), ['known']);
      expect(plan.unsupported.map((item) => item.remoteFileId), ['docx']);
      expect(plan.unavailable.map((item) => item.remoteFileId), ['blocked']);
    });

    test('dedupes a remote file against manually imported content by md5', () {
      final plan = const ClassroomDiffEngine().diff(
        remote: [attachment('copy', md5: 'abc')],
        stored: const [],
        localDocumentsByMd5: const {'abc': 'manual-local-id'},
      );
      expect(plan.downloads, isEmpty);
      expect(plan.contentDuplicates.keys, ['copy']);
      expect(plan.contentDuplicates['copy']!.localMaterialId, 'manual-local-id');
      expect(plan.contentDuplicates['copy']!.attachment.remoteFileId, 'copy');
    });

    test('tombstones always win over remote presence and content hashes', () {
      final plan = const ClassroomDiffEngine().diff(
        remote: [attachment('deleted', md5: 'abc')],
        stored: const [
          StoredRemoteItem(
            remoteFileId: 'deleted',
            courseId: 'course-1',
            status: RemoteItemStatus.done,
            deletedByUser: true,
          ),
        ],
        localDocumentsByMd5: const {'abc': 'another-copy'},
      );
      expect(plan.tombstoned.single.remoteFileId, 'deleted');
      expect(plan.downloads, isEmpty);
      expect(plan.contentDuplicates, isEmpty);
    });
  });

  test(
    'retry uses exponential backoff only for retryable API failures',
    () async {
      final delays = <Duration>[];
      var calls = 0;
      final value =
          await const RetryPolicy(
            maxAttempts: 4,
            initialDelay: Duration(milliseconds: 10),
          ).run(() async {
            calls++;
            if (calls < 3) {
              throw const SyncHttpFailure('rate limited', statusCode: 429);
            }
            return 42;
          }, wait: (delay) async => delays.add(delay));
      expect(value, 42);
      expect(calls, 3);
      expect(delays, const [
        Duration(milliseconds: 10),
        Duration(milliseconds: 20),
      ]);

      calls = 0;
      await expectLater(
        const RetryPolicy().run(() async {
          calls++;
          throw const SyncHttpFailure('bad request', statusCode: 400);
        }, wait: (_) async {}),
        throwsA(isA<SyncHttpFailure>()),
      );
      expect(calls, 1);
    },
  );

  test(
    'state machine rejects impossible jumps and permits the sync lifecycle',
    () {
      final state = ClassroomSyncStateMachine();
      expect(state.moveTo(ClassroomSyncPhase.syncing), isFalse);
      expect(state.moveTo(ClassroomSyncPhase.connecting), isTrue);
      expect(state.moveTo(ClassroomSyncPhase.enumerating), isTrue);
      expect(state.moveTo(ClassroomSyncPhase.awaitingConfirmation), isTrue);
      expect(state.moveTo(ClassroomSyncPhase.syncing), isTrue);
      expect(state.moveTo(ClassroomSyncPhase.partialFailure), isTrue);
      expect(state.moveTo(ClassroomSyncPhase.syncing), isTrue);
      expect(state.moveTo(ClassroomSyncPhase.upToDate), isTrue);
    },
  );

  test(
    'deleting and undoing a synced material writes and clears its tombstone',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'studli-classroom-test',
      );
      final store = LibraryStore(directory, factory: databaseFactoryFfi);
      await store.initialize();
      try {
        final subject = await store.saveSubject('Biology');
        final file = File('${directory.path}/tiny.pdf');
        await file.writeAsBytes('%PDF-1.4\n%%EOF'.codeUnits);
        final localId = await store.importFile(
          IncomingFile(
            path: file.path,
            name: 'tiny.pdf',
            size: await file.length(),
            type: 'pdf',
          ),
          subjectId: subject,
          title: 'Tiny',
        );
        expect(localId, isNotNull);
        await store.db.insert('classroom_courses', {
          'courseId': 'course-1',
          'name': 'Biology',
          'subjectId': subject,
          'enabled': 1,
        });
        final remote = attachment('remote-1');
        await ClassroomSyncRepository(
          store,
        ).setItemStatus(remote, RemoteItemStatus.done, localDocId: localId);
        await store.deleteItem(localId!);
        expect(
          (await ClassroomSyncRepository(
            store,
          ).remoteItems('course-1')).single.deletedByUser,
          isTrue,
        );
        expect(await store.undoDelete(localId), isTrue);
        expect(
          (await ClassroomSyncRepository(
            store,
          ).remoteItems('course-1')).single.deletedByUser,
          isFalse,
        );
      } finally {
        await store.db.close();
        await directory.delete(recursive: true);
      }
    },
  );

  test(
    'ClassroomSyncRepository persists and retrieves teacherName and courseState',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'studli-classroom-teacher-test',
      );
      final store = LibraryStore(directory, factory: databaseFactoryFfi);
      await store.initialize();
      try {
        final repo = ClassroomSyncRepository(store);
        await repo.rememberCourses([
          const ClassroomCourse(
            id: 'c-active',
            name: 'Linear Algebra',
            section: 'Sec 01',
            teacherName: 'Waqas Ameer',
            courseState: 'ACTIVE',
          ),
          const ClassroomCourse(
            id: 'c-archived',
            name: 'Old Chemistry',
            section: 'Fall 2024',
            teacherName: 'Dr. Sarah Smith',
            courseState: 'ARCHIVED',
          ),
        ]);

        final courses = await repo.courses();
        expect(courses.length, 2);

        final active = courses.firstWhere((c) => c.course.id == 'c-active');
        expect(active.course.name, 'Linear Algebra');
        expect(active.course.teacherName, 'Waqas Ameer');
        expect(active.course.section, 'Sec 01');
        expect(active.course.courseState, 'ACTIVE');

        final archived = courses.firstWhere((c) => c.course.id == 'c-archived');
        expect(archived.course.name, 'Old Chemistry');
        expect(archived.course.teacherName, 'Dr. Sarah Smith');
        expect(archived.course.courseState, 'ARCHIVED');
      } finally {
        await store.db.close();
        await directory.delete(recursive: true);
      }
    },
  );
  test(
    'a file already in the library is found by its stored hash and can be copied into the course subject',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'studli-classroom-hash-test',
      );
      final store = LibraryStore(directory, factory: databaseFactoryFfi);
      await store.initialize();
      try {
        final home = await store.saveSubject('Biology');
        final course = await store.saveSubject('Advanced molecular biology');
        final file = File('${directory.path}/tiny.pdf');
        await file.writeAsBytes('%PDF-1.4\n%%EOF'.codeUnits);
        final localId = await store.importFile(
          IncomingFile(
            path: file.path,
            name: 'tiny.pdf',
            size: await file.length(),
            type: 'pdf',
          ),
          subjectId: home,
          title: 'Tiny',
        );
        expect(localId, isNotNull);
        final repository = ClassroomSyncRepository(store);

        // The stored hash answers the preview without reading the disk (CS3).
        final digest = (await store.db.query(
          'materials',
          columns: ['md5'],
          where: 'id=?',
          whereArgs: [localId],
        )).single['md5'] as String;
        expect(digest, isNotEmpty);
        expect(
          await repository.localDocumentsByMd5([
            Md5Candidate(digest, await file.length()),
          ]),
          {digest: localId},
        );

        // The course subject gets its own copy of the file (CS1).
        final copyId = await store.copyMaterial(localId!, course);
        final copy = await store.item(copyId);
        expect(copy!.subjectId, course);
        expect(copy.fileId, isNot(localId == copyId ? copy.fileId : null));
        expect(
          (await store.materials(subjectId: course)).map((m) => m.id),
          contains(copyId),
        );
        final original = await store.item(localId);
        expect(original!.subjectId, home);
      } finally {
        await store.db.close();
        await directory.delete(recursive: true);
      }
    },
  );

  test(
    'a failed connect leaves the page ready to try again, and an expired token asks to reconnect',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'studli-classroom-phase-test',
      );
      final store = LibraryStore(directory, factory: databaseFactoryFfi);
      await store.initialize();
      try {
        final plain = ClassroomSyncController(
          store,
          session: _FailingSession(const FormatException('no connection')),
        );
        await plain.connect();
        expect(plain.phase, ClassroomSyncPhase.notConnected);
        expect(plain.error, isNotNull);

        final expired = ClassroomSyncController(
          store,
          session: _FailingSession(
            const SyncHttpFailure('invalid_grant', statusCode: 401),
          ),
        );
        await expired.connect();
        expect(expired.phase, ClassroomSyncPhase.needsReconnect);
      } finally {
        await store.db.close();
        await directory.delete(recursive: true);
      }
    },
  );
}
