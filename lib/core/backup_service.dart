import 'platform_bridge.dart';
import 'package:flutter/services.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'library_store.dart';
import 'note_drafts.dart';
import 'models.dart';
import 'backup_crypto.dart';
import 'persistence_inventory.dart';
import 'storage_retention.dart';

const maxArchiveBytes = 2 * 1024 * 1024 * 1024;
bool opaqueId(Object? id) =>
    id is String && RegExp(r'^[a-f0-9-]{36}$').hasMatch(id);

class BackupPreview {
  final Directory directory;
  final Map<String, dynamic> manifest, records;
  final Map<String, dynamic>? profileSettings;
  BackupPreview(
    this.directory,
    this.manifest,
    this.records,
    this.profileSettings,
  );
  int get subjects => (records['subjects'] as List).length;
  int get materials => (records['materials'] as List).length;
  int get favorites => (records['materials'] as List)
      .where((m) => (m as Map)['favorite'] == 1)
      .length;
  bool get full => manifest['scope'] == 'full';
  Future<void> dispose() async {
    if (await directory.exists()) await directory.delete(recursive: true);
  }
}

class BackupService {
  final LibraryStore store;
  BackupService(this.store);

  /// Whether a backup file is encrypted with a passphrase.
  static Future<bool> isEncrypted(File source) => isEncryptedBackup(source);

  /// Writes a backup archive.
  ///
  /// With a [passphrase] the archive is sealed in an encrypted container
  /// (L7); without one it stays the plain zip a person can open with any
  /// archive tool. Either way the contents are the same.
  Future<File> export({
    required bool full,
    String? passphrase,
    void Function(int done, int total)? onProgress,
  }) async {
    final folder = Directory(p.join(store.root.path, 'temporary', uuid.v4()));
    var complete = false;
    try {
      final (
        sources,
        manifest,
        output,
      ) = await store.lock.synchronized(() async {
        await StorageLease.ownJob(folder);
        final materials = await store.db.query(
          'materials',
          where: 'deletedUntil IS NULL',
        );
        final binaryBytes = materials.fold<int>(
          0,
          (sum, item) =>
              sum + (item['type'] == 'note' ? 0 : (item['size'] as int? ?? 0)),
        );
        if (binaryBytes > maxArchiveBytes - 100 * 1024 * 1024) {
          throw const FormatException(
            'This library exceeds the current 2 GB backup limit.',
          );
        }
        await requireBackupSpace(
          store.root.path,
          binaryBytes * 3 + 50 * 1024 * 1024,
        );
        final settings = Map<String, Object?>.from(
          await store.value('settings') as Map? ?? {},
        );
        final records = {
          'subjects': await store.db.query('subjects'),
          'materials': materials.map(portableMaterial).toList(),
          'provenance': await store.db.query(
            'provenance',
            where:
                'localId IN (SELECT id FROM materials WHERE deletedUntil IS NULL)',
          ),
          'exams': await store.db.query('exams'),
          'subjectSort': settings['subjectSort'] ?? 'manual',
          'timetable': {
            'terms': await store.db.query('timetable_terms'),
            'classes': await store.db.query('timetable_classes'),
            'overrides': await store.db.query('timetable_overrides'),
            'breaks': await store.db.query('timetable_breaks'),
          },
        };
        final recordsFile = File(p.join(folder.path, 'records.json'));
        await recordsFile.writeAsString(jsonEncode(records), flush: true);
        final sources = <String, String>{'records.json': recordsFile.path};
        if (full) {
          final data = File(p.join(folder.path, 'profile-settings.json'));
          await data.writeAsString(
            jsonEncode({
              'profile': await store.value('profile') as Map? ?? {},
              'settings': portableSettings(settings),
            }),
            flush: true,
          );
          sources['profile-settings.json'] = data.path;
        }
        for (final m in materials) {
          if (m['fileId'] != null) {
            if (!await store.fileFor(m['fileId'] as String).exists()) {
              throw FormatException(
                '“${m['title']}” is unavailable. Relink it or remove its Studli entry before making a backup.',
              );
            }
            final snapshot = File(
              p.join(folder.path, 'snapshot', m['fileId'] as String),
            );
            await snapshot.parent.create(recursive: true);
            await store.fileFor(m['fileId'] as String).copy(snapshot.path);
            sources['files/${m['fileId']}'] = snapshot.path;
          }
        }
        final manifest = <String, Object?>{
          'format': 'study-library-backup',
          'schema': 1,
          'appVersion': '1.0.0',
          'createdAt': DateTime.now().toUtc().toIso8601String(),
          'origin': store.origin,
          'scope': full ? 'full' : 'library',
          'subjectCount': (records['subjects'] as List).length,
          'materialCount': materials.length,
        };
        final output = p.join(
          folder.path,
          'Studli-backup-${DateTime.now().toIso8601String().substring(0, 10)}.zip',
        );
        final metadataBytes =
            await recordsFile.length() +
            (full ? await File(sources['profile-settings.json']!).length() : 0);
        await requireBackupSpace(
          store.root.path,
          (binaryBytes + metadataBytes) * 2 + 10 * 1024 * 1024,
        );
        return (sources, manifest, output);
      });
      // Immutable staged sources let writers and background engines proceed
      // while hashing, archive verification and encryption run in workers.
      await writeArchiveInWorker(sources, manifest, folder.path, output);
      final protected_ = passphrase == null || passphrase.isEmpty
          ? null
          : p.join(
              folder.path,
              'Studli-backup-${DateTime.now().toIso8601String().substring(0, 10)}-encrypted.zip',
            );
      if (protected_ != null) {
        await encryptBackup(
          File(output),
          File(protected_),
          passphrase!,
          scope: full ? 'full' : 'library',
          onProgress: onProgress,
        );
        final plain = File(output);
        if (await plain.exists()) await plain.delete();
      }
      complete = true;
      return File(protected_ ?? output);
    } finally {
      if (!complete && await folder.exists()) {
        await folder.delete(recursive: true);
      }
    }
  }

  Future<void> discardExport(File file) async {
    final folder = file.parent;
    if (p.normalize(folder.parent.path) !=
            p.normalize(p.join(store.root.path, 'temporary')) ||
        !opaqueId(p.basename(folder.path))) {
      throw const FormatException('Invalid backup working directory.');
    }
    if (await folder.exists()) await folder.delete(recursive: true);
  }

  /// Reads a backup and checks that it can be restored.
  ///
  /// An encrypted backup is opened with [passphrase] first; the rest of the
  /// restore path then works on the plain archive inside it (L7).
  Future<BackupPreview> inspect(File source, {String? passphrase}) async {
    final directory = Directory(
      p.join(store.root.path, 'temporary', 'restore-${uuid.v4()}'),
    );
    await store.lock.synchronized(() => StorageLease.ownJob(directory));
    try {
      var archive = source;
      if (await isEncryptedBackup(source)) {
        if (passphrase == null || passphrase.isEmpty) {
          throw const BackupUnlockError(
            'This backup is encrypted. Enter its passphrase to open it.',
          );
        }
        final plain = File(p.join(directory.path, 'archive.zip'));
        await decryptBackup(source, plain, passphrase);
        archive = plain;
      }
      final data = await validateArchiveInWorker(archive.path, directory.path);
      return BackupPreview(
        directory,
        Map<String, dynamic>.from(data['manifest'] as Map),
        Map<String, dynamic>.from(data['records'] as Map),
        data['profileSettings'] == null
            ? null
            : Map<String, dynamic>.from(data['profileSettings'] as Map),
      );
    } catch (_) {
      await directory.delete(recursive: true);
      rethrow;
    }
  }

  Future<Map<String, int>> restore(
    BackupPreview preview, {
    required bool replace,
    String? confirmedDrafts,
    bool useProfile = false,
    bool importConflicts = false,
    bool keepDuplicates = false,
    bool Function()? isCanceled,
    void Function(int done, int total)? onProgress,
  }) => store.lock.synchronized(() async {
    void checkCanceled() {
      if (isCanceled?.call() == true) {
        throw const FormatException(
          'Restore canceled. Your current library is unchanged.',
        );
      }
    }

    checkCanceled();
    if (replace && await store.draftFingerprint() != confirmedDrafts) {
      throw const FormatException(
        'Drafts changed. Review them before replacing your library.',
      );
    }
    final incomingBytes = (preview.records['materials'] as List).fold<int>(
      0,
      (sum, item) =>
          sum + (item['type'] == 'note' ? 0 : (item['size'] as int? ?? 0)),
    );
    final existingBytes = replace
        ? 0
        : ((await store.db.rawQuery(
                'SELECT COALESCE(SUM(size),0) AS bytes FROM materials WHERE fileId IS NOT NULL',
              )).first['bytes']
              as int);
    await requireBackupSpace(
      store.root.path,
      incomingBytes + existingBytes + 50 * 1024 * 1024,
    );
    final generationId = uuid.v4();
    final next = Directory(
      p.join(store.root.path, 'generations', generationId),
    );
    await Directory(p.join(next.path, 'files')).create(recursive: true);
    final staged = await store.openDatabaseAt(next);
    var published = false;
    var created = 0, skipped = 0, conflicts = 0;
    try {
      if (!replace) {
        for (final table in generationTables) {
          for (var offset = 0; ; offset += 500) {
            final rows = await store.db.query(
              table,
              limit: 500,
              offset: offset,
            );
            if (rows.isEmpty) break;
            final batch = staged.batch();
            for (final row in rows) {
              batch.insert(table, row);
            }
            await batch.commit(noResult: true);
          }
        }
        final binaries = await store.db.query('materials', columns: ['fileId']);
        for (final row in binaries) {
          if (row['fileId'] != null) {
            final id = row['fileId'] as String;
            final source = store.fileFor(id);
            if (await source.exists()) {
              await source.copy(p.join(next.path, 'files', id));
            }
          }
        }
      }
      final incomingOrigin = preview.manifest['origin'] as String;
      final subjectMap = <String, String>{};
      final recordMaterials = (preview.records['materials'] as List)
          .cast<Map>();
      await staged.transaction((tx) async {
        final localSubjects = await tx.query('subjects');
        var order =
            localSubjects.fold<int>(
              -1,
              (max, row) =>
                  (row['sort'] as int) > max ? row['sort'] as int : max,
            ) +
            1;
        final names = localSubjects
            .map((s) => (s['normalized'] as String, s['semester'] as String))
            .toSet();
        for (final raw in preview.records['subjects'] as List) {
          final s = Map<String, Object?>.from(raw as Map);
          final source = s['id'] as String;
          final existing = localSubjects
              .where((x) => x['id'] == source)
              .firstOrNull;
          if (!replace && incomingOrigin == store.origin && existing != null) {
            subjectMap[source] = source;
            continue;
          }
          final id = replace
              ? source
              : uuid.v5(
                  '6ba7b811-9dad-11d1-80b4-00c04fd430c8',
                  '$incomingOrigin:subject:$source',
                );
          if (!replace && localSubjects.any((row) => row['id'] == id)) {
            subjectMap[source] = id;
            continue;
          }
          var name = s['name'] as String;
          final semester = normalize(s['semester'] as String? ?? '');
          if (names.contains((normalize(name), semester))) {
            var suffix = 2;
            final original = name;
            do {
              final ending = ' ($suffix)';
              name = '${limited(original, 120 - ending.length)}$ending';
              if (suffix > 10000) {
                throw const FormatException(
                  'Too many subject name collisions.',
                );
              }
              suffix++;
            } while (names.contains((normalize(name), semester)));
          }
          names.add((normalize(name), semester));
          subjectMap[source] = id;
          await tx.insert('subjects', {
            'id': id,
            'name': name,
            'semester': semester,
            'normalized': normalize(name),
            'sort': replace ? s['sort'] : order++,
            'cover': s['cover'] ?? 'paper',
          });
        }
        for (final raw in recordMaterials) {
          checkCanceled();
          final data = Map<String, Object?>.from(raw);
          final sourceId = data['id'] as String;
          final payload = payloadHash(data);
          final key = '$incomingOrigin:$sourceId:${data['revision']}';
          final mapped = await tx.query(
            'provenance',
            where: 'sourceKey=?',
            whereArgs: [key],
          );
          final local = await tx.query(
            'materials',
            where: 'id=? AND deletedUntil IS NULL',
            whereArgs: [sourceId],
          );
          if (!replace && mapped.any((m) => m['payloadHash'] == payload)) {
            skipped++;
            continue;
          }
          if (!replace &&
              incomingOrigin == store.origin &&
              local.isNotEmpty &&
              payloadHash(portableMaterial(local.first)) == payload) {
            skipped++;
            continue;
          }
          if (!replace &&
              (mapped.isNotEmpty ||
                  (incomingOrigin == store.origin && local.isNotEmpty))) {
            conflicts++;
            if (!importConflicts) {
              skipped++;
              continue;
            }
          }
          if (!replace &&
              !keepDuplicates &&
              data['type'] != 'note' &&
              (await tx.query(
                'materials',
                where: 'hash=? AND deletedUntil IS NULL',
                whereArgs: [data['hash']],
                limit: 1,
              )).isNotEmpty) {
            skipped++;
            continue;
          }
          final id = replace ? sourceId : uuid.v4();
          final sourceFile = data['fileId'] as String?;
          final fileId = sourceFile == null ? null : uuid.v4();
          if (sourceFile != null) {
            await File(
              p.join(preview.directory.path, 'files', sourceFile),
            ).copy(p.join(next.path, 'files', fileId));
          }
          data['id'] = id;
          data['subjectId'] = subjectMap[data['subjectId']];
          data['fileId'] = fileId;
          data.addAll({
            'state': data['type'] == 'note' ? 'complete' : 'queued',
            'indexed': data['type'] == 'note' ? 1 : 0,
            'total': data['type'] == 'note' ? 1 : 0,
            'deletedUntil': null,
          });
          await tx.insert('materials', data);
          await store.indexMetadata(tx, data);
          await tx.insert('provenance', {
            'sourceKey': key,
            'localId': id,
            'payloadHash': payload,
          }, conflictAlgorithm: ConflictAlgorithm.replace);
          // Preserve earlier import provenance so re-sharing does not reset identity.
          for (final earlier
              in (preview.records['provenance'] as List? ?? []).where(
                (x) => (x as Map)['localId'] == sourceId,
              )) {
            final entry = Map<String, Object?>.from(earlier as Map)
              ..['localId'] = id;
            await tx.insert(
              'provenance',
              entry,
              conflictAlgorithm: ConflictAlgorithm.ignore,
            );
          }
          created++;
          onProgress?.call(created + skipped, recordMaterials.length);
        }
        for (final raw in preview.records['exams'] as List? ?? []) {
          final exam = Map<String, Object?>.from(raw as Map);
          final sourceId = exam['id'] as String;
          final key = '$incomingOrigin:exam:$sourceId:${payloadHash(exam)}';
          final seen = await tx.query(
            'exam_provenance',
            where: 'sourceKey=?',
            whereArgs: [key],
          );
          if (!replace && seen.isNotEmpty) continue;
          final existing = await tx.query(
            'exams',
            where: 'id=?',
            whereArgs: [sourceId],
          );
          if (!replace &&
              incomingOrigin == store.origin &&
              existing.isNotEmpty &&
              payloadHash(existing.first) == payloadHash(exam)) {
            continue;
          }
          final id = replace ? sourceId : uuid.v4();
          exam['id'] = id;
          if (exam['subjectId'] != null) {
            exam['subjectId'] = subjectMap[exam['subjectId']];
          }
          await tx.insert('exams', exam);
          await tx.insert('exam_provenance', {
            'sourceKey': key,
            'localId': id,
          }, conflictAlgorithm: ConflictAlgorithm.replace);
        }
        final timetable = preview.records['timetable'] as Map?;
        if (timetable != null) {
          final termMap = <String, String>{};
          for (final raw in (timetable['terms'] as List? ?? [])) {
            final term = Map<String, Object?>.from(raw as Map);
            final source = term['id'] as String;
            final id = replace || incomingOrigin == store.origin
                ? source
                : uuid.v5(
                    '6ba7b811-9dad-11d1-80b4-00c04fd430c8',
                    '$incomingOrigin:term:$source',
                  );
            termMap[source] = id;
            term['id'] = id;
            if (!replace &&
                term['active'] == 1 &&
                (await tx.query(
                  'timetable_terms',
                  where: 'active=1',
                  limit: 1,
                )).isNotEmpty) {
              term['active'] = 0;
            }
            await tx.insert(
              'timetable_terms',
              term,
              conflictAlgorithm: replace
                  ? ConflictAlgorithm.replace
                  : ConflictAlgorithm.ignore,
            );
          }
          final classMap = <String, String>{};
          for (final raw in (timetable['classes'] as List? ?? [])) {
            final entry = Map<String, Object?>.from(raw as Map);
            final termId = termMap[entry['termId']];
            if (termId == null) continue;
            final source = entry['id'] as String;
            final id = replace || incomingOrigin == store.origin
                ? source
                : uuid.v5(
                    '6ba7b811-9dad-11d1-80b4-00c04fd430c8',
                    '$incomingOrigin:class:$source',
                  );
            classMap[source] = id;
            entry['id'] = id;
            entry['termId'] = termId;
            final subjectId = entry['subjectId'];
            if (subjectId != null) entry['subjectId'] = subjectMap[subjectId];
            await tx.insert(
              'timetable_classes',
              entry,
              conflictAlgorithm: replace
                  ? ConflictAlgorithm.replace
                  : ConflictAlgorithm.ignore,
            );
          }
          for (final raw in (timetable['overrides'] as List? ?? [])) {
            final override = Map<String, Object?>.from(raw as Map);
            final classId = classMap[override['classId']];
            if (classId == null) continue;
            override['id'] = replace || incomingOrigin == store.origin
                ? override['id']
                : uuid.v5(
                    '6ba7b811-9dad-11d1-80b4-00c04fd430c8',
                    "$incomingOrigin:override:${override['id']}",
                  );
            override['classId'] = classId;
            await tx.insert(
              'timetable_overrides',
              override,
              conflictAlgorithm: replace
                  ? ConflictAlgorithm.replace
                  : ConflictAlgorithm.ignore,
            );
          }
          for (final raw in (timetable['breaks'] as List? ?? [])) {
            final rest = Map<String, Object?>.from(raw as Map);
            final termId = termMap[rest['termId']];
            if (termId == null) continue;
            rest['id'] = replace || incomingOrigin == store.origin
                ? rest['id']
                : uuid.v5(
                    '6ba7b811-9dad-11d1-80b4-00c04fd430c8',
                    "$incomingOrigin:break:${rest['id']}",
                  );
            rest['termId'] = termId;
            await tx.insert(
              'timetable_breaks',
              rest,
              conflictAlgorithm: replace
                  ? ConflictAlgorithm.replace
                  : ConflictAlgorithm.ignore,
            );
          }
        }
        final profile = useProfile && preview.full
            ? Map<String, Object?>.from(
                preview.profileSettings!['profile'] as Map,
              )
            : Map<String, Object?>.from(
                await store.value('profile') as Map? ?? {},
              );
        final currentSettings = Map<String, Object?>.from(
          await store.value('settings') as Map? ?? {},
        );
        final settings = {
          ...currentSettings,
          if (useProfile && preview.full)
            ...portableSettings(
              Map<String, Object?>.from(
                preview.profileSettings!['settings'] as Map,
              ),
            ),
        };
        if (replace) {
          settings['classroomAccountEpoch'] =
              (currentSettings['classroomAccountEpoch'] as int? ?? 0) + 1;
          settings['classroomConnected'] = false;
          settings['classroomNeedsReconnect'] = true;
          settings.remove('classroomAccount');
          settings.remove('classroomAccountId');
          settings.remove('classroomAccountEmail');
          settings['subjectSort'] =
              preview.records['subjectSort'] ?? 'alphabetical';
        }
        await store.putValue(
          'origin',
          replace ? incomingOrigin : store.origin,
          tx,
        );
        await store.putValue('profile', profile, tx);
        await store.putValue('settings', settings, tx);
        if (replace && useProfile && preview.full) {
          await tx.delete('meta', where: "key LIKE 'draft:%' OR key='queries'");
        }
      });
      final integrity = await staged.rawQuery('PRAGMA integrity_check');
      checkCanceled();
      if (integrity.first.values.first != 'ok' ||
          (await staged.rawQuery('PRAGMA foreign_key_check')).isNotEmpty) {
        throw const FormatException(
          'The restored library failed verification. Original library retained.',
        );
      }
      await staged.rawQuery('PRAGMA wal_checkpoint(TRUNCATE)');
      checkCanceled();
      await store.retainGeneration(next);
      // A flushed pointer is the commit boundary; old data remains until next launch.
      await store.publishPointer(generationId);
      published = true;
      final old = store.db;
      store.generation = next;
      store.db = staged;
      await old.close();
      store.origin = await store.value('origin') as String;
      store.profile = Map<String, Object?>.from(
        await store.value('profile') as Map,
      );
      store.settings = Map<String, Object?>.from(
        await store.value('settings') as Map,
      );
      store.changed(domain: StoreChangeDomain.generation);
      return {
        'created': created,
        'skipped': skipped,
        'conflicts': conflicts,
        'subjects': preview.subjects,
        'favorites': preview.favorites,
      };
    } catch (_) {
      if (!published && staged.isOpen) await staged.close();
      if (!published) await next.delete(recursive: true);
      rethrow;
    }
  });
}

DataRow portableMaterial(DataRow material) => Map.fromEntries(
  materialColumns
      .where((k) => !['state', 'indexed', 'total', 'deletedUntil'].contains(k))
      .map((k) => MapEntry(k, material[k])),
);
DataRow portableSettings(DataRow settings) => {
  for (final key in [
    'theme',
    'motion',
    'motionTier',
    'haptics',
    'subjectSort',
    'timetableReminders',
    'timetableLead',
    'timetableStartPing',
  ])
    if (settings.containsKey(key)) key: settings[key],
};
String payloadHash(DataRow data) {
  final keys = data.keys.toList()..sort();
  return sha256
      .convert(
        utf8.encode(jsonEncode({for (final key in keys) key: data[key]})),
      )
      .toString();
}

Future<void> _writeArchive(
  Map<String, String> sources,
  Map<String, Object?> manifest,
  String folder,
  String output,
) async {
  final entries = <String, Object?>{};
  var size = 0;
  for (final entry in sources.entries) {
    final file = File(entry.value);
    final length = await file.length();
    size += length;
    if (size > maxArchiveBytes) {
      throw const FormatException('This version supports backups up to 2 GB.');
    }
    entries[entry.key] = {
      'size': length,
      'sha256': (await sha256.bind(file.openRead()).first).toString(),
    };
  }
  manifest['entries'] = entries;
  final file = File(p.join(folder, 'manifest.json'));
  await file.writeAsString(jsonEncode(manifest), flush: true);
  final encoder = ZipFileEncoder();
  encoder.create(output, level: 0);
  try {
    await encoder.addFile(file, 'manifest.json', 0);
    for (final entry in sources.entries) {
      await encoder.addFile(File(entry.value), entry.key, 0);
    }
  } finally {
    await encoder.close();
  }
  // Verify output payloads; a partial archive never reaches a saved/share receipt.
  final verify = Directory(p.join(folder, 'verification'));
  await verify.create();
  try {
    await _validateArchive(output, verify.path);
  } finally {
    await verify.delete(recursive: true);
  }
}

Future<Map<String, Object?>> _validateArchive(
  String source,
  String destination,
) async {
  final file = File(source);
  if (await file.length() > maxArchiveBytes + 100 * 1024 * 1024) {
    throw const FormatException('Backup exceeds this version’s restore limit.');
  }
  final input = InputFileStream(source);
  try {
    ZipDirectory directory;
    try {
      directory = ZipDirectory()..read(input);
    } catch (_) {
      // Not a zip at all: the picker was wrong or the file is something else.
      throw const FormatException(
        'That is not a Studli backup. Choose a backup file created by Studli.',
      );
    }
    if (directory.fileHeaders.isEmpty ||
        directory.fileHeaders.length > 100000) {
      throw const FormatException(
        'That is not a Studli backup. Choose a backup file created by Studli.',
      );
    }
    final names = <String>{};
    var expanded = 0, metadata = 0;
    for (final header in directory.fileHeaders) {
      final z = header.file!;
      final name = z.filename;
      final mode = header.externalFileAttributes >> 16;
      if (!names.add(name) ||
          !_safeMember(name) ||
          (mode & 0xf000) == 0xa000 ||
          (mode & 0xf000) != 0 && (mode & 0xf000) != 0x8000) {
        throw const FormatException(
          'Backup contains unsafe, duplicate, or unsupported entries.',
        );
      }
      expanded += z.uncompressedSize;
      if (!name.startsWith('files/')) metadata += z.uncompressedSize;
      if (expanded > maxArchiveBytes || metadata > 100 * 1024 * 1024) {
        throw const FormatException(
          'Backup exceeds this version’s restore limit.',
        );
      }
    }
    input.reset();
    final archive = ZipDecoder().decodeStream(input);
    for (final entry in archive) {
      if (entry.isSymbolicLink || !entry.isFile) {
        throw const FormatException('Backup contains unsupported entries.');
      }
      final target = File(p.join(destination, entry.name));
      await target.parent.create(recursive: true);
      final output = _BoundedOutput(target.path, entry.size);
      try {
        entry.writeContent(output);
        output.flush();
        if (output.length != entry.size) {
          throw const FormatException('Backup file length does not match.');
        }
      } finally {
        output.closeSync();
      }
    }
    final manifest = Map<String, dynamic>.from(
      jsonDecode(
            await File(p.join(destination, 'manifest.json')).readAsString(),
          )
          as Map,
    );
    if (manifest['format'] != 'study-library-backup' ||
        manifest['schema'] != 1) {
      throw const FormatException(
        'That is not a Studli backup, or it was made by another app. Choose a backup file created by Studli.',
      );
    }
    if (!opaqueId(manifest['origin']) ||
        !['library', 'full'].contains(manifest['scope']) ||
        DateTime.tryParse(manifest['createdAt'] as String? ?? '') == null) {
      throw const FormatException('Backup metadata is invalid.');
    }
    final entries = manifest['entries'] as Map;
    if (entries.length != names.length - 1 ||
        !names.contains('records.json') ||
        names.contains('profile-settings.json') !=
            (manifest['scope'] == 'full')) {
      throw const FormatException('Backup members do not match the manifest.');
    }
    for (final entry in entries.entries) {
      if (!_safeMember(entry.key as String) ||
          entry.key == 'manifest.json' ||
          !names.contains(entry.key)) {
        throw const FormatException('Backup lists an invalid member.');
      }
      final target = File(p.join(destination, entry.key as String));
      final info = entry.value as Map;
      if (await target.length() != info['size'] ||
          (await sha256.bind(target.openRead()).first).toString() !=
              info['sha256']) {
        throw const FormatException(
          'Backup checksum failed. Your library has not changed.',
        );
      }
    }
    final records = Map<String, dynamic>.from(
      jsonDecode(await File(p.join(destination, 'records.json')).readAsString())
          as Map,
    );
    final profile = manifest['scope'] == 'full'
        ? Map<String, dynamic>.from(
            jsonDecode(
                  await File(
                    p.join(destination, 'profile-settings.json'),
                  ).readAsString(),
                )
                as Map,
          )
        : null;
    _validateRecords(records, manifest, entries, profile);
    return {
      'manifest': manifest,
      'records': records,
      'profileSettings': profile,
    };
  } finally {
    await input.close();
  }
}

bool _safeMember(String name) =>
    ['manifest.json', 'records.json', 'profile-settings.json'].contains(name) ||
    RegExp(r'^files/[a-f0-9-]{36}$').hasMatch(name);

void _validateRecords(Map records, Map manifest, Map entries, Map? full) {
  final subjects = records['subjects'] as List,
      materials = records['materials'] as List;
  if (subjects.length != manifest['subjectCount'] ||
      materials.length != manifest['materialCount']) {
    throw const FormatException('Backup counts do not match.');
  }
  final subjectIds = <String>{}, materialIds = <String>{}, fileIds = <String>{};
  final names = <(String, String)>{};
  for (final raw in subjects) {
    final s = raw as Map;
    if (!opaqueId(s['id']) || !subjectIds.add(s['id'] as String)) {
      throw const FormatException('Invalid subject identity.');
    }
    requiredText(s['name'] as String, 'Subject name', 120);
    if (s['semester'] is! String ||
        (s['semester'] as String).length > 40 ||
        s['sort'] is! int ||
        !names.add((
          normalize(s['name'] as String),
          normalize(s['semester'] as String),
        ))) {
      throw const FormatException('Invalid subject details.');
    }
  }
  for (final raw in materials) {
    final m = raw as Map;
    if (m.keys.any((k) => !materialColumns.contains(k)) ||
        !opaqueId(m['id']) ||
        !materialIds.add(m['id'] as String) ||
        !subjectIds.contains(m['subjectId']) ||
        !['pdf', 'image', 'note'].contains(m['type'])) {
      throw const FormatException('Invalid material identity or subject.');
    }
    requiredText(m['title'] as String, 'Title', 80);
    if (m['details'] is! String ||
        (m['details'] as String).length > 2000 ||
        m['filename'] is! String ||
        m['body'] is! String ||
        m['size'] is! int ||
        (m['size'] as int) < 0 ||
        m['added'] is! int ||
        m['modified'] is! int ||
        m['revision'] is! int ||
        (m['revision'] as int) < 1 ||
        m['page'] is! int ||
        (m['page'] as int) < 1 ||
        ![0, 1].contains(m['favorite'])) {
      throw const FormatException('Invalid material fields.');
    }
    if (m['document'] != null &&
        (m['document'] is! String ||
            (m['document'] as String).length > 100000)) {
      throw const FormatException('Invalid note document.');
    }
    if (m['type'] == 'note') {
      if (m['body'] is! String) {
        throw const FormatException('Invalid note body.');
      }
      validateNoteDocument(
        m['document'] as String? ?? '{}',
        m['body'] as String,
      );
      if (m['hash'] !=
              sha256.convert(utf8.encode(m['body'] as String)).toString() ||
          m['size'] != utf8.encode(m['body'] as String).length) {
        throw const FormatException('Note content is mismatched.');
      }
      if (m['fileId'] != null) {
        throw const FormatException('Note contains an unexpected binary.');
      }
    } else {
      final id = m['fileId'];
      if (!opaqueId(id) ||
          !entries.containsKey('files/$id') ||
          m['hash'] != (entries['files/$id'] as Map)['sha256'] ||
          m['size'] != (entries['files/$id'] as Map)['size']) {
        throw const FormatException(
          'Material binary is missing or mismatched.',
        );
      }
      fileIds.add(id as String);
    }
  }
  if (entries.keys.where((k) => (k as String).startsWith('files/')).length !=
      fileIds.length) {
    throw const FormatException('Backup contains unreferenced files.');
  }
  for (final raw in records['provenance'] as List? ?? []) {
    final r = raw as Map;
    if (!materialIds.contains(r['localId']) ||
        r['sourceKey'] is! String ||
        (r['sourceKey'] as String).length > 200 ||
        r['payloadHash'] is! String) {
      throw const FormatException('Invalid import provenance.');
    }
  }
  final examIds = <String>{};
  for (final raw in records['exams'] as List? ?? []) {
    if (raw is! Map ||
        !opaqueId(raw['id']) ||
        !examIds.add(raw['id'] as String) ||
        (raw['subjectId'] != null && !subjectIds.contains(raw['subjectId'])) ||
        raw.keys.any(
          (k) => ![
            'id',
            'subjectId',
            'subject',
            'date',
            'time',
            'room',
          ].contains(k),
        ) ||
        raw['subject'] is! String ||
        raw['date'] is! String ||
        !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(raw['date'] as String) ||
        (DateTime.tryParse(
              raw['date'] as String,
            )?.toIso8601String().substring(0, 10) !=
            raw['date']) ||
        (raw['subject'] as String).trim().isEmpty ||
        (raw['subject'] as String).length > 80 ||
        (raw['time'] != null &&
            (raw['time'] is! String ||
                !RegExp(
                  r'^([01]\d|2[0-3]):[0-5]\d$',
                ).hasMatch(raw['time'] as String))) ||
        (raw['room'] != null &&
            (raw['room'] is! String || (raw['room'] as String).length > 80))) {
      throw const FormatException('Invalid exam record.');
    }
  }
  final timetable = records['timetable'];
  if (timetable != null) {
    if (timetable is! Map) {
      throw const FormatException('Invalid timetable data.');
    }
    final termIds = <String>{}, classIds = <String>{};
    for (final raw in timetable['terms'] as List? ?? []) {
      final t = raw as Map;
      if (!opaqueId(t['id']) ||
          !termIds.add(t['id'] as String) ||
          t['active'] is! int) {
        throw const FormatException('Invalid timetable term.');
      }
      requiredText(t['name'] as String, 'Term name', 60);
    }
    for (final raw in timetable['classes'] as List? ?? []) {
      final c = raw as Map;
      if (!opaqueId(c['id']) ||
          !classIds.add(c['id'] as String) ||
          !termIds.contains(c['termId']) ||
          (c['subjectId'] != null && !subjectIds.contains(c['subjectId'])) ||
          c['day'] is! int ||
          (c['day'] as int) < 1 ||
          (c['day'] as int) > 7 ||
          c['startMin'] is! int ||
          c['endMin'] is! int ||
          (c['startMin'] as int) < 0 ||
          (c['endMin'] as int) > 1440 ||
          (c['startMin'] as int) >= (c['endMin'] as int) ||
          !['lecture', 'lab', 'tutorial', 'other'].contains(c['kind']) ||
          !['all', 'odd', 'even'].contains(c['weeks'])) {
        throw const FormatException('Invalid timetable class.');
      }
      requiredText(c['title'] as String, 'Class name', 80);
    }
    for (final raw in timetable['overrides'] as List? ?? []) {
      final o = raw as Map;
      if (!opaqueId(o['id']) ||
          !classIds.contains(o['classId']) ||
          o['day'] is! int ||
          (o['day'] as int) < -25567 ||
          (o['day'] as int) > 2932896 ||
          !['cancel', 'move'].contains(o['action']) ||
          (o['room'] != null &&
              (o['room'] is! String || (o['room'] as String).length > 40)) ||
          (o['action'] == 'move' &&
              (o['startMin'] is! int ||
                  o['endMin'] is! int ||
                  (o['startMin'] as int) < 0 ||
                  (o['endMin'] as int) > 1440 ||
                  (o['startMin'] as int) >= (o['endMin'] as int)))) {
        throw const FormatException('Invalid timetable change.');
      }
    }
    for (final raw in timetable['breaks'] as List? ?? []) {
      final b = raw as Map;
      if (!opaqueId(b['id']) ||
          !termIds.contains(b['termId']) ||
          b['fromDay'] is! int ||
          b['toDay'] is! int ||
          (b['toDay'] as int) < (b['fromDay'] as int)) {
        throw const FormatException('Invalid timetable break.');
      }
    }
  }
  if (full != null) {
    final profile = full['profile'] as Map;
    if (profile['name'] is! String || (profile['name'] as String).length > 60) {
      throw const FormatException('Invalid optional name.');
    }
    if ((profile['degree'] as String? ?? '').length > 80 ||
        (profile['semester'] as String? ?? '').length > 40) {
      throw const FormatException('Invalid profile details.');
    }
    final settings = full['settings'] as Map;
    if (settings['theme'] != null &&
            !['system', 'light', 'dark'].contains(settings['theme']) ||
        settings['motion'] != null &&
            !['system', 'full', 'reduced'].contains(settings['motion']) ||
        settings['motionTier'] != null &&
            !['full', 'lite'].contains(settings['motionTier']) ||
        settings['haptics'] != null && settings['haptics'] is! bool ||
        settings['timetableReminders'] != null &&
            settings['timetableReminders'] is! bool ||
        settings['timetableStartPing'] != null &&
            settings['timetableStartPing'] is! bool ||
        settings['timetableLead'] != null &&
            (settings['timetableLead'] is! int ||
                !const [
                  5,
                  10,
                  15,
                  30,
                  60,
                ].contains(settings['timetableLead']))) {
      throw const FormatException('Unsupported app settings.');
    }
  }
}

class _BoundedOutput extends OutputStream {
  final OutputFileStream output;
  final int maximum;
  _BoundedOutput(String path, this.maximum)
    : output = OutputFileStream(path),
      super(byteOrder: ByteOrder.littleEndian);
  @override
  int get length => output.length;
  @override
  void writeByte(int value) {
    if (length + 1 > maximum) {
      throw const FormatException('Expanded backup exceeds its declared size.');
    }
    output.writeByte(value);
  }

  @override
  void writeBytes(List<int> bytes, {int? length}) {
    if (this.length + (length ?? bytes.length) > maximum) {
      throw const FormatException('Expanded backup exceeds its declared size.');
    }
    output.writeBytes(bytes, length: length);
  }

  @override
  void writeStream(InputStream stream) {
    while (!stream.isEOS) {
      writeBytes(
        stream
            .readBytes(stream.length > 65536 ? 65536 : stream.length)
            .toUint8List(),
      );
    }
  }

  @override
  void flush() => output.flush();
  @override
  void clear() => throw UnsupportedError('Immutable restore output');
  @override
  void closeSync() => output.closeSync();
  @override
  Uint8List subset(int start, [int? end]) =>
      throw UnsupportedError('Streaming output');
}

Future<void> writeArchiveInWorker(
  Map<String, String> sources,
  Map<String, Object?> manifest,
  String folder,
  String output,
) => Isolate.run(() => _writeArchive(sources, manifest, folder, output));
Future<Map<String, Object?>> validateArchiveInWorker(
  String source,
  String directory,
) => Isolate.run(() => _validateArchive(source, directory));

Future<void> requireBackupSpace(String path, int bytes) async {
  try {
    final available = await PlatformBridge.freeSpace(path);
    if (available < bytes) {
      throw const FormatException(
        'Not enough free storage to stage and verify this backup. Free some space and try again.',
      );
    }
  } on MissingPluginException {
    /* Host-only tests have no Android capacity bridge. */
  }
}
