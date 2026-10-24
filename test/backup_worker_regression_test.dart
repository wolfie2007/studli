import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:study_library/core/backup_crypto.dart';
import 'package:study_library/core/backup_service.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/core/models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  late Directory root;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('studli-backup-workers-');
  });
  tearDown(() async => root.delete(recursive: true));

  test('canceling from progress removes the worker output', () async {
    final source = await File(
      '${root.path}/source',
    ).writeAsBytes(Uint8List(3 * backupChunkBytes));
    final target = File('${root.path}/sealed');
    var canceled = false;
    await expectLater(
      encryptBackup(
        source,
        target,
        'a good passphrase',
        onProgress: (_, _) => canceled = true,
        isCanceled: () => canceled,
      ),
      throwsFormatException,
    );
    expect(await target.exists(), isFalse);
  });

  test(
    'progress callback failure propagates and cleans a finished output',
    () async {
      final source = await File('${root.path}/source').writeAsString('archive');
      final target = File('${root.path}/sealed');
      final failure = StateError('progress consumer failed');
      await expectLater(
        encryptBackup(
          source,
          target,
          'a good passphrase',
          onProgress: (_, _) => throw failure,
        ),
        throwsA(same(failure)),
      );
      expect(await target.exists(), isFalse);
    },
  );

  test(
    'encrypted export permits writes after its immutable snapshot',
    () async {
      final store = LibraryStore(root, factory: databaseFactoryFfi);
      await store.initialize();
      final service = BackupService(store);
      File? backup;
      BackupPreview? preview;
      try {
        final subject = await store.saveSubject('Files');
        final bytes = Uint8List(6 * backupChunkBytes);
        bytes.setAll(0, '%PDF-1.4'.codeUnits);
        final source = await File(
          '${root.path}/original.pdf',
        ).writeAsBytes(bytes);
        final id = (await store.importFile(
          IncomingFile(
            path: source.path,
            name: 'original.pdf',
            size: bytes.length,
            type: 'pdf',
          ),
          subjectId: subject,
          title: 'Snapshot title',
        ))!;
        Future<void>? mutation;
        var exporting = true;
        var wroteDuringExport = false;
        backup = await service.export(
          full: false,
          passphrase: 'a good passphrase',
          onProgress: (_, _) {
            mutation ??= store
                .updateItem(id, {'title': 'Current title'})
                .then((_) => wroteDuringExport = exporting);
          },
        );
        exporting = false;
        await mutation;
        expect(
          wroteDuringExport,
          isTrue,
          reason: 'ZIP and crypto work must not retain the storage write lock.',
        );
        expect((await store.item(id))!.title, 'Current title');
        preview = await service.inspect(
          backup,
          passphrase: 'a good passphrase',
        );
        expect(
          (preview.records['materials'] as List).single['title'],
          'Snapshot title',
        );
      } finally {
        await preview?.dispose();
        if (backup != null) await service.discardExport(backup);
        await store.close();
      }
    },
  );
}
