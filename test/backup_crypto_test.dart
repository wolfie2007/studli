import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:study_library/core/backup_crypto.dart';
import 'package:study_library/core/backup_service.dart';
import 'package:study_library/core/library_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('encrypted backup container', () {
    late Directory directory;
    setUp(() async {
      directory = await Directory.systemTemp.createTemp('studli-crypto');
    });
    tearDown(() async {
      if (await directory.exists()) await directory.delete(recursive: true);
    });

    test('round trips a file that is larger than one chunk', () async {
      final plain = File('${directory.path}/plain.zip');
      // Bigger than the 1 MiB chunk, so the chunked path is exercised.
      final bytes = List<int>.generate(
        2500000,
        (i) => (i * 31 + (i ~/ 977)) % 251,
      );
      await plain.writeAsBytes(bytes);
      final sealed = File('${directory.path}/sealed.zip');
      await encryptBackup(plain, sealed, 'a good passphrase');

      expect(await isEncryptedBackup(sealed), isTrue);
      expect(await isEncryptedBackup(plain), isFalse);
      final header = await readBackupHeader(sealed);
      expect(header.size, bytes.length);
      expect(header.chunks, 3);

      final opened = File('${directory.path}/opened.zip');
      await decryptBackup(sealed, opened, 'a good passphrase');
      expect(await opened.readAsBytes(), bytes);
    });

    test('refuses the wrong passphrase and says so', () async {
      final plain = File('${directory.path}/plain.zip');
      await plain.writeAsString('a library, in a zip');
      final sealed = File('${directory.path}/sealed.zip');
      await encryptBackup(plain, sealed, 'the right passphrase');

      await expectLater(
        decryptBackup(
          sealed,
          File('${directory.path}/wrong.zip'),
          'another passphrase',
        ),
        throwsA(
          isA<BackupUnlockError>().having(
            (e) => e.message,
            'message',
            contains('does not open'),
          ),
        ),
      );
    });

    test('refuses a file whose bytes were changed', () async {
      final plain = File('${directory.path}/plain.zip');
      await plain.writeAsString('a library, in a zip');
      final sealed = File('${directory.path}/sealed.zip');
      await encryptBackup(plain, sealed, 'the right passphrase');

      final raw = await sealed.readAsBytes();
      raw[raw.length - 20] = raw[raw.length - 20] ^ 0xff;
      final tampered = File('${directory.path}/tampered.zip');
      await tampered.writeAsBytes(raw);

      await expectLater(
        decryptBackup(
          tampered,
          File('${directory.path}/opened.zip'),
          'the right passphrase',
        ),
        throwsA(isA<BackupUnlockError>()),
      );
    });

    test('refuses a header that was changed', () async {
      final plain = File('${directory.path}/plain.zip');
      await plain.writeAsString('a library, in a zip');
      final sealed = File('${directory.path}/sealed.zip');
      await encryptBackup(plain, sealed, 'the right passphrase', scope: 'full');

      final raw = await sealed.readAsBytes();
      final text = String.fromCharCodes(raw);
      final at = text.indexOf('"scope":"full"');
      expect(at, greaterThan(0));
      raw[at + 9] = 'l'.codeUnitAt(0);
      final tampered = File('${directory.path}/tampered.zip');
      await tampered.writeAsBytes(raw);

      await expectLater(
        decryptBackup(
          tampered,
          File('${directory.path}/opened.zip'),
          'the right passphrase',
        ),
        throwsA(isA<BackupUnlockError>()),
      );
    });

    test('a passphrase shorter than eight characters is refused', () async {
      final plain = File('${directory.path}/plain.zip');
      await plain.writeAsString('a library, in a zip');
      await expectLater(
        encryptBackup(plain, File('${directory.path}/sealed.zip'), 'short'),
        throwsA(isA<FormatException>()),
      );
    });
  });

  group('backup service', () {
    sqfliteFfiInit();
    late Directory directory;
    late LibraryStore store;
    setUp(() async {
      directory = await Directory.systemTemp.createTemp('studli-backup');
      store = LibraryStore(directory, factory: databaseFactoryFfiNoIsolate);
      await store.initialize();
    });
    tearDown(() async {
      await store.db.close();
      if (await directory.exists()) await directory.delete(recursive: true);
    });

    test('a backup with a passphrase is sealed and opens with it', () async {
      final subject = await store.saveSubject('Biology');
      await store.saveNote(
        subjectId: subject,
        title: 'Cell revision',
        body: 'Mitochondria make energy.',
      );
      final service = BackupService(store);
      final sealed = await service.export(
        full: false,
        passphrase: 'a good passphrase',
      );
      addTearDown(() => service.discardExport(sealed));

      expect(await BackupService.isEncrypted(sealed), isTrue);
      expect(sealed.path, endsWith('-encrypted.zip'));

      await expectLater(
        service.inspect(sealed),
        throwsA(
          isA<BackupUnlockError>().having(
            (e) => e.message,
            'message',
            contains('encrypted'),
          ),
        ),
      );

      final preview = await service.inspect(
        sealed,
        passphrase: 'a good passphrase',
      );
      addTearDown(preview.dispose);
      expect(preview.materials, 1);
      expect(preview.subjects, 1);
    });

    test('a plain backup stays a plain archive', () async {
      final subject = await store.saveSubject('Biology');
      await store.saveNote(
        subjectId: subject,
        title: 'Cell revision',
        body: 'Mitochondria make energy.',
      );
      final service = BackupService(store);
      final plain = await service.export(full: false);
      addTearDown(() => service.discardExport(plain));

      expect(await BackupService.isEncrypted(plain), isFalse);
      expect(plain.path, endsWith('.zip'));
      expect(plain.path, isNot(endsWith('-encrypted.zip')));

      final preview = await service.inspect(plain);
      addTearDown(preview.dispose);
      expect(preview.materials, 1);
    });
  });
}
