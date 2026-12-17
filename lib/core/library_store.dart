import 'dart:async';
import 'reader_preview.dart';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:characters/characters.dart';
import 'package:pdfrx/pdfrx.dart';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'storage_coordinator.dart';
import 'storage_retention.dart';
import 'persistence_inventory.dart';
import 'settings_repository.dart';
import 'material_queries.dart';
import 'store_change.dart';
export 'store_change.dart';
import 'package:uuid/uuid.dart';

import 'models.dart';
import '../features/classroom_sync/classroom_schema.dart';

const uuid = Uuid();
const materialColumns = [
  'id',
  'subjectId',
  'type',
  'title',
  'filename',
  'details',
  'body',
  'fileId',
  'size',
  'hash',
  'md5',
  'added',
  'modified',
  'opened',
  'favorite',
  'favorited',
  'revision',
  'page',
  'state',
  'indexed',
  'total',
  'deletedUntil',
  'document',
];

Future<void> _createClassroomTables(DatabaseExecutor d) async {
  await d.execute(
    'CREATE TABLE IF NOT EXISTS classroom_courses(courseId TEXT PRIMARY KEY,name TEXT NOT NULL,section TEXT NOT NULL DEFAULT \'\',teacherName TEXT NOT NULL DEFAULT \'\',courseState TEXT NOT NULL DEFAULT \'ACTIVE\',subjectId TEXT REFERENCES subjects(id) ON DELETE SET NULL,enabled INTEGER NOT NULL DEFAULT 0,firstSyncConfirmed INTEGER NOT NULL DEFAULT 0,lastSync INTEGER,status TEXT NOT NULL DEFAULT \'upToDate\',error TEXT)',
  );
  await d.execute(
    'CREATE TABLE IF NOT EXISTS remote_items(remoteFileId TEXT NOT NULL,courseId TEXT NOT NULL REFERENCES classroom_courses(courseId) ON DELETE CASCADE,sourceItemId TEXT NOT NULL,title TEXT NOT NULL,mimeType TEXT NOT NULL,modifiedTime INTEGER,md5Checksum TEXT,size INTEGER,localDocId TEXT,status TEXT NOT NULL,sourceKind TEXT NOT NULL,error TEXT,deletedByUser INTEGER NOT NULL DEFAULT 0,newFlag INTEGER NOT NULL DEFAULT 0,PRIMARY KEY(remoteFileId,courseId))',
  );
  await d.execute(
    'CREATE INDEX IF NOT EXISTS remote_local_doc ON remote_items(localDocId)',
  );
  await createClassroomHubTables(d);
}

Future<void> _createTimetableTables(DatabaseExecutor d) async {
  await d.execute(
    'CREATE TABLE IF NOT EXISTS timetable_terms(id TEXT PRIMARY KEY,name TEXT NOT NULL,startDay INTEGER,endDay INTEGER,active INTEGER NOT NULL DEFAULT 0,created INTEGER NOT NULL)',
  );
  await d.execute(
    "CREATE TABLE IF NOT EXISTS timetable_classes(id TEXT PRIMARY KEY,termId TEXT NOT NULL REFERENCES timetable_terms(id) ON DELETE CASCADE,subjectId TEXT REFERENCES subjects(id) ON DELETE SET NULL,title TEXT NOT NULL,room TEXT NOT NULL DEFAULT '',teacher TEXT NOT NULL DEFAULT '',day INTEGER NOT NULL,startMin INTEGER NOT NULL,endMin INTEGER NOT NULL,kind TEXT NOT NULL DEFAULT 'lecture',weeks TEXT NOT NULL DEFAULT 'all',sort INTEGER NOT NULL DEFAULT 0)",
  );
  await d.execute(
    'CREATE INDEX IF NOT EXISTS timetable_class_term ON timetable_classes(termId,day,startMin)',
  );
  await d.execute(
    "CREATE TABLE IF NOT EXISTS timetable_overrides(id TEXT PRIMARY KEY,classId TEXT NOT NULL REFERENCES timetable_classes(id) ON DELETE CASCADE,day INTEGER NOT NULL,action TEXT NOT NULL,room TEXT,startMin INTEGER,endMin INTEGER,UNIQUE(classId,day))",
  );
  await d.execute(
    "CREATE TABLE IF NOT EXISTS timetable_breaks(id TEXT PRIMARY KEY,termId TEXT NOT NULL REFERENCES timetable_terms(id) ON DELETE CASCADE,fromDay INTEGER NOT NULL,toDay INTEGER NOT NULL,label TEXT NOT NULL DEFAULT '')",
  );
}

class LibraryStore extends ChangeNotifier {
  final readerPreview = ReaderPreview();
  final Directory root;
  final DatabaseFactory factory;
  late final StorageCoordinator lock = StorageCoordinator(
    root,
    () => _generationId,
    factory: factory,
  );
  String? _generationId;
  final Map<String, StorageLease> _generationLeases = {};
  late Database db;
  late Directory generation;
  DataRow profile = {};
  DataRow settings = {};
  String origin = '';
  bool busy = false;
  LibraryStore(this.root, {DatabaseFactory? factory})
    : factory = factory ?? databaseFactory;

  static Future<LibraryStore> open({bool background = false}) async {
    final dir = await getApplicationSupportDirectory();
    final store = LibraryStore(Directory(p.join(dir.path, 'library')));
    await store.initialize(
      background: background,
      deferMaintenance: !background,
      acquisitionTimeout: background ? null : const Duration(seconds: 8),
    );
    return store;
  }

  bool get onboarded => profile['complete'] == true;
  String get theme => settings['theme'] as String? ?? 'system';
  String get motion => settings['motion'] as String? ?? 'system';
  File fileFor(String id) => File(p.join(generation.path, 'files', id));
  final ChangeNotifier subjectsNotifier = ChangeNotifier();
  final ChangeNotifier timetableNotifier = ChangeNotifier();
  final Map<String, ChangeNotifier> _itemNotifiers = {};

  ChangeNotifier itemNotifier(String id) =>
      _itemNotifiers.putIfAbsent(id, ChangeNotifier.new);

  void releaseItemNotifier(String id) {
    final notifier = _itemNotifiers[id];
    // A subscription owns one listener; another reader may share the notifier.
    // ignore: invalid_use_of_protected_member
    if (notifier != null && !notifier.hasListeners) {
      _itemNotifiers.remove(id);
      notifier.dispose();
    }
  }

  void notifyItemChanged(String id) {
    _itemNotifiers[id]?.notifyListeners();
  }

  void notifySubjectsChanged() {
    subjectsNotifier.notifyListeners();
  }

  void notifyTimetableChanged() {
    timetableNotifier.notifyListeners();
  }

  int dataRevision = 0;
  StoreChange? lastChange;
  void changed({StoreChangeDomain domain = StoreChangeDomain.library}) {
    lastChange = StoreChange(domain, ++dataRevision, generation.path);
    notifyListeners();
    if (domain == StoreChangeDomain.library ||
        domain == StoreChangeDomain.generation) {
      subjectsNotifier.notifyListeners();
    }
    if (domain == StoreChangeDomain.timetable ||
        domain == StoreChangeDomain.generation) {
      timetableNotifier.notifyListeners();
    }
  }

  Future<int> storageBytes() async {
    var total = 0;
    await for (final entity in root.list(recursive: true, followLinks: false)) {
      if (entity is File) total += await entity.length();
    }
    return total;
  }

  /// Opens the database and loads profile/settings. When [background] is true
  /// (headless worker), startup maintenance is skipped: trash purge, temp and
  /// stray-file cleanup would race the foreground app, and a missing library
  /// must not be created or recovered here.
  Future<void> initialize({
    bool background = false,
    bool deferMaintenance = false,
    Duration? acquisitionTimeout,
  }) => lock.synchronized(() async {
    await root.create(recursive: true);
    final pointer = File(p.join(root.path, 'active'));
    if (background && !await pointer.exists()) {
      throw const FormatException('No library has been created yet.');
    }
    final id = await pointer.exists()
        ? (await pointer.readAsString()).trim()
        : uuid.v4();
    if (!RegExp(r'^[a-f0-9-]{36}$').hasMatch(id)) {
      throw const FormatException(
        'Library recovery is required. Original data has been retained.',
      );
    }
    generation = Directory(p.join(root.path, 'generations', id));
    _generationId = id;
    if (await pointer.exists() &&
        !await File(p.join(generation.path, 'library.db')).exists()) {
      throw const FormatException(
        'Library files are missing. Restore a backup; original data has not been reset.',
      );
    }
    await Directory(p.join(generation.path, 'files')).create(recursive: true);
    final databaseFile = File(p.join(generation.path, 'library.db'));
    if (await databaseFile.exists()) {
      final recovery = Directory(p.join(root.path, 'recovery', id));
      if (!await File(p.join(recovery.path, 'verified')).exists()) {
        await recovery.create(recursive: true);
        for (final suffix in ['', '-wal', '-shm']) {
          final source = File('${databaseFile.path}$suffix');
          if (await source.exists()) {
            final copy = await source.copy(
              p.join(recovery.path, 'library.db$suffix'),
            );
            if ((await sha256.bind(source.openRead()).first).toString() !=
                (await sha256.bind(copy.openRead()).first).toString()) {
              throw const FileSystemException(
                'Recovery copy verification failed.',
              );
            }
          }
        }
        final recovered = await factory.openDatabase(
          p.join(recovery.path, 'library.db'),
          options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
        );
        try {
          if ((await recovered.rawQuery(
                'PRAGMA integrity_check',
              )).single.values.single !=
              'ok') {
            throw const FormatException(
              'Recovery database failed integrity verification.',
            );
          }
        } finally {
          await recovered.close();
        }
        await File(
          p.join(recovery.path, 'verified'),
        ).writeAsString('SHA-256 and SQLite integrity verified', flush: true);
      }
    }
    db = await openDatabaseAt(generation);
    origin = await value('origin') as String? ?? uuid.v4();
    await _putValue('origin', origin);
    profile = Map<String, Object?>.from(await value('profile') as Map? ?? {});
    settings = Map<String, Object?>.from(await value('settings') as Map? ?? {});
    if (!await pointer.exists()) await publishPointer(id);
    if (background) {
      await retainGeneration(generation);
      return;
    }
    await db.update('materials', {
      'state': 'queued',
    }, where: "state='indexing'");
    await _purgeDeleted(pruneSearch: !deferMaintenance);
    await Directory(p.join(root.path, 'temporary')).create(recursive: true);
    try {
      await StorageRetention(root).collect(active: id, db: db);
    } on FileSystemException {
      debugPrint('Storage reclamation deferred until the next launch.');
    }
    await retainGeneration(generation);
  }, acquisitionTimeout: acquisitionTimeout);

  /// Remove legacy orphan search rows after the library can be displayed.
  Future<void> runStartupMaintenance() => lock.synchronized(_pruneSearchRows);

  Future<Database> openDatabaseAt(Directory directory) => factory.openDatabase(
    p.join(directory.path, 'library.db'),
    options: OpenDatabaseOptions(
      singleInstance: false,
      version: 9,
      onUpgrade: (d, old, _) async {
        Future<void> addColumn(
          String table,
          String name,
          String declaration,
        ) async {
          final tables = await d.rawQuery(
            "SELECT name FROM sqlite_master WHERE type='table' AND name=?",
            [table],
          );
          if (tables.isEmpty) return;
          final columns = await d.rawQuery('PRAGMA table_info($table)');
          if (!columns.any((row) => row['name'] == name)) {
            await d.execute('ALTER TABLE $table ADD COLUMN $name $declaration');
          }
        }

        if (old < 7) await addColumn('materials', 'md5', 'TEXT');
        if (old < 6) {
          await addColumn(
            'classroom_courses',
            'teacherName',
            "TEXT NOT NULL DEFAULT ''",
          );
          await addColumn(
            'classroom_courses',
            'courseState',
            "TEXT NOT NULL DEFAULT 'ACTIVE'",
          );
        }
        await createOwnedTables(d);
        if (old < 5) await _createTimetableTables(d);
        if (old < 4) await _createClassroomTables(d);
        if (old < 3) {
          await d.execute(
            "ALTER TABLE materials ADD COLUMN document TEXT NOT NULL DEFAULT '{}'",
          );
        }
        if (old < 2) {
          await d.execute(
            "ALTER TABLE subjects ADD COLUMN cover TEXT NOT NULL DEFAULT 'paper'",
          );
        }
        await _createClassroomTables(d);
      },
      onConfigure: (d) async {
        await d.execute('PRAGMA foreign_keys=ON');
        await d.rawQuery('PRAGMA journal_mode=WAL');
      },
      onCreate: (d, _) async {
        await d.execute(
          'CREATE TABLE meta(key TEXT PRIMARY KEY,value TEXT NOT NULL)',
        );
        await d.execute(
          'CREATE TABLE subjects(id TEXT PRIMARY KEY,name TEXT NOT NULL,semester TEXT NOT NULL DEFAULT \'\',normalized TEXT NOT NULL,sort INTEGER NOT NULL,cover TEXT NOT NULL DEFAULT \'paper\',UNIQUE(normalized,semester))',
        );
        await d.execute(
          'CREATE TABLE materials(id TEXT PRIMARY KEY,subjectId TEXT NOT NULL REFERENCES subjects(id),type TEXT NOT NULL CHECK(type IN (\'pdf\',\'image\',\'note\')),title TEXT NOT NULL,filename TEXT NOT NULL,details TEXT NOT NULL,body TEXT NOT NULL,fileId TEXT,size INTEGER NOT NULL,hash TEXT NOT NULL,md5 TEXT,added INTEGER NOT NULL,modified INTEGER NOT NULL,opened INTEGER,favorite INTEGER NOT NULL DEFAULT 0,favorited INTEGER,revision INTEGER NOT NULL DEFAULT 1,page INTEGER NOT NULL DEFAULT 1,state TEXT NOT NULL,indexed INTEGER NOT NULL DEFAULT 0,total INTEGER NOT NULL DEFAULT 0,deletedUntil INTEGER,document TEXT NOT NULL DEFAULT \'{}\')',
        );
        await d.execute(
          'CREATE INDEX material_subject ON materials(subjectId,deletedUntil,added)',
        );
        await d.execute('CREATE INDEX material_hash ON materials(hash)');
        await d.execute(
          'CREATE TABLE pages(materialId TEXT NOT NULL REFERENCES materials(id) ON DELETE CASCADE,page INTEGER NOT NULL,text TEXT NOT NULL,PRIMARY KEY(materialId,page))',
        );
        await d.execute(
          'CREATE TABLE tokens(token TEXT NOT NULL,materialId TEXT NOT NULL REFERENCES materials(id) ON DELETE CASCADE,page INTEGER NOT NULL,field TEXT NOT NULL,PRIMARY KEY(token,materialId,page,field)) WITHOUT ROWID',
        );
        await d.execute(
          'CREATE INDEX token_material ON tokens(materialId,page)',
        );
        await d.execute(
          'CREATE TABLE provenance(sourceKey TEXT PRIMARY KEY,localId TEXT NOT NULL REFERENCES materials(id) ON DELETE CASCADE,payloadHash TEXT NOT NULL)',
        );
        await _createClassroomTables(d);
        await _createTimetableTables(d);
        await createOwnedTables(d);
      },
    ),
  );

  Future<void> publishPointer(String id) async {
    final current = File(p.join(root.path, 'active'));
    if (await current.exists()) {
      final previous = (await current.readAsString()).trim();
      if (previous != id && RegExp(r'^[a-f0-9-]{36}$').hasMatch(previous)) {
        final rollback = File(p.join(root.path, 'rollback.next'));
        await rollback.writeAsString(previous, flush: true);
        await rollback.rename(p.join(root.path, 'rollback'));
      }
    }
    final temp = File(p.join(root.path, 'active.next'));
    await temp.writeAsString(id, flush: true);
    await temp.rename(p.join(root.path, 'active'));
    _generationId = id;
  }

  Future<Object?> value(String key) async {
    final rows = await db.query('meta', where: 'key=?', whereArgs: [key]);
    return rows.isEmpty ? null : jsonDecode(rows.first['value'] as String);
  }

  /// A store owns its connection; background shutdown never closes the UI's.
  Future<void> close() async {
    readerPreview.clear();
    await lock.drain();
    try {
      await db.close();
    } finally {
      for (final lease in _generationLeases.values) {
        await lease.release();
      }
      _generationLeases.clear();
    }
  }

  /// File paths may outlive a database generation (PDF/image readers and
  /// extraction workers). Pin every exposed generation until its store closes.
  /// The next foreground launch reclaims generations whose processes exited.
  Future<void> retainGeneration(Directory directory) async {
    final id = p.basename(directory.path);
    if (!_generationLeases.containsKey(id)) {
      _generationLeases[id] = await StorageLease.generation(root, id);
    }
  }

  Future<MaterialItem?> materialWithHash(String hash, {String? type}) async {
    final rows = await db.rawQuery(
      'SELECT m.*,s.name AS subjectName FROM materials m JOIN subjects s ON s.id=m.subjectId WHERE m.hash=? AND m.deletedUntil IS NULL ${type == null ? '' : 'AND m.type=?'} ORDER BY m.id LIMIT 1',
      [hash, ?type],
    );
    return rows.isEmpty ? null : MaterialItem(rows.single);
  }

  /// Search previews can be hundreds of pages apart. Use the composite
  /// primary key to read just this group, in one database round trip.
  Future<Map<int, String>> matchingPageTexts(String id, List<int> pages) async {
    if (pages.isEmpty) return const {};
    final placeholders = List.filled(pages.length, '?').join(',');
    final rows = await db.query(
      'pages',
      columns: ['page', 'text'],
      where: 'materialId=? AND page IN ($placeholders)',
      whereArgs: [id, ...pages],
    );
    return {for (final row in rows) row['page'] as int: row['text'] as String};
  }

  Future<List<DataRow>> pageTexts(String id, {int? limit, int? offset}) =>
      db.query(
        'pages',
        columns: ['page', 'text'],
        where: 'materialId=?',
        whereArgs: [id],
        orderBy: 'page',
        limit: limit,
        offset: offset,
      );

  Future<IndexProgress> indexProgress({required int limit}) async {
    const filter = "deletedUntil IS NULL AND type != 'note'";
    final batch = db.batch()
      ..rawQuery('''
        SELECT COUNT(*) AS total,
          COUNT(CASE WHEN state IN ('complete','partial','unreadable') THEN 1 END) AS done,
          COUNT(CASE WHEN state IN ('queued','indexing') THEN 1 END) AS pending
        FROM materials WHERE $filter
      ''')
      ..query(
        'materials',
        columns: [
          'id',
          'subjectId',
          'title',
          'type',
          'state',
          'indexed',
          'total',
          'added',
        ],
        where: filter,
        orderBy: 'added DESC, id',
        limit: limit,
      );
    final results = await batch.commit();
    final counts = (results.first as List).first as DataRow;
    return (
      total: counts['total'] as int,
      done: counts['done'] as int,
      pending: counts['pending'] as int,
      files: (results.last as List)
          .cast<DataRow>()
          .map(MaterialItem.new)
          .toList(),
    );
  }

  Future<List<DataRow>> storageTotals() => db.rawQuery(
    'SELECT type,COUNT(*) AS count,COALESCE(SUM(size),0) AS bytes FROM materials WHERE deletedUntil IS NULL GROUP BY type',
  );

  Future<void> rebuildIndex() => lock.synchronized(() async {
    await db.transaction((tx) async {
      await tx.delete(
        'pages',
        where: "materialId IN (SELECT id FROM materials WHERE type!='note')",
      );
      await tx.delete('page_extractions');
      await tx.delete(
        'tokens',
        where:
            "page>0 AND materialId IN (SELECT id FROM materials WHERE type!='note')",
      );
      await tx.update('materials', {
        'state': 'queued',
        'indexed': 0,
        'total': 0,
      }, where: "type!='note' AND deletedUntil IS NULL");
    });
    changed();
  });

  Future<void> refreshSettings() async {
    await StorageCoordinator(
      root,
      () => null,
      factory: factory,
    ).synchronized(() async {
      final active = (await File(
        p.join(root.path, 'active'),
      ).readAsString()).trim();
      if (active != _generationId) {
        if (!RegExp(r'^[a-f0-9-]{36}$').hasMatch(active)) {
          throw const FormatException(
            'Library pointer is invalid. Data retained.',
          );
        }
        final next = Directory(p.join(root.path, 'generations', active));
        final connection = await openDatabaseAt(next);
        await retainGeneration(next);
        final old = db;
        db = connection;
        readerPreview.clear();
        generation = next;
        _generationId = active;
        await old.close();
        origin = await value('origin') as String;
      }
      settings = Map<String, Object?>.from(
        await value('settings') as Map? ?? {},
      );
      profile = Map<String, Object?>.from(await value('profile') as Map? ?? {});
    });
    // Other engines can commit library, timetable and item changes while this
    // store is paused, including publishing an entirely new generation. Refresh
    // every retained query/subscription, not just listeners for preferences.
    changed(domain: StoreChangeDomain.generation);
    for (final id in _itemNotifiers.keys.toList()) {
      notifyItemChanged(id);
    }
  }

  Future<void> putValue(
    String key,
    Object? value, [
    DatabaseExecutor? executor,
  ]) => executor != null
      ? _putValue(key, value, executor)
      : lock.synchronized(() => _putValue(key, value));

  Future<void> _putValue(
    String key,
    Object? value, [
    DatabaseExecutor? executor,
  ]) => (executor ?? db)
      .insert('meta', {
        'key': key,
        'value': jsonEncode(value),
      }, conflictAlgorithm: ConflictAlgorithm.replace)
      .then((_) {});

  /// Removes a stored value.
  ///
  /// Drafts are removed rather than blanked, so an emptied note never
  /// shadows the saved one when the editor is reopened (M6).
  Future<void> removeValue(String key) => lock.synchronized(() async {
    await db.delete('meta', where: 'key=?', whereArgs: [key]);
  });

  Future<void> saveProfile(
    DataRow data, {
    List<String> starterSubjects = const [],
  }) => lock.synchronized(() async {
    final name = (data['name'] as String? ?? '').trim();
    if (name.length > 60) {
      throw const FormatException('Name must be 60 characters or fewer.');
    }
    data['name'] = name;
    if ((data['degree'] as String? ?? '').length > 80 ||
        (data['semester'] as String? ?? '').length > 40) {
      throw const FormatException('Your optional details are too long.');
    }
    profile = await db.transaction((tx) async {
      if (starterSubjects.isNotEmpty) {
        final names = (await tx.query(
          'subjects',
          columns: ['normalized'],
        )).map((row) => row['normalized']).toSet();
        var sort = Sqflite.firstIntValue(
          await tx.rawQuery('SELECT COALESCE(MAX(sort),-1)+1 FROM subjects'),
        )!;
        for (final raw in starterSubjects) {
          final title = requiredText(raw, 'Subject name', 120);
          final normalized = normalize(title);
          if (!names.add(normalized)) continue;
          await tx.insert('subjects', {
            'id': uuid.v4(),
            'name': title,
            'normalized': normalized,
            'semester': '',
            'cover': 'paper',
            'sort': sort++,
          });
        }
      }
      final rows = await tx.query(
        'meta',
        where: 'key=?',
        whereArgs: ['profile'],
      );
      final current = rows.isEmpty
          ? <String, Object?>{}
          : Map<String, Object?>.from(
              jsonDecode(rows.single['value'] as String) as Map,
            );
      current.addAll(data);
      await _putValue('profile', current, tx);
      return current;
    });
    changed();
  });
  Future<void> setSetting(String key, Object? val, {bool notify = true}) =>
      setSettings({key: val}, notify: notify);

  Future<void> setSettings(Map<String, Object?> patch, {bool notify = true}) =>
      lock.synchronized(() async {
        settings = await SettingsRepository(db).update(patch);
        if (notify) {
          changed(
            domain: patch.keys.any((key) => key.startsWith('timetable'))
                ? StoreChangeDomain.timetable
                : StoreChangeDomain.settings,
          );
        }
      });

  Future<List<Subject>> subjects() async => (await db.rawQuery(
    'SELECT s.*,COUNT(m.id) AS count,SUM(CASE WHEN m.type=\'note\' THEN 1 ELSE 0 END) AS noteCount,(SELECT COUNT(*) FROM remote_items r WHERE r.localDocId IN (SELECT id FROM materials WHERE subjectId=s.id AND deletedUntil IS NULL) AND r.newFlag=1) AS newCount FROM subjects s LEFT JOIN materials m ON m.subjectId=s.id AND m.deletedUntil IS NULL GROUP BY s.id ORDER BY ${settings['subjectSort'] != 'alphabetical' ? 's.sort' : 's.normalized,s.semester'},s.id',
  )).map(Subject.new).toList();
  Future<String> saveSubject(
    String name, {
    String semester = '',
    String cover = 'paper',
    String? id,
  }) => lock.synchronized(() async {
    name = requiredText(name, 'Subject name', 120);
    if (!['paper', 'ink', 'orange'].contains(cover)) {
      throw const FormatException('Choose a valid book cover.');
    }
    semester = semester.trim();
    if (semester.length > 40) {
      throw const FormatException('Semester must be 40 characters or fewer.');
    }
    final existing = await db.query(
      'subjects',
      where: 'normalized=? AND semester=?',
      whereArgs: [normalize(name), normalize(semester)],
    );
    if (existing.any((s) => s['id'] != id)) {
      throw const FormatException(
        'That subject already exists. Use a different name or semester.',
      );
    }
    final subjectId = id ?? uuid.v4();
    if (id == null) {
      final count = Sqflite.firstIntValue(
        await db.rawQuery('SELECT COALESCE(MAX(sort),-1)+1 FROM subjects'),
      )!;
      await db.insert('subjects', {
        'id': subjectId,
        'name': name,
        'semester': normalize(semester),
        'normalized': normalize(name),
        'sort': count,
        'cover': cover,
      });
    } else {
      await db.transaction((tx) async {
        await tx.update(
          'subjects',
          {
            'name': name,
            'cover': cover,
            'semester': normalize(semester),
            'normalized': normalize(name),
          },
          where: 'id=?',
          whereArgs: [id],
        );
        final items = await tx.query(
          'materials',
          where: 'subjectId=?',
          whereArgs: [id],
        );
        for (final item in items) {
          await indexMetadata(tx, item, name);
        }
      });
    }
    changed();
    return subjectId;
  });
  Future<void> reorderSubjects(List<String> ids) => lock.synchronized(() async {
    final actual = (await subjects()).map((s) => s.id).toSet();
    if (ids.length != actual.length ||
        ids.toSet().length != actual.length ||
        !actual.containsAll(ids)) {
      throw const FormatException('Subject order changed. Try again.');
    }
    final committedSettings = await db.transaction((tx) async {
      for (var i = 0; i < ids.length; i++) {
        await tx.update(
          'subjects',
          {'sort': i},
          where: 'id=?',
          whereArgs: [ids[i]],
        );
      }
      return SettingsRepository(db).updateIn(tx, {'subjectSort': 'manual'});
    });
    settings = committedSettings;
    changed();
  });

  /// The materials of a subject (or the whole library).
  ///
  /// [verifyFiles] asks the disk whether each file is still there. It is on
  /// by default because callers that render a single item need the truth.
  /// Lists pass `false` and probe the disk afterwards with
  /// [missingFileIds], so a slow card can never hold the list hostage (L2).
  Future<List<MaterialItem>> materials({
    String? subjectId,
    String? type,
    bool favorites = false,
    int limit = 60,
    int offset = 0,
    String sort = 'added',
    String titleQuery = '',
    bool verifyFiles = true,
  }) async {
    // The trash is emptied when it is due, before the list is read (L9).
    await collect();
    final rows = await MaterialQueries(db).page(
      subjectId: subjectId,
      type: type,
      favorites: favorites,
      limit: limit,
      offset: offset,
      sort: sort,
      titleQuery: titleQuery,
    );
    if (!verifyFiles) {
      return rows
          .map((r) => MaterialItem(Map<String, Object?>.from(r)))
          .toList();
    }
    return Future.wait(
      rows.map((r) async {
        final data = Map<String, Object?>.from(r);
        if (data['fileId'] != null &&
            !await fileFor(data['fileId'] as String).exists()) {
          data['state'] = 'missing';
        }
        return MaterialItem(data);
      }),
    );
  }

  /// Ids of the items whose file has disappeared from this device.
  ///
  /// Meant to run *after* the list is on screen: the answer only changes a
  /// row's label, so it must never sit in front of the first frame (L2).
  Future<Set<String>> missingFileIds(Iterable<MaterialItem> items) async {
    final pending = items.where((i) => i.fileId != null).toList();
    final missing = <String>{};
    // Small batches: hundreds of parallel stat calls starve the disk the
    // rest of the app is using.
    for (var begin = 0; begin < pending.length; begin += 24) {
      final batch = pending.skip(begin).take(24).toList();
      final gone = await Future.wait(
        batch.map((item) async {
          final exists = await fileFor(item.fileId!).exists();
          return exists ? null : item.id;
        }),
      );
      for (final id in gone) {
        if (id != null) missing.add(id);
      }
    }
    return missing;
  }

  Future<List<MaterialItem>> importedItems(Iterable<String> ids) async {
    final keys = ids.toSet().toList();
    if (keys.isEmpty) return const [];
    final marks = List.filled(keys.length, '?').join(',');
    final rows = await db.rawQuery(
      'SELECT m.*, s.name AS subjectName FROM materials m '
      'JOIN subjects s ON s.id=m.subjectId '
      'WHERE m.deletedUntil IS NULL AND m.id IN ($marks) ORDER BY m.added DESC, m.id',
      keys,
    );
    return rows.map(MaterialItem.new).toList();
  }

  Future<MaterialItem?> item(String id) async {
    final rows = await db.rawQuery(
      'SELECT m.*,s.name AS subjectName,EXISTS(SELECT 1 FROM remote_items r WHERE r.localDocId=m.id AND r.newFlag=1) AS syncNew FROM materials m JOIN subjects s ON s.id=m.subjectId WHERE m.id=? AND m.deletedUntil IS NULL',
      [id],
    );
    return rows.isEmpty ? null : MaterialItem(rows.first);
  }

  /// Counts every live item, or only the ones the text indexer still owes.
  ///
  /// "Pending" means queued or in flight. A failed item is not pending: it
  /// will never finish on its own, so it gets its own count and its own
  /// retry (L3/X7).
  Future<int> count({bool pending = false}) async =>
      Sqflite.firstIntValue(
        await db.rawQuery(
          'SELECT COUNT(*) FROM materials WHERE deletedUntil IS NULL ${pending ? "AND state IN ('queued','indexing')" : ''}',
        ),
      ) ??
      0;

  /// The live split between work in progress and work that gave up.
  Future<IndexStatus> indexStatus() async {
    final row = (await db.rawQuery(
      'SELECT COALESCE(SUM(CASE WHEN state IN (\'queued\',\'indexing\') THEN 1 ELSE 0 END),0) AS waiting,'
      'COALESCE(SUM(CASE WHEN state=\'failed\' THEN 1 ELSE 0 END),0) AS failed'
      ' FROM materials WHERE deletedUntil IS NULL',
    )).first;
    return IndexStatus(
      waiting: row['waiting'] as int? ?? 0,
      failed: row['failed'] as int? ?? 0,
    );
  }

  /// Puts every failed item back on the queue in one commit.
  ///
  /// The retry is the user's answer to a failure, so it must be one action
  /// and one notification rather than a loop of per-item writes (L3/X7).
  Future<int> requeueFailed() async {
    final count = await lock.synchronized(() async {
      final updated = await db.update('materials', {
        'state': 'queued',
        'indexed': 0,
      }, where: "state='failed' AND deletedUntil IS NULL");
      if (updated > 0) changed();
      return updated;
    });
    return count;
  }

  Future<void> checkSubject(DatabaseExecutor tx, String subject) async {
    if ((await tx.query(
      'subjects',
      where: 'id=?',
      whereArgs: [subject],
    )).isEmpty) {
      throw const FormatException('Choose an existing subject before saving.');
    }
  }

  Future<void> indexMetadata(
    DatabaseExecutor tx,
    DataRow item, [
    String? subject,
  ]) async {
    final id = item['id'] as String;
    await tx.delete(
      'tokens',
      where: 'materialId=? AND page=0',
      whereArgs: [id],
    );
    subject ??=
        (await tx.query(
              'subjects',
              where: 'id=?',
              whereArgs: [item['subjectId']],
            )).first['name']
            as String;
    final fields = {
      'title': item['title'],
      'filename': item['filename'],
      'details': item['details'],
      'subject': subject,
      'note': item['body'],
    };
    final batch = tx.batch();
    for (final entry in fields.entries) {
      for (final token in words(entry.value as String? ?? '').toSet()) {
        batch.insert('tokens', {
          'token': token,
          'materialId': id,
          'page': 0,
          'field': entry.key,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
    }
    await batch.commit(noResult: true);
  }

  Future<String> saveNote({
    String? id,
    String? newDraftId,
    required String subjectId,
    required String title,
    required String body,
    String details = '',
    String document = '{}',
  }) => lock.synchronized(() async {
    title = requiredText(title, 'Title', 80);
    if (body.characters.length > 20000) {
      throw const FormatException('Note must be 20,000 characters or fewer.');
    }
    validateNoteDocument(document, body);
    if (details.length > 2000) {
      throw const FormatException('Details must be 2,000 characters or fewer.');
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    final existing = id == null ? null : await item(id);
    if (id != null && existing == null) {
      throw const FormatException('This note is no longer in the library.');
    }
    final data = <String, Object?>{
      ...?(existing?.data),
      'id': id ?? uuid.v4(),
      'subjectId': subjectId,
      'type': 'note',
      'title': title,
      'filename': '',
      'details': details.trim(),
      'document': document,
      'body': body,
      'fileId': null,
      'size': utf8.encode(body).length,
      'hash': sha256.convert(utf8.encode(body)).toString(),
      'added': existing?.added ?? now,
      'modified': now,
      'opened': existing?.data['opened'],
      'favorite': existing?.favorite == true ? 1 : 0,
      'favorited': existing?.data['favorited'],
      'revision': (existing?.data['revision'] as int? ?? 0) + 1,
      'page': 1,
      'state': 'complete',
      'indexed': 1,
      'total': 1,
      'deletedUntil': null,
    };
    data.remove('subjectName');
    data.remove('syncNew');
    await db.transaction((tx) async {
      await checkSubject(tx, subjectId);
      if (existing == null) {
        await tx.insert('materials', data);
      } else {
        await tx.update('materials', data, where: 'id=?', whereArgs: [id]);
      }
      await indexMetadata(tx, data);
      if (id != null || newDraftId != null) {
        await tx.delete(
          'meta',
          where: 'key=?',
          whereArgs: [id != null ? 'draft:$id' : 'draft:new:$newDraftId'],
        );
      }
    });
    changed();
    return data['id'] as String;
  });

  Future<String?> importFile(
    IncomingFile source, {
    required String subjectId,
    required String title,
    String details = '',
    bool keepDuplicate = false,
    bool replaceDuplicate = false,
    String? digest,
    String? relinkId,
    String? operationId,
    Future<void> Function()? validateCommit,
  }) => lock.synchronized(() async {
    await validateCommit?.call();
    final relinking = relinkId == null ? null : await item(relinkId);
    if (relinkId != null &&
        (relinking == null || relinking.type != source.type)) {
      throw const FormatException(
        'The material was removed or its type changed.',
      );
    }
    await checkSubject(db, subjectId);
    if (!['pdf', 'image'].contains(source.type)) {
      throw const FormatException('Choose a PDF, PNG, JPEG, or WebP image.');
    }
    if (source.type == 'image') {
      title = requiredText(title, 'Image title', 80);
    } else {
      title = title.trim().isEmpty
          ? limited(source.name, 80)
          : requiredText(title, 'Title', 80);
    }
    if (details.length > 2000) {
      throw const FormatException('Details must be 2,000 characters or fewer.');
    }
    final file = File(source.path);
    final size = await file.length();
    if (size > 250 * 1024 * 1024 || size == 0) {
      throw const FormatException(
        'Choose a nonempty file smaller than 250 MB.',
      );
    }
    final header = await file.open();
    final signature = await header.read(16);
    await header.close();
    final pdf =
        signature.length >= 5 &&
        ascii.decode(signature.sublist(0, 5), allowInvalid: true) == '%PDF-';
    final image =
        signature.length >= 12 &&
        ((signature[0] == 0x89 &&
                signature[1] == 0x50 &&
                signature[2] == 0x4e &&
                signature[3] == 0x47) ||
            (signature[0] == 0xff &&
                signature[1] == 0xd8 &&
                signature[2] == 0xff) ||
            (ascii.decode(signature.sublist(0, 4), allowInvalid: true) ==
                    'RIFF' &&
                ascii.decode(signature.sublist(8, 12), allowInvalid: true) ==
                    'WEBP'));
    if ((source.type == 'pdf' && !pdf) || (source.type == 'image' && !image)) {
      throw const FormatException('This file is not a supported PDF or image.');
    }
    // A caller may pass a digest it already computed during duplicate
    // inspection; it is still re-verified against the copied file below.
    digest ??= (await sha256.bind(file.openRead()).first).toString();
    if (operationId != null) {
      if (!RegExp(r'^[a-f0-9-]{36}$').hasMatch(operationId) ||
          relinkId != null) {
        throw const FormatException('Invalid import operation identity.');
      }
      final prior = await db.query(
        'materials',
        where: 'id=?',
        whereArgs: [operationId],
      );
      if (prior.isNotEmpty) {
        if (prior.single['hash'] != digest ||
            prior.single['subjectId'] != subjectId ||
            prior.single['deletedUntil'] != null) {
          throw const FormatException(
            'This import operation has already committed different content.',
          );
        }
        return operationId;
      }
    }
    final duplicates = await db.query(
      'materials',
      where: 'hash=? AND deletedUntil IS NULL',
      whereArgs: [digest],
      limit: 1,
    );
    if (duplicates.isNotEmpty && replaceDuplicate) {
      final current = duplicates.first;
      await db.transaction((tx) async {
        final data = {
          ...current,
          'title': title,
          'filename': source.name,
          'details': details.trim(),
          'revision': (current['revision'] as int) + 1,
          'modified': DateTime.now().millisecondsSinceEpoch,
        };
        await tx.update(
          'materials',
          data,
          where: 'id=?',
          whereArgs: [current['id']],
        );
        await indexMetadata(tx, data);
      });
      changed();
      return current['id'] as String;
    }
    if (duplicates.isNotEmpty && !keepDuplicate) return null;
    if (Platform.isAndroid) {
      try {
        if (source.type == 'pdf') {
          await pdfrxFlutterInitialize();
          final document = await PdfDocument.openFile(file.path);
          try {
            if (document.pages.isEmpty) {
              throw const FormatException('This PDF has no pages.');
            }
          } finally {
            await document.dispose();
          }
        } else {
          final buffer = await ui.ImmutableBuffer.fromFilePath(file.path);
          ui.ImageDescriptor? descriptor;
          ui.Codec? codec;
          try {
            descriptor = await ui.ImageDescriptor.encoded(buffer);
            if (descriptor.width * descriptor.height > 100000000) {
              throw const FormatException(
                'This image is too large to read safely.',
              );
            }
            codec = await descriptor.instantiateCodec(
              targetWidth: 1,
              targetHeight: 1,
            );
            (await codec.getNextFrame()).image.dispose();
          } finally {
            codec?.dispose();
            descriptor?.dispose();
            buffer.dispose();
          }
        }
      } on PdfPasswordException {
        // Passwords are requested only when opening; the encrypted copy remains local.
      } catch (_) {
        throw const FormatException(
          'This file is damaged or uses an unsupported format. It has not been saved. Other selected files can still be imported.',
        );
      }
    }
    final id = relinkId ?? operationId ?? uuid.v4();
    final fileId = uuid.v4();
    final staged = fileFor('$fileId.part');
    try {
      final sink = staged.openWrite();
      await sink.addStream(file.openRead());
      await sink.flush();
      await sink.close();
      if (await staged.length() != size ||
          (await sha256.bind(staged.openRead()).first).toString() != digest) {
        throw const FormatException(
          'The copy could not be verified. Select the file again.',
        );
      }
      // The hash Google Drive reports, kept beside the material so a
      // Classroom preview can recognise this file without reading the
      // library again (CS3).
      final md5Digest = (await md5.bind(staged.openRead()).first).toString();
      final handle = await staged.open(mode: FileMode.append);
      await handle.flush();
      await handle.close();
      await staged.rename(fileFor(fileId).path);
      final now = DateTime.now().millisecondsSinceEpoch;
      final data = <String, Object?>{
        'id': id,
        'subjectId': subjectId,
        'type': source.type,
        'title': title,
        'filename': source.name,
        'details': details.trim(),
        'body': '',
        'fileId': fileId,
        'size': size,
        'hash': digest,
        'md5': md5Digest,
        'added': now,
        'modified': now,
        'opened': null,
        'favorite': 0,
        'favorited': null,
        'revision': 1,
        'page': 1,
        'state': 'queued',
        'indexed': 0,
        'total': 0,
        'deletedUntil': null,
      };
      await validateCommit?.call();
      await db.transaction((tx) async {
        if (relinking == null) {
          await tx.insert('materials', data);
        } else {
          final replacement =
              {
                  ...relinking.data,
                  for (final key in [
                    'fileId',
                    'size',
                    'hash',
                    'md5',
                    'filename',
                    'state',
                    'indexed',
                    'total',
                    'page',
                    'modified',
                  ])
                    key: data[key],
                  'revision': (relinking.data['revision'] as int) + 1,
                }
                ..remove('subjectName')
                ..remove('syncNew');
          await tx.update(
            'materials',
            replacement,
            where: 'id=? AND deletedUntil IS NULL',
            whereArgs: [id],
          );
          await tx.delete('pages', where: 'materialId=?', whereArgs: [id]);
          await tx.delete(
            'page_extractions',
            where: 'materialId=?',
            whereArgs: [id],
          );
          await tx.delete('tokens', where: 'materialId=?', whereArgs: [id]);
          data.addAll(replacement);
        }
        await indexMetadata(tx, data);
      });
      notifyItemChanged(id);
      changed();
      return id;
    } catch (_) {
      if (await staged.exists()) await staged.delete();
      if (await fileFor(fileId).exists()) await fileFor(fileId).delete();
      rethrow;
    }
  });

  /// Copies a material into another subject.
  ///
  /// The file bytes are copied as well, so removing either copy leaves the
  /// other untouched. This is how a Classroom file that is already in the
  /// library still ends up in the course subject (CS1).
  Future<String> copyMaterial(String id, String subjectId) =>
      _copyMaterial(id, subjectId);
  Future<String> _copyMaterial(
    String id,
    String subjectId, {
    bool reuse = false,
    Future<void> Function()? validateCommit,
  }) => lock.synchronized(() async {
    await validateCommit?.call();
    final original = await item(id);
    if (original == null) {
      throw const FormatException('This material is no longer in the library.');
    }
    await checkSubject(db, subjectId);
    if (reuse) {
      final existing = await db.query(
        'materials',
        columns: ['id'],
        where: 'subjectId=? AND hash=? AND type=? AND deletedUntil IS NULL',
        whereArgs: [subjectId, original.hash, original.type],
        limit: 1,
      );
      if (existing.isNotEmpty) return existing.first['id'] as String;
    }
    var fileId = original.fileId;
    if (fileId != null) {
      final source = fileFor(fileId);
      if (!await source.exists()) {
        throw const FormatException(
          'The original file is unavailable. Relink it before copying.',
        );
      }
      final copy = uuid.v4();
      await source.copy(fileFor(copy).path);
      fileId = copy;
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    final note = original.type == 'note';
    final data = <String, Object?>{
      ...original.data,
      'id': uuid.v4(),
      'subjectId': subjectId,
      'fileId': fileId,
      'added': now,
      'modified': now,
      'revision': 1,
      'state': note ? 'complete' : 'queued',
      'indexed': note ? 1 : 0,
      'total': note ? 1 : 0,
      'page': 1,
      'deletedUntil': null,
    };
    data.remove('subjectName');
    data.remove('syncNew');
    await db.transaction((tx) async {
      await tx.insert('materials', data);
      await indexMetadata(tx, data);
    });
    changed();
    return data['id'] as String;
  });

  /// Check ownership inside the storage lock. A queued flush must never
  /// write through a restore, relink or newer open of this material.
  Future<void> saveReadingPage({
    required String id,
    required String? fileId,
    required String generationPath,
    required int opened,
    required int page,
  }) => lock.synchronized(() async {
    if (generation.path != generationPath) return;
    final count = await db.update(
      'materials',
      {'page': page},
      where:
          "id=? AND fileId ${fileId == null ? 'IS NULL' : '=?'} AND opened=? AND deletedUntil IS NULL AND page!=?",
      whereArgs: [id, ?fileId, opened, page],
    );
    if (count > 0) notifyItemChanged(id);
  });

  Future<void> clearReaderResume(
    String id,
    String generationPath,
    int opened,
  ) => lock.synchronized(() async {
    if (generation.path != generationPath || settings['resumeItem'] != id) {
      return;
    }
    final rows = await db.query(
      'materials',
      columns: ['opened'],
      where: 'id=?',
      whereArgs: [id],
    );
    if (rows.isNotEmpty && rows.first['opened'] != opened) return;
    settings = await SettingsRepository(db).update({'resumeItem': null});
  });

  Future<void> updateItem(String id, DataRow changes) =>
      lock.synchronized(() async {
        final current = await item(id);
        if (current == null) return;
        final allowed = {
          'title',
          'details',
          'subjectId',
          'favorite',
          'favorited',
          'page',
          'opened',
        };
        if (changes.keys.any((k) => !allowed.contains(k))) {
          throw const FormatException('Unsupported material edit.');
        }
        if (changes.containsKey('title')) {
          changes['title'] = requiredText(
            changes['title'] as String,
            'Title',
            80,
          );
        }
        if ((changes['details'] as String? ?? '').length > 2000) {
          throw const FormatException('Details are too long.');
        }
        if (changes.keys.every((key) => key == 'page' || key == 'opened')) {
          await db.update('materials', changes, where: 'id=?', whereArgs: [id]);
          notifyItemChanged(id);
          return;
        }
        final data = {
          ...current.data,
          ...changes,
          'modified': DateTime.now().millisecondsSinceEpoch,
          'revision': (current.data['revision'] as int) + 1,
        };
        data.remove('subjectName');
        data.remove('syncNew');
        await db.transaction((tx) async {
          await checkSubject(tx, data['subjectId'] as String);
          await tx.update('materials', data, where: 'id=?', whereArgs: [id]);
          await indexMetadata(tx, data);
        });
        notifyItemChanged(id);
        changed();
      });
  Future<MaterialItem> relink(String id, IncomingFile source) async {
    readerPreview.clear();
    final original = await item(id);
    if (original == null) throw const FormatException('This item was removed.');
    await importFile(
      source,
      subjectId: original.subjectId,
      title: original.title,
      keepDuplicate: true,
      relinkId: id,
    );
    return (await item(id))!;
  }

  Future<String> ensureMaterialInSubject(
    String id,
    String subjectId, {
    Future<void> Function()? validateCommit,
  }) =>
      _copyMaterial(id, subjectId, reuse: true, validateCommit: validateCommit);

  Future<void> toggleFavorite(MaterialItem item) => updateItem(item.id, {
    'favorite': item.favorite ? 0 : 1,
    'favorited': item.favorite ? null : DateTime.now().millisecondsSinceEpoch,
  });

  /// One commit and one notification for the entire selection.
  Future<void> bulkItems(
    List<String> ids, {
    String? subjectId,
    bool favorite = false,
    bool delete = false,
    bool undo = false,
  }) => lock.synchronized(() async {
    if (ids.isEmpty) return;
    if ([subjectId != null, favorite, delete, undo].where((v) => v).length !=
        1) {
      throw const FormatException('Choose one bulk action.');
    }
    if (delete) readerPreview.clear();
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.transaction((tx) async {
      if (subjectId != null) await checkSubject(tx, subjectId);
      for (final id in ids.toSet()) {
        if (delete || undo) {
          await tx.update(
            'materials',
            {'deletedUntil': delete ? now + 6000 : null},
            where: undo
                ? 'id=? AND deletedUntil>?'
                : 'id=? AND deletedUntil IS NULL',
            whereArgs: undo ? [id, now] : [id],
          );
          await tx.update(
            'remote_items',
            {'deletedByUser': delete ? 1 : 0, if (delete) 'newFlag': 0},
            where: 'localDocId=?',
            whereArgs: [id],
          );
          continue;
        }
        final rows = await tx.query(
          'materials',
          where: 'id=? AND deletedUntil IS NULL',
          whereArgs: [id],
        );
        if (rows.isEmpty) continue;
        final data = {
          ...rows.single,
          'subjectId': ?subjectId,
          if (favorite) 'favorite': 1,
          if (favorite) 'favorited': now,
          'modified': now,
          'revision': (rows.single['revision'] as int) + 1,
        };
        await tx.update('materials', data, where: 'id=?', whereArgs: [id]);
        await indexMetadata(tx, data);
      }
    });
    if (delete) trashDue = DateTime.now().millisecondsSinceEpoch + 6000;
    changed();
  });
  Future<void> deleteItem(String id) => lock.synchronized(() async {
    readerPreview.clear();
    await db.transaction((tx) async {
      await tx.update(
        'materials',
        {'deletedUntil': DateTime.now().millisecondsSinceEpoch + 6000},
        where: 'id=?',
        whereArgs: [id],
      );
      await tx.update(
        'remote_items',
        {'deletedByUser': 1, 'newFlag': 0},
        where: 'localDocId=?',
        whereArgs: [id],
      );
    });
    trashDue = DateTime.now().millisecondsSinceEpoch + 6000;
    notifyItemChanged(id);
    changed();
  });
  Future<bool> undoDelete(String id) => lock.synchronized(() async {
    var count = 0;
    await db.transaction((tx) async {
      count = await tx.update(
        'materials',
        {'deletedUntil': null},
        where: 'id=? AND deletedUntil>?',
        whereArgs: [id, DateTime.now().millisecondsSinceEpoch],
      );
      if (count > 0) {
        await tx.update(
          'remote_items',
          {'deletedByUser': 0},
          where: 'localDocId=?',
          whereArgs: [id],
        );
      }
    });
    if (count > 0) notifyItemChanged(id);
    changed();
    return count > 0;
  });

  /// When the trash is due to be emptied.
  ///
  /// A deleted material keeps its row for ten seconds so the undo can bring
  /// it back. After that the row - and the page text and tokens that belong
  /// to it - are gone, instead of waiting for the next launch (L9). The store
  /// empties the next time it is asked for something, so nothing has to run
  /// behind the app's back.
  int? trashDue;

  /// Empties the trash when the undo window has closed.
  Future<void> collect() async {
    final due = trashDue;
    if (due == null) return;
    if (DateTime.now().millisecondsSinceEpoch < due) return;
    trashDue = null;
    await purgeDeleted();
  }

  Future<void> purgeDeleted() => lock.synchronized(() => _purgeDeleted());
  Future<void> _purgeDeleted({bool pruneSearch = true}) async {
    final rows = await db.query(
      'materials',
      where: 'deletedUntil<=?',
      whereArgs: [DateTime.now().millisecondsSinceEpoch],
    );
    for (final row in rows) {
      await db.delete('materials', where: 'id=?', whereArgs: [row['id']]);
      if (row['fileId'] != null) {
        final file = fileFor(row['fileId'] as String);
        if (await file.exists()) await file.delete();
      }
    }
    if (pruneSearch) await _pruneSearchRows();
  }

  /// Removes search rows whose material is gone.
  ///
  /// The foreign keys cascade, so this is the safety net: a row written by an
  /// older build, or a material that was removed while the database was
  /// reopened, must not keep a deleted document's text findable or take up
  /// room forever (L9).
  Future<void> pruneSearchRows() => lock.synchronized(_pruneSearchRows);
  Future<void> _pruneSearchRows() async {
    for (final table in ['tokens', 'pages']) {
      if (!await _hasTable(table)) continue;
      await db.rawDelete(
        'DELETE FROM $table WHERE materialId NOT IN (SELECT id FROM materials)',
      );
    }
  }

  /// Whether a table is there.
  ///
  /// A library that was created before the search tables existed still opens,
  /// so the maintenance sweep has to be able to skip them.
  Future<bool> _hasTable(String table) async {
    final rows = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table' AND name=?",
      [table],
    );
    return rows.isNotEmpty;
  }

  Future<void> deleteSubject(String id, {String? moveTo}) => lock.synchronized(
    () async {
      readerPreview.clear();
      if (moveTo == id) throw const FormatException('Choose another subject.');
      if (moveTo != null) await checkSubject(db, moveTo);
      final removed = await db.query(
        'materials',
        where: 'subjectId=?',
        whereArgs: [id],
      );
      await db.transaction((tx) async {
        if (moveTo != null) {
          await tx.update(
            'materials',
            {'subjectId': moveTo},
            where: 'subjectId=?',
            whereArgs: [id],
          );
          for (final row in removed) {
            await indexMetadata(tx, {...row, 'subjectId': moveTo});
          }
          await tx.update(
            'classroom_courses',
            {'subjectId': moveTo},
            where: 'subjectId=?',
            whereArgs: [id],
          );
        } else {
          for (final row in removed) {
            await tx.update(
              'remote_items',
              {'deletedByUser': 1, 'newFlag': 0},
              where: 'localDocId=?',
              whereArgs: [row['id']],
            );
          }
          await tx.update(
            'classroom_courses',
            {'subjectId': null, 'enabled': 0},
            where: 'subjectId=?',
            whereArgs: [id],
          );
          await tx.delete('materials', where: 'subjectId=?', whereArgs: [id]);
        }
        await tx.delete('subjects', where: 'id=?', whereArgs: [id]);
      });
      if (moveTo == null) {
        for (final row in removed) {
          if (row['fileId'] != null) {
            final file = fileFor(row['fileId'] as String);
            if (await file.exists()) await file.delete();
          }
        }
      }
      changed();
    },
  );
}
