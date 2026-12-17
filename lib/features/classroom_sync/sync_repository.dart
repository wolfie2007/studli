import 'dart:async';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:sqflite/sqflite.dart';

import '../../core/library_store.dart';
import '../../core/settings_repository.dart';
import 'classroom_models.dart';
import 'drive_failures.dart';
import 'sync_engine.dart';

/// A worker's outcomes belong to the connection that started it. Native auth
/// may finish after a foreground disconnect/reconnect has replaced that owner.
class ClassroomConnectionSnapshot {
  final Map<String, Object?> _settings;
  ClassroomConnectionSnapshot._(Map<String, Object?> settings)
    : _settings = Map.unmodifiable(settings);

  static Future<ClassroomConnectionSnapshot> capture(LibraryStore store) =>
      store.lock.synchronized(
        () async => ClassroomConnectionSnapshot._(
          Map<String, Object?>.from(
            await store.value('settings') as Map? ?? {},
          ),
        ),
      );

  bool get connected => _settings['classroomConnected'] == true;
  String? get accountId => _settings['classroomAccountId'] as String?;
  String? get accountEmail => _settings['classroomAccountEmail'] as String?;

  Future<T> run<T>(LibraryStore store, FutureOr<T> Function() action) =>
      store.lock.synchronized(() async {
        final current = Map<String, Object?>.from(
          await store.value('settings') as Map? ?? {},
        );
        if ((current['classroomAccountEpoch'] ?? 0) !=
                (_settings['classroomAccountEpoch'] ?? 0) ||
            current['classroomAccountId'] != accountId ||
            current['classroomAccountEmail'] != accountEmail ||
            current['classroomConnected'] != _settings['classroomConnected']) {
          throw const SyncCanceled();
        }
        // Service/repository constructors must capture the checked durable
        // epoch, never an obsolete store cache or a replacement connection.
        store.settings = current;
        return await action();
      });

  Future<void> update(LibraryStore store, Map<String, Object?> patch) =>
      run(store, () async {
        store.settings = await SettingsRepository(store.db).update(patch);
      });
}

class ClassroomSyncRepository implements SyncLocalGateway {
  final LibraryStore store;
  ClassroomSyncRepository(this.store)
    : _accountEpoch = store.settings['classroomAccountEpoch'] as int? ?? 0;
  int _accountEpoch;
  Future<void> assertAccount() async {
    final settings = await store.value('settings') as Map? ?? {};
    if ((settings['classroomAccountEpoch'] as int? ?? 0) != _accountEpoch) {
      throw const SyncCanceled();
    }
  }

  Future<void> updateConnection(Map<String, Object?> patch) =>
      store.lock.synchronized(() async {
        await assertAccount();
        store.settings = await SettingsRepository(store.db).update(patch);
      });

  String _checkpointKey(String courseId) =>
      'classroomCheckpoint:$_accountEpoch:$courseId';

  String _metadataFailureKey(String courseId) =>
      'classroomMetadataFailures:$_accountEpoch:$courseId';

  Future<Map<String, bool>> _metadataFailures(
    DatabaseExecutor db,
    String courseId,
  ) async {
    final rows = await db.query(
      'meta',
      where: 'key=?',
      whereArgs: [_metadataFailureKey(courseId)],
    );
    return rows.isEmpty
        ? {}
        : Map<String, bool>.from(
            jsonDecode(rows.single['value'] as String) as Map,
          );
  }

  Future<void> _saveMetadataFailures(
    DatabaseExecutor db,
    String courseId,
    Map<String, bool> failures,
  ) async {
    if (failures.isEmpty) {
      await db.delete(
        'meta',
        where: 'key=?',
        whereArgs: [_metadataFailureKey(courseId)],
      );
    } else {
      await store.putValue(_metadataFailureKey(courseId), failures, db);
    }
  }

  Future<Map<String, Object?>> backgroundCheckpoint(String courseId) async =>
      Map<String, Object?>.from(
        await store.value(_checkpointKey(courseId)) as Map? ?? {},
      );

  Future<void> saveBackgroundCheckpoint(
    String courseId,
    Map<String, Object?> state,
  ) => store.lock.synchronized(() async {
    await assertAccount();
    await _assertLease(courseId);
    await store.putValue(_checkpointKey(courseId), state, store.db);
  });

  Future<void> clearBackgroundCheckpoint(String courseId) =>
      store.lock.synchronized(() async {
        await assertAccount();
        await store.db.delete(
          'meta',
          where: 'key=?',
          whereArgs: [_checkpointKey(courseId)],
        );
      });

  String? leaseOwner;
  String? leaseCourse;
  Future<void> _assertLease(String courseId) async {
    if (leaseCourse == courseId && leaseOwner != null) {
      await checkLease(courseId, leaseOwner!);
    }
  }

  Future<String> acquireLease(String courseId) =>
      store.lock.synchronized(() async {
        await assertAccount();
        final now = DateTime.now().millisecondsSinceEpoch;
        final owner = '$now-${identityHashCode(this)}';
        final rows = await store.db.query(
          'classroom_sync_leases',
          where: 'courseId=?',
          whereArgs: [courseId],
        );
        if (rows.isNotEmpty && (rows.single['expiresAt'] as int) > now) {
          throw const SyncUnavailable(
            'This course is already syncing. Try again shortly.',
          );
        }
        await store.db.insert('classroom_sync_leases', {
          'courseId': courseId,
          'owner': owner,
          'expiresAt': now + const Duration(minutes: 5).inMilliseconds,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
        return owner;
      });

  Future<void> checkLease(String courseId, String owner) async {
    await assertAccount();
    final rows = await store.db.query(
      'classroom_sync_leases',
      where: 'courseId=? AND owner=? AND expiresAt>?',
      whereArgs: [courseId, owner, DateTime.now().millisecondsSinceEpoch],
    );
    if (rows.isEmpty) throw const SyncCanceled();
  }

  Future<void> renewLease(String courseId, String owner) =>
      store.lock.synchronized(() async {
        await assertAccount();
        await checkLease(courseId, owner);
        await store.db.update(
          'classroom_sync_leases',
          {
            'expiresAt':
                DateTime.now().millisecondsSinceEpoch +
                const Duration(minutes: 5).inMilliseconds,
          },
          where: 'courseId=? AND owner=?',
          whereArgs: [courseId, owner],
        );
      });

  Future<void> releaseLease(String courseId, String owner) =>
      store.lock.synchronized(() async {
        await assertAccount();
        await store.db.delete(
          'classroom_sync_leases',
          where: 'courseId=? AND owner=?',
          whereArgs: [courseId, owner],
        );
      });

  Future<void> invalidateCourse(String courseId) =>
      store.lock.synchronized(() async {
        await assertAccount();
        await store.db.delete(
          'classroom_sync_leases',
          where: 'courseId=?',
          whereArgs: [courseId],
        );
      });

  Future<List<LinkedClassroomCourse>> courses() async {
    final rows = await store.db.query(
      'classroom_courses',
      orderBy: 'name COLLATE NOCASE',
    );
    return rows
        .map(
          (row) => LinkedClassroomCourse(
            course: ClassroomCourse(
              id: row['courseId'] as String,
              name: row['name'] as String,
              section: row['section'] as String? ?? '',
              teacherName: row['teacherName'] as String? ?? '',
              courseState: row['courseState'] as String? ?? 'ACTIVE',
            ),
            subjectId: row['subjectId'] as String?,
            enabled: row['enabled'] == 1,
            firstSyncConfirmed: row['firstSyncConfirmed'] == 1,
            lastSync: row['lastSync'] as int?,
            status: row['status'] as String? ?? 'upToDate',
            error: row['error'] as String?,
            autoSave: row['autoSave'] == 1,
            accountId: row['accountId'] as String?,
          ),
        )
        .toList();
  }

  Future<void> rememberCourses(List<ClassroomCourse> courses) =>
      store.lock.synchronized(() async {
        await assertAccount();
        final batch = store.db.batch();
        // Called only after all membership pages completed successfully.
        final ids = courses.map((course) => course.id).toList();
        batch.update(
          'classroom_courses',
          {'courseState': 'INACCESSIBLE', 'enabled': 0, 'autoSave': 0},
          where: ids.isEmpty
              ? null
              : 'courseId NOT IN (${List.filled(ids.length, '?').join(',')})',
          whereArgs: ids.isEmpty ? null : ids,
        );

        for (final course in courses) {
          batch.insert('classroom_courses', {
            'courseId': course.id,
            'name': course.name,
            'section': course.section,
            'teacherName': course.teacherName,
            'courseState': course.courseState,
          }, conflictAlgorithm: ConflictAlgorithm.ignore);
          batch.update(
            'classroom_courses',
            {
              'name': course.name,
              'section': course.section,
              if (course.teacherName.isNotEmpty)
                'teacherName': course.teacherName,
              'courseState': course.courseState,
            },
            where: 'courseId=?',
            whereArgs: [course.id],
          );
          if (course.courseState != 'ACTIVE') {
            batch.update(
              'classroom_courses',
              {'autoSave': 0},
              where: 'courseId=?',
              whereArgs: [course.id],
            );
          }
        }
        await batch.commit(noResult: true);
        store.changed();
      });

  Future<void> setCourseEnabled(
    ClassroomCourse course, {
    required bool enabled,
    String? subjectId,
    Map<String, String> relinks = const {},
    String? owner,
  }) => store.lock.synchronized(() async {
    await assertAccount();
    if (enabled && subjectId == null) {
      throw const FormatException('Choose a subject for this course.');
    }
    if (subjectId != null) await store.checkSubject(store.db, subjectId);
    if (owner != null) await checkLease(course.id, owner);
    await store.db.transaction((tx) async {
      await tx.insert('classroom_courses', {
        'courseId': course.id,
        'name': course.name,
        'section': course.section,
        'teacherName': course.teacherName,
        'courseState': course.courseState,
        'subjectId': subjectId,
        'enabled': enabled ? 1 : 0,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
      await tx.update(
        'classroom_courses',
        {
          'subjectId': subjectId,
          'enabled': enabled ? 1 : 0,
          if (enabled) 'accountId': store.settings['classroomAccountId'],
        },
        where: 'courseId=?',
        whereArgs: [course.id],
      );
      for (final link in relinks.entries) {
        await tx.update(
          'remote_items',
          {'localDocId': link.value},
          where: 'courseId=? AND remoteFileId=? AND deletedByUser=0',
          whereArgs: [course.id, link.key],
        );
      }
    });
    store.changed();
  });

  Future<void> setAutoSave(String courseId, bool value) =>
      store.lock.synchronized(() async {
        await assertAccount();
        final course = (await courses()).firstWhere(
          (c) => c.course.id == courseId,
        );
        if (value &&
            (!course.enabled ||
                course.subjectId == null ||
                !course.firstSyncConfirmed ||
                course.course.courseState != 'ACTIVE')) {
          throw const FormatException(
            'Save this active course once before enabling automatic saving.',
          );
        }
        await store.db.update(
          'classroom_courses',
          {'autoSave': value ? 1 : 0},
          where: 'courseId=?',
          whereArgs: [courseId],
        );
        store.changed();
      });

  /// Reconciliation only runs after all post pages completed successfully.
  Future<void> rememberInventory(
    String courseId,
    List<RemoteAttachment> inventory,
  ) => store.lock.synchronized(() async {
    await assertAccount();
    await _assertLease(courseId);
    await store.db.transaction((tx) async {
      final present = inventory.map((item) => item.remoteFileId).toSet();
      final failures = await _metadataFailures(tx, courseId);
      failures.removeWhere((id, _) => !present.contains(id));
      await _saveMetadataFailures(tx, courseId, failures);
      await tx.update(
        'remote_items',
        {'sourceMissing': 1},
        where: 'courseId=?',
        whereArgs: [courseId],
      );
      await tx.delete(
        'classroom_occurrences',
        where: 'courseId=?',
        whereArgs: [courseId],
      );
      for (final item in inventory) {
        await tx.insert('classroom_posts', {
          'courseId': courseId,
          'sourceItemId': item.sourceItemId,
          'sourceKind': item.sourceKind,
          'title': item.postTitle,
          'body': item.postBody,
          'sourceUrl': item.postUrl,
          'published': item.published,
          'dueDate': item.dueDate,
          'topic': item.topic,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
        await tx.insert('classroom_occurrences', {
          'courseId': courseId,
          'remoteFileId': item.remoteFileId,
          'sourceItemId': item.sourceItemId,
          'sourceKind': item.sourceKind,
          'title': item.title,
          'url': item.url,
          'kind': item.kind,
          'metadata': jsonEncode(item.toMap()),
        }, conflictAlgorithm: ConflictAlgorithm.replace);
        final rows = await tx.query(
          'remote_items',
          where: 'courseId=? AND remoteFileId=?',
          whereArgs: [courseId, item.remoteFileId],
        );
        if (rows.isEmpty) {
          await _upsertItem(
            tx,
            item,
            item.isFile
                ? RemoteItemStatus.pending
                : RemoteItemStatus.unsupported,
          );
        }
        await tx.update(
          'remote_items',
          {
            'remoteTitle': item.title,
            'latestMetadata': jsonEncode(item.toMap()),
            'checkedAt': DateTime.now().millisecondsSinceEpoch,
            'sourceMissing': 0,
          },
          where: 'courseId=? AND remoteFileId=?',
          whereArgs: [courseId, item.remoteFileId],
        );
      }
    });
    store.changed();
  });

  Future<void> acknowledgeVersion(String courseId, String remoteId) =>
      store.lock.synchronized(() async {
        await assertAccount();
        final item = await latestAttachment(courseId, remoteId);
        await store.db.update(
          'remote_items',
          {
            'acknowledgedVersion': item.versionKey,
            'error': null,
            'hasUpdate': 0,
          },
          where: 'courseId=? AND remoteFileId=?',
          whereArgs: [courseId, remoteId],
        );
        store.changed();
      });

  Future<RemoteAttachment> latestAttachment(
    String courseId,
    String remoteId,
  ) async {
    final row = (await store.db.query(
      'remote_items',
      where: 'courseId=? AND remoteFileId=?',
      whereArgs: [courseId, remoteId],
    )).single;
    return RemoteAttachment.fromMap(
      Map<String, Object?>.from(
        jsonDecode(row['latestMetadata'] as String) as Map,
      ),
    );
  }

  Future<void> requestFile(
    String courseId,
    String remoteId, {
    bool restore = false,
  }) async {
    final owns = leaseCourse == courseId && leaseOwner != null;
    final owner = owns ? leaseOwner! : await acquireLease(courseId);
    try {
      await store.lock.synchronized(() async {
        await assertAccount();
        await checkLease(courseId, owner);
        final rows = await store.db.query(
          'remote_items',
          where: 'courseId=? AND remoteFileId=?',
          whereArgs: [courseId, remoteId],
        );
        if (rows.isEmpty) {
          throw const FormatException('Check this course again first.');
        }
        final row = rows.single;
        if (row['deletedByUser'] == 1 && !restore) {
          throw const FormatException(
            'Restore this file from Files you removed first.',
          );
        }
        if (row['localDocId'] != null) {
          final old = await latestAttachment(courseId, remoteId);
          await store.db.insert('classroom_versions', {
            'id': '${courseId}_${remoteId}_${row['localDocId']}',
            'courseId': courseId,
            'remoteFileId': remoteId,
            'localDocId': row['localDocId'],
            'versionKey':
                row['md5Checksum'] ??
                row['modifiedTime']?.toString() ??
                'legacy:${row['localDocId']}',
            'savedAt': row['savedAt'] ?? DateTime.now().millisecondsSinceEpoch,
          }, conflictAlgorithm: ConflictAlgorithm.ignore);
          if (!old.isFile) {
            throw const FormatException(
              'This item can be opened at its source.',
            );
          }
        }
        await store.db.update(
          'remote_items',
          {
            'status': 'pending',
            'error': null,
            'acknowledgedVersion': null,
            if (restore) 'deletedByUser': 0,
          },
          where: 'courseId=? AND remoteFileId=?',
          whereArgs: [courseId, remoteId],
        );
        store.changed();
      });
    } finally {
      if (!owns) await releaseLease(courseId, owner);
    }
  }

  Future<void> relinkSnapshot(
    String courseId,
    String remoteId,
    String localId,
    String owner,
  ) => store.lock.synchronized(() async {
    await assertAccount();
    await checkLease(courseId, owner);
    await store.db.update(
      'remote_items',
      {'localDocId': localId},
      where: 'courseId=? AND remoteFileId=? AND deletedByUser=0',
      whereArgs: [courseId, remoteId],
    );
  });

  Future<void> confirmFirstSync(String courseId) =>
      store.lock.synchronized(() async {
        await assertAccount();
        await _assertLease(courseId);
        await store.db.update(
          'classroom_courses',
          {'firstSyncConfirmed': 1},
          where: 'courseId=?',
          whereArgs: [courseId],
        );
      });

  Future<void> setCourseState(
    String courseId,
    String status, {
    String? error,
  }) => store.lock.synchronized(() async {
    await assertAccount();
    await _assertLease(courseId);
    await store.db.update(
      'classroom_courses',
      {
        'status': status,
        'error': error,
        if (status == 'upToDate' ||
            status == 'partialFailure' ||
            status == 'checked')
          'lastSync': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'courseId=?',
      whereArgs: [courseId],
    );
    store.changed();
  });

  @override
  Future<List<StoredRemoteItem>> remoteItems(String courseId) async {
    final rows = await store.db.query(
      'remote_items',
      where: 'courseId=?',
      whereArgs: [courseId],
    );
    final items = <StoredRemoteItem>[];
    for (final row in rows) {
      var status = row['status'] as String;
      final localId = row['localDocId'] as String?;
      if (status == 'done' && row['deletedByUser'] != 1 && localId != null) {
        final material = await store.item(localId);
        if (material == null ||
            (material.fileId != null &&
                !await store.fileFor(material.fileId!).exists())) {
          status = 'failed';
        }
      }
      items.add(
        StoredRemoteItem(
          remoteFileId: row['remoteFileId'] as String,
          courseId: row['courseId'] as String,
          localDocId: row['localDocId'] as String?,
          status: RemoteItemStatus.values.firstWhere(
            (value) => value.name == status,
            orElse: () => RemoteItemStatus.failed,
          ),
          deletedByUser: row['deletedByUser'] == 1,
          md5Checksum: row['md5Checksum'] as String?,
          modifiedTime: row['modifiedTime'] == null
              ? null
              : DateTime.fromMillisecondsSinceEpoch(row['modifiedTime'] as int),
          acknowledgedVersion: row['acknowledgedVersion'] as String?,
        ),
      );
    }
    return items;
  }

  @override
  Future<Map<String, String>> localDocumentsByMd5(
    Iterable<Md5Candidate> candidates,
  ) async {
    final wanted = candidates.where((c) => c.md5.isNotEmpty).toList();
    if (wanted.isEmpty) return {};
    final result = <String, String>{};
    final sizes = <String, int?>{
      for (final candidate in wanted) candidate.md5: candidate.size,
    };

    // The hash each material was imported with answers the preview without
    // touching the disk at all (CS3).
    final stored = await store.db.query(
      'materials',
      columns: ['id', 'md5', 'fileId'],
      where: 'fileId IS NOT NULL AND deletedUntil IS NULL AND md5 IS NOT NULL',
    );
    for (final row in stored) {
      final digest = row['md5'] as String;
      if (sizes.containsKey(digest) &&
          await store.fileFor(row['fileId'] as String).exists()) {
        result[digest] = row['id'] as String;
      }
    }
    if (result.length == wanted.length) return result;

    // Material imported before the hash was stored. Only files whose size
    // could match are read, and the result is kept for next time.
    final missing = wanted.where((c) => !result.containsKey(c.md5)).toList();
    final sizesWanted = <int>{
      for (final candidate in missing)
        if (candidate.size != null) candidate.size!,
    };
    final unknown = await store.db.query(
      'materials',
      columns: ['id', 'fileId', 'size', 'revision'],
      where: 'fileId IS NOT NULL AND deletedUntil IS NULL AND md5 IS NULL',
    );
    for (final row in unknown) {
      final size = row['size'] as int? ?? 0;
      if (sizesWanted.isNotEmpty && !sizesWanted.contains(size)) continue;
      final file = store.fileFor(row['fileId'] as String);
      if (!await file.exists()) continue;
      final digest = (await md5.bind(file.openRead()).first).toString();
      final cached = await store.lock.synchronized(() async {
        await assertAccount();
        return store.db.update(
          'materials',
          {'md5': digest},
          where: 'id=? AND fileId=? AND revision=? AND deletedUntil IS NULL',
          whereArgs: [row['id'], row['fileId'], row['revision']],
        );
      });
      if (cached == 0) continue; // Relink/deletion superseded the hashed bytes.
      for (final candidate in missing) {
        if (candidate.md5 == digest) result[digest] = row['id'] as String;
      }
      if (result.length == wanted.length) break;
    }
    return result;
  }

  Future<void> recordHydrationFailure(HydrationFailure failure) =>
      store.lock.synchronized(() async {
        await assertAccount();
        final item = failure.attachment;
        await _assertLease(item.courseId);
        await store.db.transaction((tx) async {
          final existing = await tx.query(
            'remote_items',
            where: 'remoteFileId=? AND courseId=?',
            whereArgs: [item.remoteFileId, item.courseId],
          );
          final kind = classifyDriveFailure(failure.error);
          final permanent = {
            DriveFailureKind.missing,
            DriveFailureKind.noPermission,
            DriveFailureKind.adminBlocked,
          }.contains(kind);
          final message = permanent
              ? driveFailureMessage(kind, title: item.title)
              : 'Could not check the latest file metadata. Try syncing again.';
          if (existing.isNotEmpty) {
            await tx.update(
              'remote_items',
              {
                'error': message,
                if (existing.single['localDocId'] == null)
                  'status': permanent ? 'unavailable' : 'failed',
              },
              where: 'remoteFileId=? AND courseId=?',
              whereArgs: [item.remoteFileId, item.courseId],
            );
          } else {
            await _upsertItem(
              tx,
              item,
              permanent
                  ? RemoteItemStatus.unavailable
                  : RemoteItemStatus.failed,
              error: message,
            );
          }
          // Keep downloaded snapshot identity/status intact while retaining a
          // machine-readable outcome across later background batches.
          final failures = await _metadataFailures(tx, item.courseId);
          failures[item.remoteFileId] = !permanent;
          await _saveMetadataFailures(tx, item.courseId, failures);
        });
      });

  Future<void> savePlan(String courseId, SyncPlan plan) async {
    await store.lock.synchronized(() async {
      await assertAccount();
      await _assertLease(courseId);
      await store.db.transaction((tx) async {
        final failures = await _metadataFailures(tx, courseId);
        for (final item in [
          ...plan.alreadyKnown,
          ...plan.changedSnapshots,
          ...plan.downloads,
          ...plan.unsupported,
          ...plan.unavailable,
          ...plan.tombstoned,
          ...plan.contentDuplicates.values.map(
            (duplicate) => duplicate.attachment,
          ),
        ]) {
          failures.remove(item.remoteFileId);
        }
        await _saveMetadataFailures(tx, courseId, failures);
        for (final item in plan.alreadyKnown) {
          await tx.update(
            'remote_items',
            {'error': null, 'remoteTitle': item.title, 'hasUpdate': 0},
            where: 'remoteFileId=? AND courseId=?',
            whereArgs: [item.remoteFileId, courseId],
          );
        }
        for (final item in plan.changedSnapshots) {
          await tx.update(
            'remote_items',
            {
              'hasUpdate': 1,
              'error':
                  'Changed in Classroom. Your downloaded snapshot and annotations are preserved.',
            },
            where: 'remoteFileId=? AND courseId=?',
            whereArgs: [item.remoteFileId, courseId],
          );
        }
        for (final item in plan.downloads) {
          await _upsertItem(tx, item, RemoteItemStatus.pending);
        }
        for (final item in plan.unsupported) {
          await _upsertItem(
            tx,
            item,
            RemoteItemStatus.unsupported,
            error: item.isFile
                ? 'This format cannot be saved in Studli. Open it at its source.'
                : null,
          );
        }
        for (final item in plan.unavailable) {
          await _upsertItem(
            tx,
            item,
            RemoteItemStatus.unavailable,
            // The same vocabulary as a refused download: Drive will not hand
            // the file over, and the way forward is a copy from the teacher
            // (CS4).
            error: item.exceedsSizeLimit
                ? const SyncFileTooLarge().toString()
                : driveFailureMessage(
                    DriveFailureKind.noPermission,
                    title: item.title,
                  ),
          );
        }
      });
    });
  }

  /// Records a remote file whose bytes are already in the library.
  ///
  /// The row waits as [RemoteItemStatus.pending] until the course subject
  /// has its own copy, so a duplicate is never reported as done while the
  /// student still cannot find the file in the course (CS1).
  Future<void> saveDuplicate(
    RemoteAttachment item,
    ContentDuplicate duplicate,
  ) => store.lock.synchronized(
    () => store.db.transaction(
      (tx) => _upsertItem(
        tx,
        item,
        RemoteItemStatus.pending,
        localDocId: duplicate.localMaterialId,
        isNew: false,
      ),
    ),
  );

  Future<void> setItemStatus(
    RemoteAttachment item,
    RemoteItemStatus status, {
    String? localDocId,
    String? error,
    bool isNew = false,
  }) => store.lock.synchronized(
    () => store.db.transaction(
      (tx) => _upsertItem(
        tx,
        item,
        status,
        localDocId: localDocId,
        error: error,
        isNew: isNew,
      ),
    ),
  );

  Future<void> _upsertItem(
    DatabaseExecutor tx,
    RemoteAttachment item,
    RemoteItemStatus status, {
    String? localDocId,
    String? error,
    bool isNew = false,
  }) async {
    if (leaseCourse == item.courseId && leaseOwner != null) {
      final lease = await tx.query(
        'classroom_sync_leases',
        where: 'courseId=? AND owner=? AND expiresAt>?',
        whereArgs: [
          item.courseId,
          leaseOwner,
          DateTime.now().millisecondsSinceEpoch,
        ],
      );
      if (lease.isEmpty) throw const SyncCanceled();
    }
    final existing = await tx.query(
      'remote_items',
      where: 'remoteFileId=? AND courseId=?',
      whereArgs: [item.remoteFileId, item.courseId],
      limit: 1,
    );
    final tombstone =
        existing.isNotEmpty && existing.single['deletedByUser'] == 1;
    // A permanent local deletion cannot be resurrected by a late producer.
    if (tombstone) return;
    final previous = existing.isEmpty ? <String, Object?>{} : existing.single;
    final retainSnapshot =
        previous['localDocId'] != null && status != RemoteItemStatus.done;
    if (status == RemoteItemStatus.done &&
        previous['localDocId'] != null &&
        localDocId != null &&
        previous['localDocId'] != localDocId) {
      await tx.insert('classroom_versions', {
        'id': '${item.courseId}_${item.remoteFileId}_${previous['localDocId']}',
        'courseId': item.courseId,
        'remoteFileId': item.remoteFileId,
        'localDocId': previous['localDocId'],
        'versionKey':
            previous['md5Checksum'] ??
            previous['modifiedTime']?.toString() ??
            'legacy:${previous['localDocId']}',
        'savedAt': previous['savedAt'] ?? DateTime.now().millisecondsSinceEpoch,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
    }
    await tx.insert('remote_items', {
      ...previous,
      'remoteFileId': item.remoteFileId,
      'courseId': item.courseId,
      'sourceItemId': item.sourceItemId,
      'title': item.title,
      'mimeType': item.mimeType,
      'modifiedTime': retainSnapshot
          ? previous['modifiedTime']
          : item.modifiedTime?.millisecondsSinceEpoch,
      'md5Checksum': retainSnapshot
          ? previous['md5Checksum']
          : item.md5Checksum,
      'size': retainSnapshot ? previous['size'] : item.size,
      'localDocId': localDocId ?? previous['localDocId'],
      'status': status.name,
      'sourceKind': item.sourceKind,
      'error': error,
      'deletedByUser': tombstone ? 1 : 0,
      'newFlag': isNew ? 1 : 0,
      'remoteTitle': item.title,
      'latestMetadata': jsonEncode(item.toMap()),
      'checkedAt': DateTime.now().millisecondsSinceEpoch,
      if (status == RemoteItemStatus.done)
        'savedAt': DateTime.now().millisecondsSinceEpoch,
      if (status == RemoteItemStatus.done) 'hasUpdate': 0,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    if (['done', 'failed', 'unavailable'].contains(status.name) &&
        (previous['status'] != status.name ||
            previous['error'] != error ||
            previous['localDocId'] != localDocId)) {
      await tx.insert('classroom_activity', {
        'courseId': item.courseId,
        'remoteFileId': item.remoteFileId,
        'status': status.name,
        'error': error,
        'localDocId': localDocId,
        'metadata': jsonEncode(item.toMap()),
        'created': DateTime.now().millisecondsSinceEpoch,
      });
    }
  }

  Future<List<Map<String, Object?>>> activity() async {
    final current = {
      for (final row in await details())
        '${row['courseId']}:${row['remoteFileId']}': row,
    };
    final events = await store.db.query(
      'classroom_activity',
      orderBy: 'created DESC,id DESC',
      limit: 250,
    );
    return [
      for (final event in events)
        if (current['${event['courseId']}:${event['remoteFileId']}'] != null)
          {
            ...current['${event['courseId']}:${event['remoteFileId']}']!,
            'status': event['status'],
            'error': event['error'],
            'localDocId': event['localDocId'],
            'latestMetadata': event['metadata'],
            'eventAt': event['created'],
            'hasUpdate': 0,
            'sourceMissing': 0,
          },
    ];
  }

  Future<void> recoverInterrupted() => store.lock.synchronized(() async {
    await assertAccount();
    final rows = await store.db.rawQuery(
      "SELECT c.courseId FROM classroom_courses c LEFT JOIN classroom_sync_leases l ON c.courseId=l.courseId AND l.expiresAt>? WHERE c.status='syncing' AND l.owner IS NULL",
      [DateTime.now().millisecondsSinceEpoch],
    );
    for (final row in rows) {
      await store.db.update(
        'remote_items',
        {
          'status': 'pending',
          'error': 'Saving was interrupted. Review and save again.',
        },
        where: "courseId=? AND status='downloading'",
        whereArgs: [row['courseId']],
      );
      await store.db.update(
        'classroom_courses',
        {
          'status': 'partialFailure',
          'error': 'Saving was interrupted. Completed files were kept.',
        },
        where: 'courseId=?',
        whereArgs: [row['courseId']],
      );
    }
    if (rows.isNotEmpty) store.changed();
  });

  Future<List<Map<String, Object?>>> details({
    String? courseId,
  }) => store.db.rawQuery(
    'SELECT r.*,c.name AS courseName,(SELECT COUNT(*) FROM classroom_occurrences o WHERE o.courseId=r.courseId AND o.remoteFileId=r.remoteFileId) AS occurrences FROM remote_items r JOIN classroom_courses c ON c.courseId=r.courseId ${courseId == null ? '' : 'WHERE r.courseId=?'} ORDER BY COALESCE(r.checkedAt,0) DESC,r.title COLLATE NOCASE',
    courseId == null ? [] : [courseId],
  );

  /// Only live sources contribute to the course outcome. A later background
  /// batch must not conceal a failure or update notice in an earlier batch.
  Future<({int failures, int updates, bool pending, bool retryable})>
  courseOutcomes(String courseId) async {
    final rows = await store.db.query(
      'remote_items',
      columns: ['remoteFileId', 'status', 'hasUpdate'],
      where: 'courseId=? AND deletedByUser=0 AND sourceMissing=0',
      whereArgs: [courseId],
    );
    final metadataFailures = await _metadataFailures(store.db, courseId);
    return (
      failures: rows
          .where(
            (row) =>
                row['status'] == 'failed' ||
                row['status'] == 'unavailable' ||
                metadataFailures.containsKey(row['remoteFileId']),
          )
          .length,
      updates: rows.where((row) => row['hasUpdate'] == 1).length,
      pending: rows.any(
        (row) => row['status'] == 'pending' || row['status'] == 'downloading',
      ),
      retryable: rows.any(
        (row) =>
            row['status'] == 'failed' ||
            row['status'] == 'pending' ||
            row['status'] == 'downloading' ||
            metadataFailures[row['remoteFileId']] == true,
      ),
    );
  }

  Future<void> resetCourseMemory(String courseId) =>
      store.lock.synchronized(() async {
        await assertAccount();
        await store.db.delete(
          'meta',
          where: 'key IN (?,?)',
          whereArgs: [_checkpointKey(courseId), _metadataFailureKey(courseId)],
        );
        await store.db.delete(
          'classroom_sync_leases',
          where: 'courseId=?',
          whereArgs: [courseId],
        );
        await store.db.delete(
          'remote_items',
          where: 'courseId=? AND deletedByUser=0',
          whereArgs: [courseId],
        );
        await store.db.update(
          'classroom_courses',
          {
            'firstSyncConfirmed': 0,
            'lastSync': null,
            'status': 'upToDate',
            'error': null,
          },
          where: 'courseId=?',
          whereArgs: [courseId],
        );
        store.changed();
      });

  Future<void> markSubjectSeen(
    String subjectId,
  ) => store.lock.synchronized(() async {
    await assertAccount();
    await store.db.rawUpdate(
      'UPDATE remote_items SET newFlag=0 WHERE localDocId IN (SELECT id FROM materials WHERE subjectId=?)',
      [subjectId],
    );
    store.changed();
  });

  Future<void> disconnect() async {
    await store.lock.synchronized(() async {
      final committed = await store.db.transaction((tx) async {
        final rows = await tx.query(
          'meta',
          where: 'key=?',
          whereArgs: ['settings'],
        );
        final settings = rows.isEmpty
            ? <String, Object?>{}
            : Map<String, Object?>.from(
                jsonDecode(rows.single['value'] as String) as Map,
              );
        final epoch = (settings['classroomAccountEpoch'] as int? ?? 0) + 1;
        await tx.delete(
          'meta',
          where: 'key LIKE ? OR key LIKE ?',
          whereArgs: ['classroomCheckpoint:%', 'classroomMetadataFailures:%'],
        );
        await tx.delete('classroom_sync_leases');
        await tx.delete('classroom_versions');
        await tx.delete('classroom_activity');
        await tx.delete('classroom_occurrences');
        await tx.delete('classroom_posts');
        await tx.delete('remote_items');
        await tx.delete('classroom_courses');
        return SettingsRepository(store.db).updateIn(tx, {
          'classroomConnected': false,
          'classroomNeedsReconnect': false,
          'classroomAccountId': null,
          'classroomAccountEmail': null,
          'classroomAccountEpoch': epoch,
        });
      });
      store.settings = committed;
      _accountEpoch = committed['classroomAccountEpoch'] as int;
    });
    store.changed();
  }
}
