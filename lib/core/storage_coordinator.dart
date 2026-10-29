import 'dart:async';
import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:synchronized/synchronized.dart';
import 'package:sqflite/sqflite.dart';

/// Serializes commands in an isolate and across engines/processes. A retained
/// old connection may read its snapshot, but cannot mutate after publication.
class StorageCoordinator {
  static final _locks = <String, Lock>{};
  final _pending = <Future<Object?>>{};
  int get pendingOperations => _pending.length;
  Future<void> drain() async {
    while (_pending.isNotEmpty) {
      await Future.wait(
        _pending.toList().map((future) async {
          try {
            await future;
          } catch (_) {
            /* The command owner receives its error. */
          }
        }),
      );
    }
  }

  final Directory root;
  final String? Function() generationId;
  final DatabaseFactory factory;
  StorageCoordinator(this.root, this.generationId, {required this.factory});

  Future<T> synchronized<T>(
    FutureOr<T> Function() action, {
    Duration? acquisitionTimeout,
  }) {
    final elapsed = Stopwatch()..start();
    bool acquisitionExpired() =>
        acquisitionTimeout != null && elapsed.elapsed >= acquisitionTimeout;
    final future = _locks
        .putIfAbsent(p.normalize(root.absolute.path), Lock.new)
        .synchronized(() async {
          await root.create(recursive: true);
          final retryDeadline = DateTime.now().add(const Duration(minutes: 2));
          // SQLite write ownership spans engines and processes. Dart advisory
          // file locks alone are process-scoped on Android/Linux and cannot
          // serialize two Flutter engines in one process.
          while (true) {
            if (acquisitionExpired()) {
              throw TimeoutException('Storage is busy', acquisitionTimeout);
            }
            Database? coordinator;
            var entered = false;
            try {
              coordinator = await factory.openDatabase(
                p.join(root.path, 'storage-coordinator.db'),
                options: OpenDatabaseOptions(
                  singleInstance: false,
                  version: 1,
                  onConfigure: (db) async {
                    await db.rawQuery('PRAGMA busy_timeout=0');
                  },
                  onCreate: (db, _) async {
                    await db.execute(
                      'CREATE TABLE mutex(id INTEGER PRIMARY KEY,revision INTEGER NOT NULL)',
                    );
                    await db.insert('mutex', {'id': 1, 'revision': 0});
                  },
                ),
              );
              return await coordinator.transaction((tx) async {
                await tx.rawUpdate(
                  'UPDATE mutex SET revision=revision+1 WHERE id=1',
                );
                if (acquisitionExpired()) {
                  throw TimeoutException('Storage is busy', acquisitionTimeout);
                }
                entered = true;
                final pointer = File(p.join(root.path, 'active'));
                final expected = generationId();
                if (expected != null &&
                    await pointer.exists() &&
                    (await pointer.readAsString()).trim() != expected) {
                  throw StateError(
                    'Library generation changed. Reopen before writing.',
                  );
                }
                return await action();
              }, exclusive: true);
            } on DatabaseException catch (error) {
              final message = error.toString().toLowerCase();
              if (entered ||
                  (!message.contains('database is locked') &&
                      !message.contains('database table is locked')) ||
                  (acquisitionTimeout == null
                      ? DateTime.now().isAfter(retryDeadline)
                      : acquisitionExpired())) {
                if (!entered &&
                    acquisitionTimeout != null &&
                    (message.contains('database is locked') ||
                        message.contains('database table is locked')) &&
                    acquisitionExpired()) {
                  throw TimeoutException('Storage is busy', acquisitionTimeout);
                }
                rethrow;
              }
            } finally {
              await coordinator?.close();
            }
            // Never block a sqflite worker thread waiting for another engine's
            // commit; it may need that same worker to release ownership.
            await Future<void>.delayed(const Duration(milliseconds: 25));
          }
        }, timeout: acquisitionTimeout);
    _pending.add(future);
    return future.whenComplete(() {
      _pending.remove(future);
    });
  }
}
