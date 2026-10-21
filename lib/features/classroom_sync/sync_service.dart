import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:googleapis_auth/googleapis_auth.dart';
import 'package:googleapis/classroom/v1.dart' as classroom_api;
import 'package:path/path.dart' as p;

import '../../core/library_store.dart';
import '../../core/models.dart';
import '../../core/platform_bridge.dart';
import 'classroom_models.dart';
import 'drive_failures.dart';
import 'google_classroom_clients.dart';
import 'sync_engine.dart';
import 'sync_repository.dart';

class ClassroomSyncService {
  final LibraryStore store;
  final ClassroomGateway classroom;
  final DriveGateway drive;
  final ClassroomSyncRepository repository;
  final RetryPolicy retryPolicy;
  bool _canceled = false;
  final _progress = StreamController<SyncProgress>.broadcast();

  ClassroomSyncService({
    required this.store,
    required this.classroom,
    required this.drive,
    ClassroomSyncRepository? repository,
    this.retryPolicy = const RetryPolicy(),
  }) : repository = repository ?? ClassroomSyncRepository(store);

  factory ClassroomSyncService.google(LibraryStore store, AuthClient client) =>
      ClassroomSyncService(
        store: store,
        classroom: GoogleClassroomGateway(classroom_api.ClassroomApi(client)),
        drive: GoogleDriveGateway(client),
      );

  Stream<SyncProgress> get progress => _progress.stream;
  void cancel() => _canceled = true;
  void _checkCanceled() {
    if (_canceled) throw const SyncCanceled();
  }

  Future<List<ClassroomCourse>> listCourses() => retryPolicy.run(
    classroom.listActiveStudentCourses,
    canceled: () => _canceled,
  );

  Future<SyncPlan> previewCourse(String courseId) async {
    _checkCanceled();
    _progress.add(const SyncProgress(ClassroomSyncPhase.enumerating));
    final basic = await retryPolicy.run(
      () => classroom.listAttachments(courseId),
      canceled: () => _canceled,
    );
    final hydrated = <RemoteAttachment>[];
    await _pool(basic, 3, (item) async {
      _checkCanceled();
      try {
        hydrated.add(
          await retryPolicy.run(
            () => drive.hydrate(item),
            canceled: () => _canceled,
          ),
        );
      } catch (_) {
        hydrated.add(
          RemoteAttachment(
            remoteFileId: item.remoteFileId,
            courseId: item.courseId,
            sourceItemId: item.sourceItemId,
            sourceKind: item.sourceKind,
            title: item.title,
            mimeType: item.mimeType,
            modifiedTime: item.modifiedTime,
            downloadable: false,
          ),
        );
      }
    });
    final stored = await repository.remoteItems(courseId);
    final localHashes = await repository.localDocumentsByMd5(
      hydrated
          .where((item) => item.md5Checksum != null)
          .map((item) => Md5Candidate(item.md5Checksum!, item.size)),
    );
    final plan = const ClassroomDiffEngine().diff(
      remote: hydrated,
      stored: stored,
      localDocumentsByMd5: localHashes,
    );
    await repository.savePlan(courseId, plan);
    // A duplicate is not finished yet: the course subject still needs its
    // own copy of the file, so the row waits for the sync (CS1).
    for (final duplicate in plan.contentDuplicates.values) {
      await repository.saveDuplicate(duplicate.attachment, duplicate);
    }
    _progress.add(
      SyncProgress(
        ClassroomSyncPhase.awaitingConfirmation,
        total: plan.fileCount,
      ),
    );
    return plan;
  }

  Future<SyncProgress> syncCourse(
    LinkedClassroomCourse course, {
    SyncPlan? plan,
    bool confirmFirstSync = false,
  }) async {
    if (!course.enabled || course.subjectId == null) {
      throw const FormatException(
        'Map this Classroom course to a subject first.',
      );
    }
    plan ??= await previewCourse(course.course.id);
    if (!course.firstSyncConfirmed && !confirmFirstSync) {
      return SyncProgress(
        ClassroomSyncPhase.awaitingConfirmation,
        total: plan.fileCount,
      );
    }
    if (!course.firstSyncConfirmed) {
      await repository.confirmFirstSync(course.course.id);
    }
    final reserve =
        plan.knownBytes +
        plan.unknownSizeCount * 20 * 1024 * 1024 +
        25 * 1024 * 1024;
    final free = await PlatformBridge.freeSpace(store.root.path);
    if (free > 0 && free < reserve) {
      await repository.setCourseState(
        course.course.id,
        'storageLow',
        error: 'Free more storage before syncing.',
      );
      return SyncProgress(ClassroomSyncPhase.storageLow, total: plan.fileCount);
    }

    await repository.setCourseState(course.course.id, 'syncing');
    var completed = 0;
    var failures = 0;
    _progress.add(
      SyncProgress(ClassroomSyncPhase.syncing, total: plan.fileCount),
    );
    await _pool(plan.downloads, 3, (item) async {
      _checkCanceled();
      await repository.setItemStatus(item, RemoteItemStatus.downloading);
      _progress.add(
        SyncProgress(
          ClassroomSyncPhase.syncing,
          completed: completed,
          total: plan!.fileCount,
          failed: failures,
          currentTitle: item.title,
        ),
      );
      try {
        await _downloadAndImport(item, course.subjectId!);
      } on SyncCanceled {
        await repository.setItemStatus(item, RemoteItemStatus.pending);
        rethrow;
      } catch (error) {
        failures++;
        // Drive's own reason is turned into a sentence the student can act
        // on: a blocked download, an oversized export and a missing file are
        // three different problems with three different answers (CS4).
        final kind = classifyDriveFailure(error);
        final permanent =
            kind == DriveFailureKind.exportTooLarge ||
            kind == DriveFailureKind.adminBlocked ||
            kind == DriveFailureKind.noPermission ||
            kind == DriveFailureKind.missing;
        await repository.setItemStatus(
          item,
          permanent ? RemoteItemStatus.unavailable : RemoteItemStatus.failed,
          error: driveFailureMessage(kind, title: item.title),
        );
      } finally {
        completed++;
        _progress.add(
          SyncProgress(
            ClassroomSyncPhase.syncing,
            completed: completed,
            total: plan!.fileCount,
            failed: failures,
          ),
        );
      }
    });
    // A file that is already in the library still has to reach the course
    // subject before the sync can honestly say it is done (CS1).
    for (final duplicate in plan.contentDuplicates.values) {
      try {
        await _linkDuplicate(duplicate, course.subjectId!);
        completed++;
      } catch (error) {
        failures++;
        await repository.setItemStatus(
          duplicate.attachment,
          RemoteItemStatus.failed,
          error: error.toString(),
        );
      }
    }
    final phase = failures == 0
        ? ClassroomSyncPhase.upToDate
        : ClassroomSyncPhase.partialFailure;
    await repository.setCourseState(course.course.id, phase.name);
    store.changed();
    final result = SyncProgress(
      phase,
      completed: completed,
      total: plan.fileCount,
      failed: failures,
    );
    _progress.add(result);
    return result;
  }

  /// Puts a file that is already in the library into the course subject.
  ///
  /// The bytes exist, but a sync that reports "done" while the course subject
  /// is empty leaves the student hunting for a file that was never there
  /// (CS1).
  Future<void> _linkDuplicate(
    ContentDuplicate duplicate,
    String subjectId,
  ) async {
    final original = await store.item(duplicate.localMaterialId);
    if (original == null) {
      throw const FormatException(
        'The matching file is no longer in the library.',
      );
    }
    final localId = original.subjectId == subjectId
        ? original.id
        : await store.copyMaterial(original.id, subjectId);
    await repository.setItemStatus(
      duplicate.attachment,
      RemoteItemStatus.done,
      localDocId: localId,
    );
  }

  Future<void> _downloadAndImport(
    RemoteAttachment item,
    String subjectId,
  ) async {
    final folder = Directory(p.join(store.root.path, 'temporary', 'classroom'));
    await folder.create(recursive: true);
    final part = File(
      p.join(
        folder.path,
        '${item.remoteFileId}-${DateTime.now().microsecondsSinceEpoch}.part',
      ),
    );
    final ready = File('${part.path}.ready');
    try {
      await retryPolicy.run(
        () => drive.download(item, part.path),
        canceled: () => _canceled,
      );
      _checkCanceled();
      final length = await part.length();
      if (length == 0 || (item.size != null && length != item.size)) {
        throw const FormatException(
          'Downloaded file size did not match Google Drive.',
        );
      }
      if (item.md5Checksum != null) {
        final digest = (await md5.bind(part.openRead()).first).toString();
        if (digest != item.md5Checksum) {
          throw const FormatException(
            'Downloaded file checksum did not match Google Drive.',
          );
        }
      }
      await part.rename(ready.path);
      final sha = (await sha256.bind(ready.openRead()).first).toString();
      var localId = await store.importFile(
        IncomingFile(
          path: ready.path,
          name: item.filename,
          size: length,
          type: item.localType,
        ),
        subjectId: subjectId,
        title: limited(item.title, 80),
        details: 'From Google Classroom · ${item.sourceKind}',
      );
      var isNew = true;
      if (localId == null) {
        final rows = await store.db.query(
          'materials',
          columns: ['id', 'subjectId'],
          where: 'hash=? AND deletedUntil IS NULL',
          whereArgs: [sha],
          limit: 1,
        );
        if (rows.isEmpty) {
          throw const FormatException('The imported file could not be linked.');
        }
        final existing = rows.single;
        // The bytes are already in the library. The course subject still
        // needs its own copy, or the sync would report a file the student
        // cannot find there (CS1).
        localId = existing['subjectId'] == subjectId
            ? existing['id'] as String
            : await store.copyMaterial(existing['id'] as String, subjectId);
        isNew = false;
      }
      await repository.setItemStatus(
        item,
        RemoteItemStatus.done,
        localDocId: localId,
        isNew: isNew,
      );
    } finally {
      if (await part.exists()) await part.delete();
      if (await ready.exists()) await ready.delete();
    }
  }

  Future<void> close() async {
    await _progress.close();
  }
}

Future<void> _pool<T>(
  List<T> values,
  int concurrency,
  Future<void> Function(T value) action,
) async {
  var next = 0;
  Future<void> worker() async {
    while (true) {
      final index = next++;
      if (index >= values.length) return;
      await action(values[index]);
    }
  }

  await Future.wait(
    List.generate(
      concurrency.clamp(1, values.isEmpty ? 1 : values.length),
      (_) => worker(),
    ),
  );
}
