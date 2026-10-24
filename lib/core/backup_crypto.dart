/// Optional passphrase encryption for backup archives (L7).
///
/// A backup holds a person's notes and lecture PDFs. The plain archive format
/// stays the default, because a file that nobody can open is worse than a
/// file that anybody with the file can read; this adds a way to keep it to
/// yourself without changing what a plain backup means.
library;

import 'dart:convert';
import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// Optional passphrase encryption for backup archives (L7).
///
/// A backup holds a person's notes and lecture PDFs. The plain archive format
/// stays the default, because a file that nobody can open is worse than a
/// file that anybody with the file can read; this adds a way to keep it to
/// yourself without changing what a plain backup means.
///
/// ## The container
///
/// An encrypted backup is a small header followed by encrypted chunks:
///
/// ```
/// "STUDLIBC"        9 bytes, the magic
/// version           1 byte, currently 1
/// cipher id         1 byte, 1 = AES-256-GCM
/// header length     2 bytes, big endian
/// salt             16 bytes, for the key derivation
/// base nonce       12 bytes, the first 8 bytes are the chunk nonce prefix
/// header            JSON: kdf, rounds, cipher, size, chunk count, scope, date
/// chunk 0           ciphertext + 16 byte tag
/// chunk 1           ciphertext + 16 byte tag
/// ...
/// ```
///
/// The plaintext of the container is the ordinary zip archive, so a plain
/// backup and an encrypted one restore through the same code.
///
/// ## Why it is shaped like this
///
/// - The archive is encrypted in 1 MiB chunks, so a large library never has
///   to fit in memory and the progress can be reported.
/// - Every chunk gets its own nonce and its own tag, and the header, the
///   chunk number and the total size are authenticated as extra data. A
///   changed header, a swapped chunk or a truncated file therefore fails to
///   open instead of opening with holes in it.
/// - The key comes from the passphrase through PBKDF2-HMAC-SHA256 with a
///   fresh salt per file, so the same passphrase never produces the same
///   key twice.
///
/// The container format itself is described below, next to the constants that
/// describe it.

/// The magic that marks an encrypted Studli backup.
const backupMagic = 'STUDLIBC';

/// The container version this build writes and reads.
const backupCryptoVersion = 1;

/// AES-256-GCM.
const backupCipherId = 1;

/// PBKDF2-HMAC-SHA256 rounds. Enough to make a stolen file expensive to
/// attack with a guessed passphrase, and slow enough not to feel instant.
const backupKdfIterations = 100000;

/// The size of one encrypted chunk.
const backupChunkBytes = 1024 * 1024;

/// The shortest passphrase the app accepts.
const backupMinPassphraseLength = 8;

/// Thrown when a backup cannot be opened with the passphrase that was given.
class BackupUnlockError extends FormatException {
  const BackupUnlockError(super.message);
}

/// The header of an encrypted backup.
class BackupHeader {
  final int size;
  final int chunks;
  final String scope;
  final DateTime? createdAt;
  const BackupHeader({
    required this.size,
    required this.chunks,
    required this.scope,
    this.createdAt,
  });
}

/// Whether [file] is an encrypted backup.
///
/// Cheap: it reads the magic and nothing else, so the restore screen can ask
/// for a passphrase before it tries to open anything.
Future<bool> isEncryptedBackup(File file) async {
  if (!await file.exists()) return false;
  final handle = await file.open();
  try {
    final magic = await handle.read(backupMagic.length);
    return String.fromCharCodes(magic) == backupMagic;
  } finally {
    await handle.close();
  }
}

/// Reads the header of an encrypted backup without opening it.
Future<BackupHeader> readBackupHeader(File file) async {
  final handle = await file.open();
  try {
    final prefix = await handle.read(backupMagic.length + 4);
    if (prefix.length < backupMagic.length + 4 ||
        String.fromCharCodes(prefix.sublist(0, backupMagic.length)) !=
            backupMagic) {
      throw const FormatException('That is not an encrypted Studli backup.');
    }
    final version = prefix[backupMagic.length];
    if (version != backupCryptoVersion) {
      throw const FormatException(
        'This backup was made by a newer version of Studli.',
      );
    }
    final cipher = prefix[backupMagic.length + 1];
    if (cipher != backupCipherId) {
      throw const FormatException(
        'This backup uses an encryption Studli does not know.',
      );
    }
    final headerLength =
        (prefix[backupMagic.length + 2] << 8) | prefix[backupMagic.length + 3];
    final rest = await handle.read(16 + 12 + headerLength);
    if (rest.length < 28 + headerLength) {
      throw const FormatException('This backup is incomplete.');
    }
    final json =
        jsonDecode(utf8.decode(rest.sublist(28, 28 + headerLength))) as Map;
    _validateFraming(json, await handle.length(), prefix.length + rest.length);
    final size = json['size'] as int;
    final chunks = json['chunks'] as int;
    final scope = json['scope'] as String? ?? 'library';
    final createdAt = DateTime.tryParse(json['createdAt'] as String? ?? '');
    return BackupHeader(
      size: size,
      chunks: chunks,
      scope: scope,
      createdAt: createdAt,
    );
  } finally {
    await handle.close();
  }
}

/// Encrypts [source] into [target] with [passphrase].
///
/// The target is written in place; a failure removes it, so a half written
/// backup never looks like a finished one.
Future<void> encryptBackup(
  File source,
  File target,
  String passphrase, {
  String scope = 'library',
  void Function(int done, int total)? onProgress,
  bool Function()? isCanceled,
}) => _runCryptoInWorker(
  source,
  target,
  passphrase,
  encrypt: true,
  scope: scope,
  onProgress: onProgress,
  isCanceled: isCanceled,
);

Future<void> _encryptBackup(
  File source,
  File target,
  String passphrase, {
  String scope = 'library',
  void Function(int done, int total)? onProgress,
  bool Function()? isCanceled,
}) async {
  void checkCanceled() {
    if (isCanceled?.call() == true) {
      throw const FormatException('Backup operation canceled.');
    }
  }

  checkCanceled();
  if (passphrase.length < backupMinPassphraseLength) {
    throw const FormatException(
      'Use a passphrase of at least eight characters.',
    );
  }
  final size = await source.length();
  if (size <= 0 || size > 2 * 1024 * 1024 * 1024) {
    throw const FormatException('Backup size must be between 1 byte and 2 GB.');
  }
  final chunks = (size + backupChunkBytes - 1) ~/ backupChunkBytes;
  final salt = _randomBytes(16);
  final baseNonce = _randomBytes(12);
  final header = utf8.encode(
    jsonEncode(<String, Object?>{
      'kdf': 'pbkdf2-hmac-sha256',
      'iterations': backupKdfIterations,
      'cipher': 'aes-256-gcm',
      'size': size,
      'chunks': chunks,
      'scope': scope,
      'createdAt': DateTime.now().toUtc().toIso8601String(),
    }),
  );
  final prefix = <int>[
    ...utf8.encode(backupMagic),
    backupCryptoVersion,
    backupCipherId,
    (header.length >> 8) & 0xff,
    header.length & 0xff,
    ...salt,
    ...baseNonce,
    ...header,
  ];
  checkCanceled();
  final key = await _deriveKey(passphrase, salt);
  checkCanceled();
  final cipher = AesGcm.with256bits();
  final input = await source.open();
  final output = target.openWrite();
  var done = 0;
  try {
    output.add(prefix);
    final buffer = Uint8List(backupChunkBytes);
    var index = 0;
    while (true) {
      checkCanceled();
      final read = await _readFull(input, buffer);
      if (read == 0) break;
      final chunk = Uint8List.sublistView(buffer, 0, read);
      final box = await cipher.encrypt(
        chunk,
        secretKey: key,
        nonce: _chunkNonce(baseNonce, index),
        aad: _aad(prefix, index),
      );
      output.add(box.cipherText);
      output.add(box.mac.bytes);
      index++;
      done += read;
      onProgress?.call(done, size);
      if (read < backupChunkBytes) break;
    }
    await output.flush();
  } catch (error) {
    await output.close();
    if (await target.exists()) await target.delete();
    rethrow;
  } finally {
    await input.close();
  }
  await output.close();
}

/// Decrypts an encrypted backup into [target].
///
/// The target is the plain zip archive, so the rest of the restore path does
/// not know that the file was ever encrypted.
Future<void> decryptBackup(
  File source,
  File target,
  String passphrase, {
  void Function(int done, int total)? onProgress,
  bool Function()? isCanceled,
}) => _runCryptoInWorker(
  source,
  target,
  passphrase,
  encrypt: false,
  onProgress: onProgress,
  isCanceled: isCanceled,
);

Future<void> _decryptBackup(
  File source,
  File target,
  String passphrase, {
  void Function(int done, int total)? onProgress,
  bool Function()? isCanceled,
}) async {
  void checkCanceled() {
    if (isCanceled?.call() == true) {
      throw const FormatException('Backup operation canceled.');
    }
  }

  checkCanceled();
  final handle = await source.open();
  try {
    final prefix = await handle.read(backupMagic.length + 4);
    if (prefix.length < backupMagic.length + 4 ||
        String.fromCharCodes(prefix.sublist(0, backupMagic.length)) !=
            backupMagic) {
      throw const FormatException('That is not an encrypted Studli backup.');
    }
    if (prefix[backupMagic.length] != backupCryptoVersion) {
      throw const FormatException(
        'This backup was made by a newer version of Studli.',
      );
    }
    if (prefix[backupMagic.length + 1] != backupCipherId) {
      throw const FormatException(
        'This backup uses an encryption Studli does not know.',
      );
    }
    final headerLength =
        (prefix[backupMagic.length + 2] << 8) | prefix[backupMagic.length + 3];
    final rest = await handle.read(16 + 12 + headerLength);
    if (rest.length < 28 + headerLength) {
      throw const FormatException('This backup is incomplete.');
    }
    final salt = rest.sublist(0, 16);
    final baseNonce = rest.sublist(16, 28);
    final header = rest.sublist(28, 28 + headerLength);
    final full = <int>[...prefix, ...rest];
    final json = jsonDecode(utf8.decode(header)) as Map;
    _validateFraming(json, await handle.length(), full.length);
    final rounds = json['iterations'] as int;
    final size = json['size'] as int;
    final chunks = json['chunks'] as int;
    checkCanceled();
    final key = await _deriveKey(passphrase, salt, rounds: rounds);
    checkCanceled();
    final cipher = AesGcm.with256bits();
    final output = target.openWrite();
    var written = 0;
    try {
      for (var index = 0; index < chunks; index++) {
        checkCanceled();
        final expected = size - written;
        final length = expected > backupChunkBytes
            ? backupChunkBytes
            : (expected < 0 ? 0 : expected);
        final cipherText = await handle.read(length);
        if (cipherText.length < length) {
          throw const BackupUnlockError(
            'This backup is incomplete. It may not have finished copying.',
          );
        }
        final mac = await handle.read(16);
        if (mac.length < 16) {
          throw const BackupUnlockError(
            'This backup is incomplete. It may not have finished copying.',
          );
        }
        final clear = await _decryptChunk(
          cipher,
          key,
          baseNonce,
          index,
          full,
          cipherText,
          mac,
        );
        output.add(clear);
        written += clear.length;
        onProgress?.call(written, size);
      }
      await output.flush();
    } catch (error) {
      await output.close();
      if (await target.exists()) await target.delete();
      rethrow;
    }
    await output.close();
    if (written != size) {
      if (await target.exists()) await target.delete();
      throw const BackupUnlockError(
        'This backup is incomplete. It may not have finished copying.',
      );
    }
  } finally {
    await handle.close();
  }
}

void _validateFraming(Map header, int fileLength, int headerBytes) {
  final size = header['size'], chunks = header['chunks'];
  if (header['kdf'] != 'pbkdf2-hmac-sha256' ||
      header['cipher'] != 'aes-256-gcm' ||
      header['iterations'] is! int ||
      header['iterations'] != backupKdfIterations ||
      size is! int ||
      size <= 0 ||
      size > 2 * 1024 * 1024 * 1024 ||
      chunks is! int ||
      chunks != (size + backupChunkBytes - 1) ~/ backupChunkBytes ||
      !['library', 'full'].contains(header['scope']) ||
      header['createdAt'] is! String ||
      DateTime.tryParse(header['createdAt'] as String) == null ||
      fileLength != headerBytes + size + chunks * 16) {
    throw const FormatException(
      'Invalid encrypted backup framing or resource limits.',
    );
  }
}

Future<List<int>> _decryptChunk(
  Cipher cipher,
  SecretKey key,
  List<int> baseNonce,
  int index,
  List<int> aad,
  List<int> cipherText,
  List<int> mac,
) async {
  try {
    return await cipher.decrypt(
      SecretBox(
        cipherText,
        nonce: _chunkNonce(baseNonce, index),
        mac: Mac(mac),
      ),
      secretKey: key,
      aad: _aad(aad, index),
    );
  } on SecretBoxAuthenticationError {
    throw const BackupUnlockError('That passphrase does not open this backup.');
  }
}

Future<SecretKey> _deriveKey(
  String passphrase,
  List<int> salt, {
  int rounds = backupKdfIterations,
}) async => Pbkdf2(
  macAlgorithm: Hmac.sha256(),
  iterations: rounds,
  bits: 256,
).deriveKeyFromPassword(password: passphrase, nonce: salt);

/// The extra data a chunk is authenticated with: the whole header and the
/// number of the chunk. A header that was changed, or a chunk that was
/// moved, no longer opens.
List<int> _aad(List<int> header, int index) => <int>[
  ...header,
  (index >> 24) & 0xff,
  (index >> 16) & 0xff,
  (index >> 8) & 0xff,
  index & 0xff,
];

/// The nonce of one chunk: eight bytes from the file, four from the number.
List<int> _chunkNonce(List<int> baseNonce, int index) => <int>[
  ...baseNonce.sublist(0, 8),
  (index >> 24) & 0xff,
  (index >> 16) & 0xff,
  (index >> 8) & 0xff,
  index & 0xff,
];

List<int> _randomBytes(int length) {
  final random = Random.secure();
  return List<int>.generate(length, (_) => random.nextInt(256));
}

/// Only paths, options and messages cross isolates. UI callbacks and their
/// captured widgets stay in the caller; AES/PBKDF2 never execute on its loop.
Future<void> _runCryptoInWorker(
  File source,
  File target,
  String passphrase, {
  required bool encrypt,
  String scope = 'library',
  void Function(int done, int total)? onProgress,
  bool Function()? isCanceled,
}) async {
  if (isCanceled?.call() == true) {
    throw const FormatException('Backup operation canceled.');
  }
  final events = ReceivePort();
  final finished = Completer<void>();
  SendPort? commands;
  Object? callbackError;
  StackTrace? callbackStack;
  var canceled = false;
  void cancel() {
    canceled = true;
    commands?.send('cancel');
  }

  final subscription = events.listen((message) {
    if (finished.isCompleted) return;
    if (message is Map) {
      switch (message['event']) {
        case 'ready':
          commands = message['port'] as SendPort;
          if (canceled) commands!.send('cancel');
        case 'progress':
          if (callbackError == null) {
            try {
              onProgress?.call(message['done'] as int, message['total'] as int);
              if (isCanceled?.call() == true) cancel();
            } catch (error, stack) {
              callbackError = error;
              callbackStack = stack;
              cancel();
            }
          }
        case 'done':
          if (callbackError != null) {
            finished.completeError(callbackError!, callbackStack);
          } else {
            finished.complete();
          }
        case 'error':
          final text = message['message'] as String;
          final error = switch (message['type']) {
            'unlock' => BackupUnlockError(text),
            'format' => FormatException(text),
            'file' => FileSystemException(text),
            _ => RemoteError(text, message['stack'] as String),
          };
          finished.completeError(
            callbackError ?? error,
            callbackStack ?? StackTrace.fromString(message['stack'] as String),
          );
      }
    } else if (message is List) {
      finished.completeError(RemoteError('${message[0]}', '${message[1]}'));
    } else if (message == null) {
      finished.completeError(
        StateError('Backup worker exited before completion.'),
      );
    }
  });
  Timer? poll;
  Isolate? worker;
  try {
    worker = await Isolate.spawn(
      _cryptoWorker,
      {
        'port': events.sendPort,
        'source': source.path,
        'target': target.path,
        'passphrase': passphrase,
        'encrypt': encrypt,
        'scope': scope,
      },
      onError: events.sendPort,
      onExit: events.sendPort,
    );
    if (isCanceled != null) {
      poll = Timer.periodic(const Duration(milliseconds: 50), (_) {
        if (canceled) return;
        try {
          if (isCanceled()) cancel();
        } catch (error, stack) {
          callbackError = error;
          callbackStack = stack;
          cancel();
        }
      });
    }
    try {
      await finished.future;
    } catch (_) {
      // A callback can fail after the worker has already closed a successful
      // output. Preserve the same failed-operation cleanup contract.
      if (callbackError != null && await target.exists()) await target.delete();
      rethrow;
    }
    if (canceled) {
      if (await target.exists()) await target.delete();
      throw const FormatException('Backup operation canceled.');
    }
  } finally {
    poll?.cancel();
    worker?.kill(priority: Isolate.immediate);
    await subscription.cancel();
    events.close();
  }
}

void _cryptoWorker(Map<String, Object?> arguments) async {
  final events = arguments['port'] as SendPort;
  final commands = ReceivePort();
  var canceled = false;
  commands.listen((_) => canceled = true);
  events.send({'event': 'ready', 'port': commands.sendPort});
  try {
    void progress(int done, int total) =>
        events.send({'event': 'progress', 'done': done, 'total': total});
    final source = File(arguments['source'] as String);
    final target = File(arguments['target'] as String);
    final passphrase = arguments['passphrase'] as String;
    if (arguments['encrypt'] == true) {
      await _encryptBackup(
        source,
        target,
        passphrase,
        scope: arguments['scope'] as String,
        onProgress: progress,
        isCanceled: () => canceled,
      );
    } else {
      await _decryptBackup(
        source,
        target,
        passphrase,
        onProgress: progress,
        isCanceled: () => canceled,
      );
    }
    events.send({'event': 'done'});
  } catch (error, stack) {
    events.send({
      'event': 'error',
      'type': error is BackupUnlockError
          ? 'unlock'
          : error is FormatException
          ? 'format'
          : error is FileSystemException
          ? 'file'
          : 'other',
      'message': error is FormatException ? error.message : error.toString(),
      'stack': stack.toString(),
    });
  } finally {
    commands.close();
  }
}

/// Fills [buffer] as far as the file allows and returns how many bytes were
/// read.
Future<int> _readFull(RandomAccessFile input, Uint8List buffer) async {
  var read = 0;
  while (read < buffer.length) {
    final count = await input.readInto(buffer, read, buffer.length - read);
    if (count <= 0) break;
    read += count;
  }
  return read;
}
