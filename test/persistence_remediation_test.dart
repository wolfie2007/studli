import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:study_library/core/models.dart';
import 'package:study_library/features/classroom_sync/sync_repository.dart';
import 'package:study_library/features/classroom_sync/classroom_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/core/backup_service.dart';
import 'package:study_library/core/persistence_inventory.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  late Directory root;
  late LibraryStore store;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('studli-preservation-');
    store = LibraryStore(root, factory: databaseFactoryFfi);
    await store.initialize();
  });
  tearDown(() async {
    await store.close();
    await root.delete(recursive: true);
  });

  test(
    'independent connections merge current settings and own handles',
    () async {
      final worker = LibraryStore(root, factory: databaseFactoryFfi);
      await worker.initialize(background: true);
      await store.setSetting('theme', 'dark');
      await worker.setSetting('unknownFutureKey', {'enabled': true});
      await store.setSetting('classroomConnected', false);
      await worker.setSetting('classroomNeedsReconnect', true);
      await store.refreshSettings();
      expect(store.settings, containsPair('theme', 'dark'));
      expect(store.settings, containsPair('classroomConnected', false));
      expect(store.settings['unknownFutureKey'], {'enabled': true});
      expect(await store.value('settingsRevision'), 4);
      await worker.close();
      expect(await store.subjects(), isEmpty);
    },
  );

  test('failed settings write leaves cache uncommitted', () async {
    await store.setSetting('theme', 'light');
    await store.db.execute(
      "CREATE TRIGGER fail_settings BEFORE INSERT ON meta WHEN NEW.key='settings' BEGIN SELECT RAISE(ABORT,'injected'); END",
    );
    await expectLater(store.setSetting('theme', 'dark'), throwsA(anything));
    expect(store.theme, 'light');
    expect(await store.value('settings'), containsPair('theme', 'light'));
  });

  test(
    'merge retains exams, courses and permanent tombstones; replace disconnects',
    () async {
      final subject = await store.saveSubject('Biology');
      final exam = {
        'id': uuid.v4(),
        'subjectId': subject,
        'subject': 'Biology',
        'date': '2026-12-05',
        'time': '09:32',
        'room': 'D1',
      };
      await store.db.insert('exams', exam);
      await store.db.insert('classroom_courses', {
        'courseId': 'course',
        'name': 'Class',
        'subjectId': subject,
      });
      await store.db.insert('remote_items', {
        'remoteFileId': 'remote',
        'courseId': 'course',
        'sourceItemId': 'item',
        'title': 'Deleted',
        'mimeType': 'application/pdf',
        'status': 'done',
        'sourceKind': 'material',
        'deletedByUser': 1,
      });
      await store.setSetting('classroomConnected', true);
      final service = BackupService(store);
      final archive = await service.export(full: false);
      final preview = await service.inspect(archive);
      final oldGeneration = store.generation.path;
      await service.restore(preview, replace: false);
      expect(await store.db.query('exams'), [exam]);
      expect((await store.db.query('remote_items')).single['deletedByUser'], 1);
      expect(await Directory(oldGeneration).exists(), isTrue);
      await service.restore(preview, replace: false);
      expect(await store.db.query('exams'), hasLength(1));
      final earlierAccount = ClassroomSyncRepository(store);
      await service.restore(preview, replace: true);
      expect(await store.db.query('exams'), [exam]);
      expect(store.settings['classroomConnected'], false);
      expect(store.settings['classroomNeedsReconnect'], true);
      expect(await store.db.query('classroom_courses'), isEmpty);
      await expectLater(
        earlierAccount.rememberCourses([]),
        throwsA(isA<SyncCanceled>()),
      );
      await preview.dispose();
    },
  );

  test(
    'old generation mutation rejected and active temporaries retained',
    () async {
      final worker = LibraryStore(root, factory: databaseFactoryFfi);
      await worker.initialize(background: true);
      final temp = File('${root.path}/temporary/held.part');
      await temp.writeAsString('owned');
      final service = BackupService(store);
      final archive = await service.export(full: false);
      final preview = await service.inspect(archive);
      await service.restore(preview, replace: false);
      await expectLater(worker.setSetting('theme', 'dark'), throwsStateError);
      expect(await temp.readAsString(), 'owned');
      await worker.close();
      await preview.dispose();
    },
  );

  test(
    'foreign long subject collisions progress with bounded suffix',
    () async {
      final name = List.filled(120, 'x').join();
      await store.saveSubject(name);
      final service = BackupService(store);
      final archive = await service.export(full: false);
      final preview = await service.inspect(archive);
      preview.manifest['origin'] = uuid.v4();
      await service
          .restore(preview, replace: false)
          .timeout(const Duration(seconds: 10));
      final subjects = await store.subjects();
      expect(subjects, hasLength(2));
      expect(
        subjects.any((s) => (s.data['name'] as String).endsWith(' (2)')),
        isTrue,
      );
      await preview.dispose();
    },
  );

  test(
    'schema inventory owns every durable table and exams on fresh open',
    () async {
      final tables = (await store.db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' AND name!='android_metadata'",
      )).map((r) => r['name']).toSet();
      expect(tables, {...generationTables, 'classroom_sync_leases'});
      expect(
        (await store.db.rawQuery('PRAGMA user_version')).single.values.single,
        9,
      );
      expect(await store.db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
    },
  );

  test('title query matches beyond page 60 before pagination', () async {
    final subject = await store.saveSubject('Search');
    for (var i = 0; i < 65; i++) {
      final id = await store.saveNote(
        subjectId: subject,
        title: i == 0 ? 'Café oldest' : 'Other $i',
        body: 'body',
      );
      await store.updateItem(id, {'favorite': 1, 'favorited': i});
    }
    final result = await store.materials(
      favorites: true,
      titleQuery: 'cafe',
      limit: 1,
    );
    expect(result.single.title, 'Café oldest');
    expect(jsonEncode(store.settings), isNotEmpty);
  });
  for (var version = 1; version <= 8; version++) {
    test(
      'historical schema v$version upgrades without losing material',
      () async {
        final subject = await store.saveSubject('Historical');
        final id = await store.saveNote(
          subjectId: subject,
          title: 'Saved',
          body: 'preserved',
        );
        for (final table in [
          'exam_provenance',
          'exams',
          'classroom_sync_leases',
          'page_extractions',
        ]) {
          await store.db.execute('DROP TABLE $table');
        }
        if (version < 7) {
          await store.db.execute('ALTER TABLE materials DROP COLUMN md5');
        }
        if (version < 6) {
          await store.db.execute(
            'ALTER TABLE classroom_courses DROP COLUMN teacherName',
          );
          await store.db.execute(
            'ALTER TABLE classroom_courses DROP COLUMN courseState',
          );
        }
        if (version < 5) {
          for (final table in [
            'timetable_overrides',
            'timetable_breaks',
            'timetable_classes',
            'timetable_terms',
          ]) {
            await store.db.execute('DROP TABLE $table');
          }
        }
        if (version < 4) {
          await store.db.execute('DROP TABLE remote_items');
          await store.db.execute('DROP TABLE classroom_courses');
        }
        if (version < 3) {
          await store.db.execute('ALTER TABLE materials DROP COLUMN document');
        }
        if (version < 2) {
          await store.db.execute('ALTER TABLE subjects DROP COLUMN cover');
        }
        await store.db.execute('PRAGMA user_version=$version');
        await store.close();
        store = LibraryStore(root, factory: databaseFactoryFfi);
        await store.initialize();
        expect((await store.item(id))!.body, 'preserved');
        expect(
          (await store.db.rawQuery('PRAGMA user_version')).single.values.single,
          9,
        );
        expect(await store.db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
        expect(
          await File(
            '${root.path}/recovery/${store.generation.uri.pathSegments.where((s) => s.isNotEmpty).last}/verified',
          ).exists(),
          isTrue,
        );
      },
    );
  }

  test(
    'restore failure before publish retains current pointer and all feature rows',
    () async {
      final subject = await store.saveSubject('Preserved');
      await store.saveNote(subjectId: subject, title: 'Note', body: 'content');
      final backup = BackupService(store);
      final preview = await backup.inspect(await backup.export(full: false));
      final pointer = await File('${root.path}/active').readAsString();
      preview.manifest['origin'] = uuid.v4();
      await expectLater(
        backup.restore(
          preview,
          replace: false,
          onProgress: (_, _) => throw StateError('injected copy failure'),
        ),
        throwsStateError,
      );
      expect(await File('${root.path}/active').readAsString(), pointer);
      expect(await store.count(), 1);
      expect(await store.subjects(), hasLength(1));
      await preview.dispose();
    },
  );
  test(
    'relink keeps current metadata, MD5, identity and owned bytes on rollback',
    () async {
      final subject = await store.saveSubject('Files');
      Future<IncomingFile> source(String text) async {
        final file = await File(
          '${root.path}/${uuid.v4()}.pdf',
        ).writeAsString('%PDF-1.4 $text');
        return IncomingFile(
          path: file.path,
          name: 'test.pdf',
          size: await file.length(),
          type: 'pdf',
        );
      }

      final original = await source('old bytes');
      final id = (await store.importFile(
        original,
        subjectId: subject,
        title: 'Original',
      ))!;
      await store.updateItem(id, {'title': 'Current title', 'favorite': 1});
      final next = await source('new bytes');
      final replacement = await store.relink(id, next);
      expect(replacement.id, id);
      expect(replacement.title, 'Current title');
      expect(replacement.favorite, isTrue);
      expect(
        replacement.data['md5'],
        md5.convert(await File(next.path).readAsBytes()).toString(),
      );
      expect(await store.count(), 1);
      final fileId = replacement.fileId;
      await store.db.execute(
        "CREATE TRIGGER fail_relink BEFORE UPDATE ON materials WHEN NEW.fileId != OLD.fileId BEGIN SELECT RAISE(ABORT,'injected'); END",
      );
      await expectLater(
        store.relink(id, await source('third bytes')),
        throwsA(anything),
      );
      expect((await store.item(id))!.fileId, fileId);
      expect(await store.fileFor(fileId!).exists(), isTrue);
      expect(await store.count(), 1);
    },
  );
  test(
    'disconnect fences earlier inventory producer and reset preserves tombstones',
    () async {
      final foreground = ClassroomSyncRepository(store);
      final worker = ClassroomSyncRepository(store);
      await store.db.insert('classroom_courses', {
        'courseId': 'course',
        'name': 'Class',
      });
      await store.db.insert('remote_items', {
        'remoteFileId': 'remote',
        'courseId': 'course',
        'sourceItemId': 'post',
        'title': 'Deleted',
        'mimeType': 'application/pdf',
        'status': 'done',
        'sourceKind': 'material',
        'deletedByUser': 1,
      });
      await foreground.resetCourseMemory('course');
      expect((await store.db.query('remote_items')).single['deletedByUser'], 1);
      await foreground.disconnect();
      await expectLater(
        worker.rememberCourses([]),
        throwsA(isA<SyncCanceled>()),
      );
      expect(await store.db.query('classroom_courses'), isEmpty);
    },
  );
  test(
    'unexpected migration SQL failure rolls back schema version and retains source',
    () async {
      final subject = await store.saveSubject('Migration rollback');
      final id = await store.saveNote(
        subjectId: subject,
        title: 'Retained',
        body: 'source',
      );
      await store.db.execute('DROP TABLE exam_provenance');
      await store.db.execute('DROP TABLE exams');
      await store.db.execute('CREATE VIEW exams AS SELECT 1 AS incompatible');
      await store.db.execute('PRAGMA user_version=7');
      await store.close();
      final failed = LibraryStore(root, factory: databaseFactoryFfi);
      await expectLater(failed.initialize(), throwsA(isA<DatabaseException>()));
      store.db = await databaseFactoryFfi.openDatabase(
        '${store.generation.path}/library.db',
        options: OpenDatabaseOptions(singleInstance: false),
      );
      expect(
        (await store.db.rawQuery('PRAGMA user_version')).single.values.single,
        7,
      );
      expect((await store.item(id))!.body, 'source');
      expect(await Directory('${root.path}/recovery').exists(), isTrue);
    },
  );
}
