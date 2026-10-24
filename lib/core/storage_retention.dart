import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

final _storageId = RegExp(r'^[a-f0-9-]{36}$');

/// Process ownership, rather than elapsed time, proves whether work is abandoned.
/// No timer, wake lock or background service is needed to keep a lease alive.
class StorageLease {
  final File file;
  StorageLease._(this.file);

  static Future<StorageLease> generation(Directory root, String id) async {
    final folder = Directory(p.join(root.path, 'leases'));
    await folder.create(recursive: true);
    final file = File(p.join(folder.path, '${const Uuid().v4()}.json'));
    await file.writeAsString(
      jsonEncode({...await _owner(), 'generation': id}),
      flush: true,
    );
    return StorageLease._(file);
  }

  /// Call while holding storage publication ownership, before starting the job.
  static Future<void> ownJob(Directory directory) async {
    await directory.create(recursive: true);
    await File(
      p.join(directory.path, 'owner.json'),
    ).writeAsString(jsonEncode(await _owner()), flush: true);
  }

  Future<void> release() async {
    if (await file.exists()) await file.delete();
  }
}

Future<Map<String, Object>> _owner() async => {
  'pid': pid,
  if (Platform.isLinux || Platform.isAndroid)
    'start': await _processStart(pid) ?? '',
};

Future<String?> _processStart(int process) async {
  try {
    // The command name may contain spaces or parentheses. Fields after the
    // final ')' begin at field 3; process start time is field 22.
    final stat = await File('/proc/$process/stat').readAsString();
    return stat.substring(stat.lastIndexOf(')') + 2).split(' ')[19];
  } on FileSystemException {
    return null;
  }
}

class StorageRetention {
  final Directory root;
  StorageRetention(this.root);

  Future<bool> _alive(Map owner, Map<int, bool> cache) async {
    final process = owner['pid'];
    if (process is! int || process <= 0) return false;
    if (Platform.isLinux || Platform.isAndroid) {
      final start = await _processStart(process);
      if (start == null) {
        // Restricted /proc must fail closed. Only a missing process proves exit.
        return await Directory('/proc/$process').exists();
      }
      return owner['start'] == start;
    }
    if (process == pid) return true;
    if (Platform.isWindows) {
      return cache[process] ??= await _windowsAlive(process);
    }
    // Unsupported process introspection must retain data, not guess ownership.
    return true;
  }

  Future<bool> _windowsAlive(int process) async {
    try {
      final result = await Process.run('tasklist', [
        '/FI',
        'PID eq $process',
        '/FO',
        'CSV',
        '/NH',
      ]);
      if (result.exitCode != 0) return true;
      return (result.stdout as String)
          .split('\n')
          .any((line) => line.contains('","$process","'));
    } on ProcessException {
      return true;
    }
  }

  Future<Map?> _readOwner(File file) async {
    try {
      final value = jsonDecode(await file.readAsString());
      return value is Map ? value : null;
    } on FileSystemException {
      return null;
    } on FormatException {
      return null;
    }
  }

  /// Foreground startup only, under StorageCoordinator ownership and before
  /// registering the new store's lease. Live readers/jobs always take priority
  /// over the retention bound. Unknown names and symbolic links are untouched.
  Future<void> collect({required String active, required Database db}) async {
    final cache = <int, bool>{};
    final pinned = <String>{};
    final leases = Directory(p.join(root.path, 'leases'));
    if (await leases.exists()) {
      await for (final entry in leases.list(followLinks: false)) {
        if (entry is! File || !entry.path.endsWith('.json')) continue;
        final owner = await _readOwner(entry);
        if (owner != null && await _alive(owner, cache)) {
          final generation = owner['generation'];
          if (generation is String) pinned.add(generation);
        } else {
          await entry.delete();
        }
      }
    }
    String? rollback;
    final pointer = File(p.join(root.path, 'rollback'));
    if (await pointer.exists()) {
      final value = (await pointer.readAsString()).trim();
      if (_storageId.hasMatch(value)) rollback = value;
    }
    final retained = {active, ?rollback, ...pinned};
    for (final name in ['generations', 'recovery']) {
      final folder = Directory(p.join(root.path, name));
      if (!await folder.exists()) continue;
      await for (final entry in folder.list(followLinks: false)) {
        final id = p.basename(entry.path);
        if (entry is Directory &&
            _storageId.hasMatch(id) &&
            !retained.contains(id)) {
          await entry.delete(recursive: true);
        }
      }
    }
    final temporary = Directory(p.join(root.path, 'temporary'));
    if (await temporary.exists()) {
      await for (final entry in temporary.list(followLinks: false)) {
        if (entry is! Directory) continue;
        final name = p.basename(entry.path);
        final prefix = [
          'restore-',
          'classroom-',
        ].where(name.startsWith).firstOrNull;
        final id = prefix == null ? name : name.substring(prefix.length);
        if (!_storageId.hasMatch(id)) continue;
        final owner = await _readOwner(File(p.join(entry.path, 'owner.json')));
        if (owner == null || !await _alive(owner, cache)) {
          await entry.delete(recursive: true);
        }
      }
    }
    // Readers may still have a previous fileId open after a relink. Sweep
    // unreferenced binaries only when no existing engine owns this generation.
    if (!pinned.contains(active)) {
      final referenced = (await db.query(
        'materials',
        columns: ['fileId'],
      )).map((row) => row['fileId']).whereType<String>().toSet();
      final files = Directory(
        p.join(root.path, 'generations', active, 'files'),
      );
      if (await files.exists()) {
        await for (final entry in files.list(followLinks: false)) {
          if (entry is! File) continue;
          final name = p.basename(entry.path);
          final id = name.endsWith('.part')
              ? name.substring(0, name.length - 5)
              : name;
          if (_storageId.hasMatch(id) && !referenced.contains(name)) {
            await entry.delete();
          }
        }
      }
    }
  }
}
