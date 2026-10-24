import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:study_library/core/backup_service.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/core/models.dart';
import 'package:study_library/core/storage_retention.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  late Directory root;
  late LibraryStore store;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('studli-retention-');
    store = LibraryStore(root, factory: databaseFactoryFfi);
    await store.initialize();
  });
  tearDown(() async {
    await store.close();
    await root.delete(recursive: true);
  });

  Future<void> reopen() async {
    await store.close();
    store = LibraryStore(root, factory: databaseFactoryFfi);
    await store.initialize();
  }

  test(
    'live readers retain old generations; closed owners retain one rollback',
    () async {
      final subject = await store.saveSubject('Biology');
      await store.saveNote(subjectId: subject, title: 'Note', body: 'saved');
      final backup = BackupService(store);
      final export = await backup.export(full: false);
      final preview = await backup.inspect(export);
      final original = store.generation;
      final worker = LibraryStore(root, factory: databaseFactoryFfi);
      await worker.initialize(background: true);
      try {
        await backup.restore(preview, replace: false);
        await backup.restore(preview, replace: false);
        final rollback = (await File(
          '${root.path}/rollback',
        ).readAsString()).trim();
        await reopen();
        expect(
          await original.exists(),
          isTrue,
          reason: 'The background reader still owns its original snapshot.',
        );
        expect(
          await Directory('${root.path}/generations/$rollback').exists(),
          isTrue,
        );
        expect(await Directory('${root.path}/generations').list().length, 3);
        await worker.close();
        await reopen();
        expect(await original.exists(), isFalse);
        expect(await Directory('${root.path}/generations').list().length, 2);
        expect(await store.count(), 1);
      } finally {
        await worker.close();
        await preview.dispose();
        await backup.discardExport(export);
      }
    },
  );

  test(
    'live jobs survive; exited jobs and unmanaged temporary folders are swept',
    () async {
      final live = Directory('${root.path}/temporary/${uuid.v4()}');
      await StorageLease.ownJob(live);
      await File('${live.path}/payload').writeAsString('in progress');
      final exited = Directory('${root.path}/temporary/restore-${uuid.v4()}');
      await exited.create(recursive: true);
      await File(
        '${exited.path}/owner.json',
      ).writeAsString(jsonEncode({'pid': 2147483647, 'start': 'nonexistent'}));
      final abandoned = Directory('${root.path}/temporary/${uuid.v4()}');
      await abandoned.create();
      final classroom = Directory(
        '${root.path}/temporary/classroom-${uuid.v4()}',
      );
      await classroom.create();
      final unknown = await File(
        '${root.path}/temporary/held.part',
      ).writeAsString('caller owned');
      await reopen();
      expect(await File('${live.path}/payload').readAsString(), 'in progress');
      expect(await exited.exists(), isFalse);
      expect(await abandoned.exists(), isFalse);
      expect(await classroom.exists(), isFalse);
      expect(await unknown.readAsString(), 'caller owned');
    },
  );

  test(
    'relink retires old bytes only after every reader releases generation',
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

      final id = (await store.importFile(
        await source('old'),
        subjectId: subject,
        title: 'PDF',
      ))!;
      final old = store.fileFor((await store.item(id))!.fileId!);
      final reader = LibraryStore(root, factory: databaseFactoryFfi);
      await reader.initialize(background: true);
      try {
        final replacement = await store.relink(id, await source('new'));
        expect(await old.exists(), isTrue);
        await reopen();
        expect(
          await old.exists(),
          isTrue,
          reason: 'The independent reader may still use the old path.',
        );
        await reader.close();
        await reopen();
        expect(await old.exists(), isFalse);
        expect(await store.fileFor(replacement.fileId!).exists(), isTrue);
        expect((await store.item(id))!.fileId, replacement.fileId);
      } finally {
        await reader.close();
      }
    },
  );
}
