import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_library/core/backup_crypto.dart';

void main() {
  late Directory directory;
  setUp(
    () async =>
        directory = await Directory.systemTemp.createTemp('studli-framing-'),
  );
  tearDown(() async => directory.delete(recursive: true));
  Future<File> fixture(Map<String, Object?> changes, {int extra = 0}) async {
    final header = utf8.encode(
      jsonEncode({
        'kdf': 'pbkdf2-hmac-sha256',
        'iterations': backupKdfIterations,
        'cipher': 'aes-256-gcm',
        'size': 1,
        'chunks': 1,
        'scope': 'library',
        'createdAt': '2026-10-21T00:00:00Z',
        ...changes,
      }),
    );
    return File('${directory.path}/invalid').writeAsBytes([
      ...utf8.encode(backupMagic),
      backupCryptoVersion,
      backupCipherId,
      header.length >> 8,
      header.length & 255,
      ...List.filled(28, 0),
      ...header,
      ...List.filled(17 + extra, 0),
    ]);
  }

  for (final entry in <String, Map<String, Object?>>{
    'zero unauthenticated chunks': {'size': 0, 'chunks': 0},
    'negative size': {'size': -1},
    'fractional size': {'size': 1.5},
    'oversized archive': {'size': 2147483649},
    'unbounded KDF': {'iterations': 2147483647},
    'fractional KDF': {'iterations': 100000.5},
    'unsupported KDF': {'kdf': 'unknown'},
    'mismatched chunks': {'chunks': 2},
  }.entries) {
    test('rejects ${entry.key} before KDF/output', () async {
      final source = await fixture(entry.value);
      final target = File('${directory.path}/plain');
      await expectLater(
        decryptBackup(source, target, 'password'),
        throwsFormatException,
      );
      expect(await target.exists(), isFalse);
      await expectLater(readBackupHeader(source), throwsFormatException);
    });
  }
  test('rejects trailing bytes before KDF', () async {
    final source = await fixture({}, extra: 1);
    await expectLater(
      decryptBackup(source, File('${directory.path}/plain'), 'password'),
      throwsFormatException,
    );
  });
}
