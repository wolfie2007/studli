import 'package:crypto/crypto.dart';
import 'package:sqflite/sqflite.dart';

import '../../core/library_store.dart';
import 'classroom_models.dart';
import 'drive_failures.dart';
import 'sync_engine.dart';

class ClassroomSyncRepository implements SyncLocalGateway {
  final LibraryStore store;
  const ClassroomSyncRepository(this.store);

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
          ),
        )
        .toList();
  }

  Future<void> rememberCourses(List<ClassroomCourse> courses) =>
      store.lock.synchronized(() async {
        final batch = store.db.batch();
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
              if (course.teacherName.isNotEmpty) 'teacherName': course.teacherName,
              'courseState': course.courseState,
            },
            where: 'courseId=?',
            whereArgs: [course.id],
          );
        }
        await batch.commit(noResult: true);
        store.changed();
      });

  Future<void> setCourseEnabled(
    ClassroomCourse course, {
    required bool enabled,
    String? subjectId,
  }) => store.lock.synchronized(() async {
    if (enabled && subjectId == null) {
      throw const FormatException('Choose a subject for this course.');
    }
    if (subjectId != null) await store.checkSubject(store.db, subjectId);
    await store.db.insert('classroom_courses', {
      'courseId': course.id,
      'name': course.name,
      'section': course.section,
      'teacherName': course.teacherName,
      'courseState': course.courseState,
      'subjectId': subjectId,
      'enabled': enabled ? 1 : 0,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
    await store.db.update(
      'classroom_courses',
      {'subjectId': subjectId, 'enabled': enabled ? 1 : 0},
      where: 'courseId=?',
      whereArgs: [course.id],
    );
    store.changed();
  });

  Future<void> confirmFirstSync(String courseId) => store.db
      .update(
        'classroom_courses',
        {'firstSyncConfirmed': 1},
        where: 'courseId=?',
        whereArgs: [courseId],
      )
      .then((_) {});

  Future<void> setCourseState(
    String courseId,
    String status, {
    String? error,
  }) => store.db
      .update(
        'classroom_courses',
        {
          'status': status,
          'error': error,
          if (status == 'upToDate' || status == 'partialFailure')
            'lastSync': DateTime.now().millisecondsSinceEpoch,
        },
        where: 'courseId=?',
        whereArgs: [courseId],
      )
      .then((_) => store.changed());

  @override
  Future<List<StoredRemoteItem>> remoteItems(String courseId) async =>
      (await store.db.query(
            'remote_items',
            where: 'courseId=?',
            whereArgs: [courseId],
          ))
          .map(
            (row) => StoredRemoteItem(
              remoteFileId: row['remoteFileId'] as String,
              courseId: row['courseId'] as String,
              localDocId: row['localDocId'] as String?,
              status: RemoteItemStatus.values.firstWhere(
                (value) => value.name == row['status'],
                orElse: () => RemoteItemStatus.failed,
              ),
              deletedByUser: row['deletedByUser'] == 1,
              md5Checksum: row['md5Checksum'] as String?,
            ),
          )
          .toList();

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
      columns: ['id', 'md5'],
      where: 'fileId IS NOT NULL AND deletedUntil IS NULL AND md5 IS NOT NULL',
    );
    for (final row in stored) {
      final digest = row['md5'] as String;
      if (sizes.containsKey(digest)) result[digest] = row['id'] as String;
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
      columns: ['id', 'fileId', 'size'],
      where: 'fileId IS NOT NULL AND deletedUntil IS NULL AND md5 IS NULL',
    );
    for (final row in unknown) {
      final size = row['size'] as int? ?? 0;
      if (sizesWanted.isNotEmpty && !sizesWanted.contains(size)) continue;
      final file = store.fileFor(row['fileId'] as String);
      if (!await file.exists()) continue;
      final digest = (await md5.bind(file.openRead()).first).toString();
      await store.db.update(
        'materials',
        {'md5': digest},
        where: 'id=?',
        whereArgs: [row['id']],
      );
      for (final candidate in missing) {
        if (candidate.md5 == digest) result[digest] = row['id'] as String;
      }
      if (result.length == wanted.length) break;
    }
    return result;
  }

  Future<void> savePlan(String courseId, SyncPlan plan) async {
    await store.lock.synchronized(() async {
      await store.db.transaction((tx) async {
        for (final item in plan.downloads) {
          await _upsertItem(tx, item, RemoteItemStatus.pending);
        }
        for (final item in plan.unsupported) {
          await _upsertItem(
            tx,
            item,
            RemoteItemStatus.unsupported,
            error: 'This file type is not supported by Studli.',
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
            error: driveFailureMessage(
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
    final existing = await tx.query(
      'remote_items',
      where: 'remoteFileId=? AND courseId=?',
      whereArgs: [item.remoteFileId, item.courseId],
      limit: 1,
    );
    final tombstone =
        existing.isNotEmpty && existing.single['deletedByUser'] == 1;
    await tx.insert('remote_items', {
      'remoteFileId': item.remoteFileId,
      'courseId': item.courseId,
      'sourceItemId': item.sourceItemId,
      'title': item.title,
      'mimeType': item.mimeType,
      'modifiedTime': item.modifiedTime?.millisecondsSinceEpoch,
      'md5Checksum': item.md5Checksum,
      'size': item.size,
      'localDocId': localDocId,
      'status': status.name,
      'sourceKind': item.sourceKind,
      'error': error,
      'deletedByUser': tombstone ? 1 : 0,
      'newFlag': isNew ? 1 : 0,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<Map<String, Object?>>> details({
    String? courseId,
  }) => store.db.query(
    'remote_items',
    where: courseId == null ? null : 'courseId=?',
    whereArgs: courseId == null ? null : [courseId],
    orderBy:
        "CASE status WHEN 'failed' THEN 0 WHEN 'unsupported' THEN 1 WHEN 'unavailable' THEN 2 ELSE 3 END,title COLLATE NOCASE",
  );

  Future<void> resetCourseMemory(String courseId) =>
      store.lock.synchronized(() async {
        await store.db.delete(
          'remote_items',
          where: 'courseId=?',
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

  Future<void> markSubjectSeen(String subjectId) async {
    await store.db.rawUpdate(
      'UPDATE remote_items SET newFlag=0 WHERE localDocId IN (SELECT id FROM materials WHERE subjectId=?)',
      [subjectId],
    );
    store.changed();
  }

  Future<void> disconnect() => store.lock.synchronized(() async {
    await store.db.delete('remote_items');
    await store.db.delete('classroom_courses');
    store.settings = {
      ...store.settings,
      'classroomConnected': false,
      'classroomNeedsReconnect': false,
    };
    await store.putValue('settings', store.settings);
    store.changed();
  });
}
