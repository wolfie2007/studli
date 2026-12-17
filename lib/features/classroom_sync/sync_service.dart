import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:googleapis_auth/googleapis_auth.dart';
import 'package:googleapis/classroom/v1.dart' as classroom_api;
import 'package:path/path.dart' as p;

import '../../core/library_store.dart';
import '../../core/models.dart';
import '../../core/platform_bridge.dart';
import '../../core/storage_retention.dart';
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
  bool _syncing = false;
  final Set<Future<Object?>> _active = {};
  Future<void>? _closing;
  String? _leaseOwner;
  String? _leaseCourse;
  SyncProgress _lastProgress = const SyncProgress(
    ClassroomSyncPhase.notConnected,
  );

  DateTime? _backgroundDeadline;
  Timer? _budgetTimer;
  bool _budgetExpired = false;
  int backgroundBatchSize = 3;
  Map<String, Object?>? _backgroundState;
  bool get backgroundYielded => _budgetExpired;

  void enableBackground({required Duration budget, int batchSize = 3}) {
    if (batchSize < 1 || budget <= Duration.zero) {
      throw ArgumentError('Background budget and batch size must be positive.');
    }
    backgroundBatchSize = batchSize;
    if (classroom is GoogleClassroomGateway) {
      (classroom as GoogleClassroomGateway).fetchTeacherNames = false;
    }
    _backgroundDeadline = DateTime.now().add(budget);
    _budgetTimer = Timer(budget, () {
      _budgetExpired = true;
      cancel();
    });
  }

  bool _shouldYield() =>
      _budgetExpired ||
      (_backgroundDeadline != null &&
          !DateTime.now().isBefore(_backgroundDeadline!));

  Future<List<RemoteAttachment>> _backgroundInventory(String courseId) async {
    final state = await repository.backgroundCheckpoint(courseId);
    _backgroundState = state;
    final enumeration = Map<String, Object?>.from(
      state['enumeration'] as Map? ?? {},
    );
    final basic = classroom is ResumableClassroomGateway
        ? await (classroom as ResumableClassroomGateway).resumeAttachments(
            courseId,
            checkpoint: enumeration,
            shouldYield: _shouldYield,
            save: (page) async {
              state['enumeration'] = page;
              await repository.saveBackgroundCheckpoint(courseId, state);
            },
          )
        : await retryPolicy.run(
            () => classroom.listAttachments(courseId),
            canceled: () => _canceled,
          );
    // Persist complete enumeration before any hydration or imports. A stopped
    // worker resumes its page and batch instead of starting at the first file.
    state['enumeration'] = {
      'phase': 4,
      'items': basic.map((item) => item.toMap()).toList(),
    };
    await repository.saveBackgroundCheckpoint(courseId, state);
    return basic;
  }

  Future<void> _finishBackgroundBatch(String courseId, int count) async {
    final state = _backgroundState;
    if (state == null) return;
    final offset = (state['offset'] as num?)?.toInt() ?? 0;
    final total = (state['enumeration'] as Map)['items'] as List;
    if (offset + count >=
        total.map((value) => (value as Map)['remoteFileId']).toSet().length) {
      await repository.clearBackgroundCheckpoint(courseId);
    } else {
      state['offset'] = offset + count;
      state.remove('metadata');
      state.remove('ready');
      await repository.saveBackgroundCheckpoint(courseId, state);
    }
  }

  Future<T> _track<T>(Future<T> Function() action) {
    if (_canceled) return Future.error(const SyncCanceled());
    final future = Future<T>.sync(action);
    _active.add(future);
    return future.whenComplete(() => _active.remove(future));
  }

  Future<void> _checkActive() async {
    _checkCanceled();
    await repository.assertAccount();
    if (_leaseOwner != null) {
      await repository.checkLease(_leaseCourse!, _leaseOwner!);
    }
    _checkCanceled();
  }

  void _emit(SyncProgress value) {
    _lastProgress = value;
    if (!_canceled && !_progress.isClosed) {
      _progress.add(
        SyncProgress(
          value.phase,
          completed: value.completed,
          total: value.total,
          failed: value.failed,
          currentTitle: value.currentTitle,
          courseId: value.courseId ?? _leaseCourse,
          skipped: value.skipped,
          bytes: value.bytes,
          saved: value.saved,
        ),
      );
    }
  }

  final _progress = StreamController<SyncProgress>.broadcast();

  ClassroomSyncService({
    required this.store,
    required this.classroom,
    required this.drive,
    ClassroomSyncRepository? repository,
    this.retryPolicy = const RetryPolicy(),
  }) : repository = repository ?? ClassroomSyncRepository(store) {
    if (drive is GoogleDriveGateway) {
      (drive as GoogleDriveGateway).validateConversion = _checkActive;
      (drive as GoogleDriveGateway).onProgress = (item, bytes) => _emit(
        SyncProgress(
          ClassroomSyncPhase.syncing,
          completed: _lastProgress.completed,
          total: _lastProgress.total,
          failed: _lastProgress.failed,
          currentTitle: item.title,
          bytes: bytes,
          courseId: item.courseId,
        ),
      );
    }
  }

  factory ClassroomSyncService.google(
    LibraryStore store,
    AuthClient client, {
    Future<AuthClient> Function()? authorizeConversion,
  }) => ClassroomSyncService(
    store: store,
    classroom: GoogleClassroomGateway(classroom_api.ClassroomApi(client)),
    drive: GoogleDriveGateway(client, authorizeConversion: authorizeConversion),
  );

  Stream<SyncProgress> get progress => _progress.stream;
  void cancel() {
    _canceled = true;
    if (drive is CancelableDriveGateway) {
      (drive as CancelableDriveGateway).cancel();
    }
  }

  void _checkCanceled() {
    if (_canceled) throw const SyncCanceled();
  }

  Future<List<ClassroomCourse>> listCourses() => _track(() async {
    if (_backgroundDeadline != null && classroom is GoogleClassroomGateway) {
      final gateway = classroom as GoogleClassroomGateway;
      gateway.courseCheckpoint = await repository.backgroundCheckpoint(
        '_courses',
      );
      gateway.saveCoursePage = (state) =>
          repository.saveBackgroundCheckpoint('_courses', state);
      gateway.shouldYieldCourses = _shouldYield;
    }
    final courses = await retryPolicy.run(
      classroom.listActiveStudentCourses,
      canceled: () => _canceled,
    );
    if (_backgroundDeadline != null) {
      await repository.clearBackgroundCheckpoint('_courses');
    }
    return courses;
  });

  Future<SyncPlan> previewCourse(String courseId) => _track(() async {
    final owner = await repository.acquireLease(courseId);
    _leaseOwner = repository.leaseOwner = owner;
    _leaseCourse = repository.leaseCourse = courseId;
    final timer = Timer.periodic(const Duration(minutes: 1), (_) {
      repository.renewLease(courseId, owner).catchError((Object _) {
        cancel();
      });
    });
    try {
      final plan = await _previewCourse(courseId);
      await repository.savePlan(courseId, plan);
      for (final failure in plan.hydrationFailures) {
        await repository.recordHydrationFailure(failure);
      }
      await repository.setCourseState(
        courseId,
        plan.hydrationFailures.isEmpty ? 'checked' : 'partialFailure',
      );
      return plan;
    } finally {
      timer.cancel();
      _leaseOwner = repository.leaseOwner = null;
      _leaseCourse = repository.leaseCourse = null;
      await repository.releaseLease(courseId, owner);
    }
  });

  Future<SyncPlan> _previewCourse(String courseId) async {
    _checkCanceled();
    _emit(const SyncProgress(ClassroomSyncPhase.enumerating));
    final basic = _backgroundDeadline == null
        ? await retryPolicy.run(
            () => classroom.listAttachments(courseId),
            canceled: () => _canceled,
          )
        : await _backgroundInventory(courseId);
    final hydrated = <RemoteAttachment>[];
    final hydrationFailures = <HydrationFailure>[];
    final metadata = <String, RemoteAttachment>{
      for (final entry in Map<String, Object?>.from(
        _backgroundState?['allMetadata'] as Map? ?? {},
      ).entries)
        entry.key: RemoteAttachment.fromMap(
          Map<String, Object?>.from(entry.value as Map),
        ),
    };
    final unique = {for (final item in basic) item.remoteFileId: item};
    final candidates = unique.values
        .skip((_backgroundState?['offset'] as num?)?.toInt() ?? 0)
        .take(_backgroundDeadline == null ? unique.length : backgroundBatchSize)
        .toList();
    final cached = Map<String, Object?>.from(
      _backgroundState?['metadata'] as Map? ?? {},
    );
    await _pool(candidates, 3, (item) async {
      _checkCanceled();
      try {
        final value = cached[item.remoteFileId] != null
            ? RemoteAttachment.fromMap(
                Map<String, Object?>.from(cached[item.remoteFileId] as Map),
              )
            : item.isFile
            ? await retryPolicy.run(
                () => drive.hydrate(item),
                canceled: () => _canceled,
              )
            : item;
        metadata[item.remoteFileId] = value;
        hydrated.add(value);
        if (_backgroundState != null) {
          cached[item.remoteFileId] = value.toMap();
          _backgroundState!['metadata'] = cached;
          _backgroundState!['allMetadata'] = {
            for (final entry in metadata.entries)
              entry.key: entry.value.toMap(),
          };
          await repository.saveBackgroundCheckpoint(
            courseId,
            _backgroundState!,
          );
        }
      } on SyncCanceled {
        rethrow;
      } catch (error) {
        if (isAuthFailure(error)) {
          cancel();
          rethrow;
        }
        hydrationFailures.add(HydrationFailure(item, error));
      }
    });
    await _checkActive();
    final inventory = basic.map((item) {
      final value = metadata[item.remoteFileId];
      return value == null
          ? item
          : item.withMetadata(
              title: value.title,
              mimeType: value.mimeType,
              modifiedTime: value.modifiedTime,
              md5Checksum: value.md5Checksum,
              size: value.size,
              downloadable: value.downloadable,
            );
    }).toList();
    if (_backgroundState != null) {
      _backgroundState!['ready'] = true;
      await repository.saveBackgroundCheckpoint(courseId, _backgroundState!);
    }
    await repository.rememberInventory(courseId, inventory);
    final stored = await repository.remoteItems(courseId);
    final localHashes = await repository.localDocumentsByMd5(
      hydrated
          .where((item) => !item.exportsPdf && item.md5Checksum != null)
          .map((item) => Md5Candidate(item.md5Checksum!, item.size)),
    );
    final diff = const ClassroomDiffEngine().diff(
      remote: hydrated,
      stored: stored,
      localDocumentsByMd5: localHashes,
    );
    final plan = SyncPlan(
      inventory: inventory,
      downloads: diff.downloads,
      unsupported: diff.unsupported,
      unavailable: diff.unavailable,
      tombstoned: diff.tombstoned,
      alreadyKnown: diff.alreadyKnown,
      contentDuplicates: diff.contentDuplicates,
      changedSnapshots: diff.changedSnapshots,
      hydrationFailures: hydrationFailures,
    );
    _checkCanceled();
    _emit(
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
    Set<String>? onlyIds,
    bool requestLatest = false,
    bool restore = false,
  }) => _track(() async {
    if (_syncing) {
      throw const SyncUnavailable('A sync operation is already running.');
    }
    _syncing = true;
    try {
      return await _leasedSync(
        course,
        plan: plan,
        confirmFirstSync: confirmFirstSync,
        onlyIds: onlyIds,
        requestLatest: requestLatest,
        restore: restore,
      );
    } finally {
      _syncing = false;
    }
  });

  Future<SyncProgress> _leasedSync(
    LinkedClassroomCourse course, {
    required bool confirmFirstSync,
    SyncPlan? plan,
    Set<String>? onlyIds,
    bool requestLatest = false,
    bool restore = false,
  }) async {
    final owner = await repository.acquireLease(course.course.id);
    _leaseOwner = owner;
    _leaseCourse = course.course.id;
    repository.leaseOwner = owner;
    repository.leaseCourse = course.course.id;
    final heartbeat = Timer.periodic(const Duration(minutes: 1), (_) {
      repository.renewLease(course.course.id, owner).catchError((Object _) {
        cancel();
      });
    });
    try {
      // Never trust a preview made before another worker or remapping committed.
      final latest = (await repository.courses())
          .where((value) => value.course.id == course.course.id)
          .firstOrNull;
      if (latest == null) throw const SyncCanceled();
      if (requestLatest && onlyIds != null) {
        for (final id in onlyIds) {
          await repository.requestFile(course.course.id, id, restore: restore);
        }
      }
      final fresh = await _previewCourse(course.course.id);
      if (plan != null && plan.fingerprint != fresh.fingerprint) {
        throw const SyncUnavailable(
          'The files changed since your review. Review the updated list before saving.',
        );
      }
      final result = await _syncCourse(
        latest,
        plan: fresh,
        confirmFirstSync: confirmFirstSync,
        onlyIds: onlyIds,
      );
      if (_backgroundDeadline != null &&
          result.phase != ClassroomSyncPhase.storageLow) {
        await _finishBackgroundBatch(course.course.id, backgroundBatchSize);
      }
      return result;
    } on SyncCanceled {
      // Once metadata is complete, a very slow file must not monopolise the
      // first batch on every run. Pending files are retried next inventory cycle.
      if (_budgetExpired && _backgroundState?['ready'] == true) {
        await _finishBackgroundBatch(course.course.id, backgroundBatchSize);
      }
      try {
        await repository.setCourseState(
          course.course.id,
          'partialFailure',
          error: 'Sync paused before finishing. Try syncing again.',
        );
      } on SyncCanceled {
        /* Reset/disconnect owns the newer course state. */
      }
      rethrow;
    } catch (error) {
      await repository.setCourseState(
        course.course.id,
        'partialFailure',
        error: classroomError(error),
      );
      rethrow;
    } finally {
      heartbeat.cancel();
      _leaseOwner = null;
      _leaseCourse = null;
      repository.leaseOwner = null;
      repository.leaseCourse = null;
      await repository.releaseLease(course.course.id, owner);
    }
  }

  Future<SyncProgress> _syncCourse(
    LinkedClassroomCourse course, {
    SyncPlan? plan,
    bool confirmFirstSync = false,
    Set<String>? onlyIds,
  }) async {
    if (!course.enabled || course.subjectId == null) {
      throw const FormatException(
        'Map this Classroom course to a subject first.',
      );
    }
    await _checkActive();
    plan ??= await _previewCourse(course.course.id);
    if (onlyIds != null) {
      plan = SyncPlan(
        inventory: plan.inventory,
        downloads: plan.downloads
            .where((i) => onlyIds.contains(i.remoteFileId))
            .toList(),
        contentDuplicates: Map.fromEntries(
          plan.contentDuplicates.entries.where((e) => onlyIds.contains(e.key)),
        ),
        changedSnapshots: plan.changedSnapshots,
        hydrationFailures: plan.hydrationFailures
            .where((f) => onlyIds.contains(f.attachment.remoteFileId))
            .toList(),
        alreadyKnown: plan.alreadyKnown,
        unsupported: plan.unsupported,
        unavailable: plan.unavailable,
      );
    }
    final free = await PlatformBridge.freeSpace(store.root.path);
    final snapshots = await repository.details(courseId: course.course.id);
    var copyBytes = 0;
    for (final row in snapshots) {
      if (row['deletedByUser'] == 1 || row['localDocId'] == null) continue;
      final original = await store.item(row['localDocId'] as String);
      if (original != null && original.subjectId != course.subjectId) {
        copyBytes += original.size;
      }
    }
    for (final duplicate in plan.contentDuplicates.values) {
      final material = await store.item(duplicate.localMaterialId);
      if (material != null && material.subjectId != course.subjectId) {
        copyBytes += material.size;
      }
    }
    // Three in-flight files may coexist with their verified library copies.
    final reserve =
        plan.knownBytes * 2 +
        plan.unknownSizeCount * 40 * 1024 * 1024 +
        copyBytes +
        25 * 1024 * 1024;
    if (free > 0 && free < reserve) {
      await repository.setCourseState(
        course.course.id,
        'storageLow',
        error:
            'Not enough space. Allow at least ${((reserve - free) / (1024 * 1024)).ceil()} MB more for files and temporary copies.',
      );
      final result = SyncProgress(
        ClassroomSyncPhase.storageLow,
        total: plan.fileCount,
      );
      _emit(result);
      return result;
    }
    // Repair interrupted remaps before planning. Existing versions/annotations
    // remain in their original subject; target copies are reused by hash.
    for (final row in snapshots) {
      if (row['deletedByUser'] == 1 || row['localDocId'] == null) continue;
      await _checkActive();
      final original = await store.item(row['localDocId'] as String);
      if (original == null) continue;
      if (original.fileId != null &&
          !await store.fileFor(original.fileId!).exists()) {
        continue;
      }
      final target = await _ensureInSubject(original.id, course.subjectId!);
      await repository.relinkSnapshot(
        course.course.id,
        row['remoteFileId'] as String,
        target,
        _leaseOwner!,
      );
    }
    await _checkActive();
    await repository.savePlan(course.course.id, plan);
    for (final failure in plan.hydrationFailures) {
      await _checkActive();
      await repository.recordHydrationFailure(failure);
    }
    for (final duplicate in plan.contentDuplicates.values) {
      await _checkActive();
      await repository.saveDuplicate(duplicate.attachment, duplicate);
    }
    if (!course.firstSyncConfirmed && !confirmFirstSync) {
      return SyncProgress(
        ClassroomSyncPhase.awaitingConfirmation,
        total: plan.fileCount,
      );
    }
    if (!course.firstSyncConfirmed) {
      await repository.confirmFirstSync(course.course.id);
    }
    await repository.setCourseState(course.course.id, 'syncing');
    var completed = 0;
    var saved = 0;
    var failures = plan.hydrationFailures.length + plan.unavailable.length;
    _emit(SyncProgress(ClassroomSyncPhase.syncing, total: plan.fileCount));
    await _pool(plan.downloads, 3, (item) async {
      await _checkActive();
      await repository.setItemStatus(item, RemoteItemStatus.downloading);
      _emit(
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
        saved++;
      } on SyncCanceled {
        if (_leaseOwner != null) {
          try {
            await _checkActive();
            await repository.setItemStatus(item, RemoteItemStatus.pending);
          } on SyncCanceled {
            /* Invalidated job must not write. */
          }
        }
        rethrow;
      } catch (error) {
        if (isAuthFailure(error)) {
          cancel();
          rethrow;
        }
        failures++;
        // Drive's own reason is turned into a sentence the student can act
        // on: a blocked download, an oversized export and a missing file are
        // three different problems with three different answers (CS4).
        final kind = classifyDriveFailure(error);
        final permanent =
            error is SyncFileTooLarge ||
            error is OfficeConversionConsentRequired ||
            kind == DriveFailureKind.exportTooLarge ||
            kind == DriveFailureKind.adminBlocked ||
            kind == DriveFailureKind.noPermission ||
            kind == DriveFailureKind.missing;
        await repository.setItemStatus(
          item,
          permanent ? RemoteItemStatus.unavailable : RemoteItemStatus.failed,
          error: error is SyncHttpFailure
              ? driveFailureMessage(kind, title: item.title)
              : error is FormatException
              ? error.message
              : error is FileSystemException
              ? 'This device could not save the file. Check free storage and try again.'
              : error.toString(),
        );
      } finally {
        completed++;
        _emit(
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
      await _checkActive();
      try {
        await _linkDuplicate(duplicate, course.subjectId!);
        saved++;
        completed++;
      } on SyncCanceled {
        rethrow;
      } catch (error) {
        if (isAuthFailure(error)) {
          cancel();
          rethrow;
        }
        failures++;
        await repository.setItemStatus(
          duplicate.attachment,
          RemoteItemStatus.failed,
          error: error.toString(),
        );
      }
    }
    await _checkActive();
    final outcome = await repository.courseOutcomes(course.course.id);
    if (outcome.failures > failures) failures = outcome.failures;
    final phase = failures == 0 && outcome.updates == 0 && !outcome.pending
        ? ClassroomSyncPhase.upToDate
        : ClassroomSyncPhase.partialFailure;
    await repository.setCourseState(
      course.course.id,
      phase.name,
      error: outcome.updates == 0
          ? null
          : '${outcome.updates} files changed in Classroom. Downloaded snapshots and annotations are preserved.',
    );
    store.changed();
    final result = SyncProgress(
      phase,
      completed: completed,
      total: plan.fileCount,
      failed: failures,
      skipped: plan.unsupported.length + plan.tombstoned.length,
      saved: saved,
    );
    _emit(result);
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
    await _checkActive();
    final original = await store.item(duplicate.localMaterialId);
    if (original == null) {
      throw const FormatException(
        'The matching file is no longer in the library.',
      );
    }
    final localId = await _ensureInSubject(original.id, subjectId);
    await _checkActive();
    await repository.setItemStatus(
      duplicate.attachment,
      RemoteItemStatus.done,
      localDocId: localId,
    );
  }

  Future<String> _ensureInSubject(String localId, String subjectId) async {
    await _checkActive();
    return store.ensureMaterialInSubject(
      localId,
      subjectId,
      validateCommit: _checkActive,
    );
  }

  Future<void> _downloadAndImport(
    RemoteAttachment item,
    String subjectId,
  ) async {
    final folder = Directory(
      p.join(store.root.path, 'temporary', 'classroom-${uuid.v4()}'),
    );
    await store.lock.synchronized(() => StorageLease.ownJob(folder));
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
      if (length == 0 ||
          (!item.exportsPdf && item.size != null && length != item.size)) {
        throw const FormatException(
          'Downloaded file size did not match Google Drive.',
        );
      }
      if (!item.exportsPdf && item.md5Checksum != null) {
        final digest = (await md5.bind(part.openRead()).first).toString();
        if (digest != item.md5Checksum) {
          throw const FormatException(
            'Downloaded file checksum did not match Google Drive.',
          );
        }
      }
      await part.rename(ready.path);
      final sha = (await sha256.bind(ready.openRead()).first).toString();
      await _checkActive();
      final free = await PlatformBridge.freeSpace(store.root.path);
      if (free > 0 && free < length + 25 * 1024 * 1024) {
        throw const FormatException(
          'Not enough space to save this file and its temporary copy. Free space and try again.',
        );
      }
      final prior = (await repository.details(
        courseId: item.courseId,
      )).where((r) => r['remoteFileId'] == item.remoteFileId).firstOrNull;
      final old = prior?['localDocId'] == null
          ? null
          : await store.item(prior!['localDocId'] as String);
      final repairId =
          old?.fileId != null &&
              old!.hash == sha &&
              !await store.fileFor(old.fileId!).exists()
          ? old.id
          : null;
      var localId = await store.importFile(
        IncomingFile(
          path: ready.path,
          name: item.filename,
          size: length,
          type: item.localType,
        ),
        subjectId: subjectId,
        title: limited(item.title, 80),
        validateCommit: _checkActive,
        relinkId: repairId,
        keepDuplicate: repairId != null,
        details: 'From Google Classroom · ${item.sourceKind}',
      );
      var isNew = repairId == null;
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
        localId = await _ensureInSubject(existing['id'] as String, subjectId);
        isNew = false;
      }
      localId = await _ensureInSubject(localId, subjectId);
      await _checkActive();
      await repository.setItemStatus(
        item,
        RemoteItemStatus.done,
        localDocId: localId,
        isNew: isNew,
      );
    } finally {
      if (await part.exists()) await part.delete();
      if (await ready.exists()) await ready.delete();
      final owner = File(p.join(folder.path, 'owner.json'));
      if (await owner.exists()) await owner.delete();
      if (await folder.exists()) await folder.delete();
    }
  }

  Future<void> close() => _closing ??= _close();

  Future<void> _close() async {
    cancel();
    while (_active.isNotEmpty) {
      await Future.wait(
        _active.map(
          (future) =>
              future.then<void>((_) {}, onError: (Object _, StackTrace _) {}),
        ),
      );
    }
    _budgetTimer?.cancel();
    if (drive is GoogleDriveGateway) {
      await (drive as GoogleDriveGateway).close();
    }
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
