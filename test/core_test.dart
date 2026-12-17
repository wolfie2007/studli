import 'dart:io';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:archive/archive_io.dart';
import 'package:study_library/core/app_failure.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/core/models.dart';
import 'package:study_library/core/search_engine.dart';
import 'package:study_library/core/backup_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  late LibraryStore store;
  late String subject;
  setUpAll(sqfliteFfiInit);
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('study-library-test');
    store = LibraryStore(directory, factory: databaseFactoryFfi);
    await store.initialize();
    subject = await store.saveSubject('Biology');
  });
  tearDown(() async {
    await store.db.close();
    await directory.delete(recursive: true);
  });
  test('setup rolls back subjects when profile publication fails', () async {
    await store.db.execute(
      "CREATE TRIGGER reject_profile BEFORE INSERT ON meta WHEN NEW.key='profile' BEGIN SELECT RAISE(ABORT, 'full'); END",
    );
    Future<void> submit() => store.saveProfile(
      {'name': 'Sam', 'complete': true},
      starterSubjects: ['biology', 'Physics', 'PHYSICS'],
    );
    await expectLater(submit(), throwsA(isA<DatabaseException>()));
    expect((await store.subjects()).map((s) => s.name), ['Biology']);
    await store.db.execute('DROP TRIGGER reject_profile');
    await submit();
    await submit();
    expect(
      (await store.subjects()).map((s) => s.name),
      unorderedEquals(['Biology', 'Physics']),
    );
    expect(store.profile['complete'], isTrue);
  });

  test(
    'exact search requires every whole term and preserves broad mode',
    () async {
      for (final title in [
        'Art history',
        'Cart history',
        'Article history',
        'Art',
      ]) {
        await store.saveNote(subjectId: subject, title: title, body: '');
      }
      final engine = SearchEngine(store);
      expect(
        (await engine.search(
          'art history',
          exactOnly: true,
        )).hits.single.item.title,
        'Art history',
      );
      expect((await engine.search('art')).hits.length, 4);
      await store.saveNote(
        subjectId: subject,
        title: 'Cart history',
        body: 'Art',
      );
      final phrase = await engine.search('"art history"', exactOnly: true);
      expect(phrase.hits.single.item.title, 'Art history');
    },
  );

  test('favorite grouping stays stable across page boundaries', () async {
    final other = await store.saveSubject('Algebra');
    for (final (id, stamp) in [(subject, 3), (other, 1), (other, 2)]) {
      final note = await store.saveNote(
        subjectId: id,
        title: 'Item $stamp',
        body: '',
      );
      await store.updateItem(note, {'favorite': 1, 'favorited': stamp});
    }
    final first = await store.materials(favorites: true, limit: 2);
    expect(first.map((m) => m.title), ['Item 2', 'Item 1']);
    expect((await store.materials(favorites: true)).last.title, 'Item 3');
  });

  test(
    'silent last-tab persistence avoids global rebuild notifications',
    () async {
      var notifications = 0;
      store.addListener(() => notifications++);
      await store.setSetting('lastTab', 2, notify: false);
      expect(store.settings['lastTab'], 2);
      expect(await store.value('settings'), containsPair('lastTab', 2));
      expect(notifications, 0);
      await store.setSetting('lastTab', 3);
      expect(notifications, 1);
    },
  );
  test(
    'the index status splits work in progress from work that gave up',
    () async {
      final id = await store.saveNote(
        subjectId: subject,
        title: 'Lecture notes',
        body: 'Mitochondria make energy.',
      );
      // A note is complete; a file that could not be read is failed.
      await store.db.update(
        'materials',
        {'state': 'failed'},
        where: 'id=?',
        whereArgs: [id],
      );
      var status = await store.indexStatus();
      expect(status.failed, 1);
      expect(status.waiting, 0);
      expect(status.hasFailures, isTrue);
      // A failed item is not pending: it will never finish on its own (L3).
      expect(await store.count(pending: true), 0);

      await store.db.update(
        'materials',
        {'state': 'queued'},
        where: 'id=?',
        whereArgs: [id],
      );
      status = await store.indexStatus();
      expect(status.waiting, 1);
      expect(status.failed, 0);
      expect(await store.count(pending: true), 1);

      await store.db.update(
        'materials',
        {'state': 'failed'},
        where: 'id=?',
        whereArgs: [id],
      );
      expect(await store.requeueFailed(), 1);
      status = await store.indexStatus();
      expect(status.waiting, 1);
      expect(status.failed, 0);
      expect(await store.requeueFailed(), 0);
    },
  );
  test('failures are named, not guessed', () {
    expect(
      AppFailure.from(PlatformException(code: 'permission_denied')).kind,
      FailureKind.permission,
    );
    expect(
      AppFailure.from(
        PlatformException(code: 'network', message: 'no connection'),
      ).kind,
      FailureKind.network,
    );
    expect(
      AppFailure.from(const FileSystemException('no such file')).kind,
      FailureKind.missing,
    );
    expect(
      AppFailure.from(const FormatException('Choose a subject.')).message,
      'Choose a subject.',
    );
    expect(
      AppFailure.from(const FormatException('x')).kind,
      FailureKind.unknown,
    );
    expect(AppFailure(FailureKind.password).message, contains('password'));
  });
  test('note whitespace and formatting offsets survive persistence', () async {
    final id = await store.saveNote(
      subjectId: subject,
      title: 'Indented revision',
      body: '  Safe state\n',
      document: jsonEncode({
        'spans': [
          {'start': 2, 'end': 6, 'kind': 'bold'},
        ],
        'attachments': [],
      }),
    );
    final item = (await store.item(id))!;
    expect(item.body, '  Safe state\n');
    expect((jsonDecode(item.document)['spans'] as List).single['start'], 2);
  });
  test('a note saves with a title and no body', () async {
    final id = await store.saveNote(
      subjectId: subject,
      title: 'Title only',
      body: '',
    );
    final item = (await store.item(id))!;
    expect(item.title, 'Title only');
    expect(item.body, isEmpty);
  });
  test('short words keep internal apostrophes and hyphens', () {
    expect(words("Don't re-enter, it's fine"), [
      "don't",
      're-enter',
      "it's",
      'fine',
    ]);
  });
  test(
    'optional setup, cover, rich note and favorite survive restore and restart',
    () async {
      await store.saveProfile({'name': '', 'complete': true});
      expect(store.onboarded, isTrue);
      await store.saveSubject(
        'A very long subject name for accessibility',
        id: subject,
        cover: 'orange',
      );
      final id = await store.saveNote(
        subjectId: subject,
        title: 'Rich note',
        body: 'Safe state',
        document: jsonEncode({
          'spans': [
            {'start': 0, 'end': 4, 'kind': 'bold'},
          ],
          'attachments': [],
        }),
      );
      await store.toggleFavorite((await store.item(id))!);
      final service = BackupService(store);
      final backup = await service.export(full: false);
      final preview = await service.inspect(backup);
      await service.restore(preview, replace: true);
      expect((await store.subjects()).single.cover, 'orange');
      expect((await store.item(id))!.favorite, isTrue);
      expect(
        jsonDecode((await store.item(id))!.document)['spans'][0]['kind'],
        'bold',
      );
      await preview.dispose();
      await store.db.close();
      store = LibraryStore(directory, factory: databaseFactoryFfi);
      await store.initialize();
      expect(store.onboarded, isTrue);
      expect((await store.item(id))!.favorite, isTrue);
    },
  );
  test(
    'canceling restore after progress leaves the active library and pointer unchanged',
    () async {
      await store.saveNote(
        subjectId: subject,
        title: 'One',
        body: 'First text',
      );
      await store.saveNote(
        subjectId: subject,
        title: 'Two',
        body: 'Second text',
      );
      final service = BackupService(store);
      final preview = await service.inspect(await service.export(full: false));
      await store.saveNote(
        subjectId: subject,
        title: 'Three',
        body: 'Local text',
      );
      final pointer = await File('${directory.path}/active').readAsString();
      var cancel = false;
      await expectLater(
        service.restore(
          preview,
          replace: true,
          isCanceled: () => cancel,
          onProgress: (_, _) => cancel = true,
        ),
        throwsA(isA<FormatException>()),
      );
      expect(await store.count(), 3);
      expect(await File('${directory.path}/active').readAsString(), pointer);
      await preview.dispose();
    },
  );
  test(
    'duplicate replacement preserves identity and favorites; missing copy relinks',
    () async {
      final source = File('${directory.path}/board.png');
      await source.writeAsBytes([
        0x89,
        0x50,
        0x4e,
        0x47,
        13,
        10,
        26,
        10,
        0,
        0,
        0,
        0,
        1,
      ]);
      final incoming = IncomingFile(
        path: source.path,
        name: 'board.png',
        size: 13,
        type: 'image',
      );
      final id = (await store.importFile(
        incoming,
        subjectId: subject,
        title: 'Board',
      ))!;
      await store.toggleFavorite((await store.item(id))!);
      final other = await store.saveSubject('Other');
      expect(
        await store.importFile(incoming, subjectId: other, title: 'Duplicate'),
        isNull,
      );
      expect(
        await store.importFile(
          incoming,
          subjectId: other,
          title: 'Renamed',
          replaceDuplicate: true,
        ),
        id,
      );
      final renamed = (await store.item(id))!;
      expect(renamed.subjectId, subject);
      expect(renamed.favorite, isTrue);
      await store.fileFor(renamed.fileId!).delete();
      expect((await store.materials()).single.state, 'missing');
      await store.relink(id, incoming);
      final relinked = (await store.item(id))!;
      expect(relinked.favorite, isTrue);
      expect(await store.fileFor(relinked.fileId!).exists(), isTrue);
      expect(await store.count(), 1);
    },
  );
  test(
    'caller-supplied digest skips the pre-copy hash but is re-verified',
    () async {
      final source = File('${directory.path}/sheet.png');
      await source.writeAsBytes([
        0x89,
        0x50,
        0x4e,
        0x47,
        13,
        10,
        26,
        10,
        0,
        0,
        0,
        0,
        1,
      ]);
      final incoming = IncomingFile(
        path: source.path,
        name: 'sheet.png',
        size: 13,
        type: 'image',
      );
      final digest = (await sha256.bind(source.openRead()).first).toString();
      final id = (await store.importFile(
        incoming,
        subjectId: subject,
        title: 'Sheet',
        digest: digest,
      ))!;
      expect(await store.item(id), isNotNull);
      expect(
        await store.importFile(
          incoming,
          subjectId: subject,
          title: 'Duplicate',
          digest: digest,
        ),
        isNull,
      );
      await expectLater(
        store.importFile(
          incoming,
          subjectId: subject,
          title: 'Tampered',
          keepDuplicate: true,
          digest: 'deadbeef',
        ),
        throwsA(isA<FormatException>()),
      );
    },
  );
  test('malformed formatting cannot be saved', () async {
    await expectLater(
      store.saveNote(
        subjectId: subject,
        title: 'Invalid',
        body: 'Text',
        document: '{"spans":[{"kind":"bold","start":0,"end":99}]}',
      ),
      throwsA(isA<FormatException>()),
    );
    expect(await store.count(), 0);
  });
  test(
    'search ranks exact titles and finds prefixes, infixes, typos, notes and scope',
    () async {
      final exact = await store.saveNote(
        subjectId: subject,
        title: 'Photosynthesis',
        body: 'Light energy becomes chemical energy.',
      );
      final body = await store.saveNote(
        subjectId: subject,
        title: 'Class notes',
        body: 'Photosynthesis happens in chloroplasts.',
      );
      for (var i = 0; i < 30; i++) {
        await store.saveNote(
          subjectId: subject,
          title: 'Lecture $i',
          body:
              'A different topic number $i with cellular respiration and ATP.',
        );
      }
      final engine = SearchEngine(store);
      expect((await engine.search('photosynthesis')).hits.first.item.id, exact);
      for (final term in ['photosyn', 'synthesis', 'photosynthesiz']) {
        expect(
          (await engine.search(term)).hits.map((h) => h.item.id),
          contains(exact),
        );
      }
      expect(
        (await engine.search('chloroplasts')).hits.map((h) => h.item.id),
        contains(body),
      );
      expect(
        (await engine.search('respiration ATP', limit: 60)).hits.length,
        30,
      );
      final other = await store.saveSubject('Chemistry');
      expect(
        (await engine.search(
          'photosynthesis',
          filter: SearchFilter(subjectId: other),
        )).hits,
        isEmpty,
      );
      await store.toggleFavorite((await store.item(exact))!);
      expect(
        (await engine.search(
          'photosynthesis',
          filter: const SearchFilter(favorites: true),
        )).hits.single.item.id,
        exact,
      );
      await store.deleteItem(exact);
      expect(
        (await engine.search('photosynthesis')).hits.map((h) => h.item.id),
        isNot(contains(exact)),
      );
      expect(await store.undoDelete(exact), isTrue);
    },
  );
  test('typo matching still finds a word in a large vocabulary', () async {
    final id = await store.saveNote(
      subjectId: subject,
      title: 'Mitochondria',
      body: 'Powerhouse of the cell.',
    );
    // A vocabulary wide enough to push the scan into its worker isolate.
    final batch = store.db.batch();
    for (var i = 0; i < 300; i++) {
      batch.insert('tokens', {
        'token': 'filler${i.toString().padLeft(4, '0')}x',
        'materialId': id,
        'page': 0,
        'field': 'details',
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
    }
    await batch.commit(noResult: true);
    final engine = SearchEngine(store);
    final hits = await engine.search('mitochondrai');
    expect(hits.hits.map((h) => h.item.id), contains(id));
  });
  test(
    'lists can load without touching the disk and still report missing files',
    () async {
      final incoming = File('${directory.path}/sheet.png');
      await incoming.writeAsBytes([
        0x89,
        0x50,
        0x4e,
        0x47,
        13,
        10,
        26,
        10,
        0,
        0,
        0,
        0,
        1,
      ]);
      final id = (await store.importFile(
        IncomingFile(
          path: incoming.path,
          name: 'sheet.png',
          size: incoming.lengthSync(),
          type: 'image',
        ),
        subjectId: subject,
        title: 'Sheet',
      ))!;
      final fileId = (await store.item(id))!.fileId!;
      await store.fileFor(fileId).delete();
      // A list may skip the disk check entirely...
      final listed = await store.materials(verifyFiles: false);
      expect(listed.single.state, isNot('missing'));
      // ...and ask about the files afterwards.
      expect(await store.missingFileIds(listed), {id});
      // The checked variant still reports the truth straight away.
      expect((await store.materials()).single.state, 'missing');
    },
  );
  test('invalid subject, empty titles and forged PDFs cannot commit', () async {
    await expectLater(
      store.saveNote(subjectId: 'missing', title: 'Valid', body: 'Body'),
      throwsA(isA<FormatException>()),
    );
    await expectLater(
      store.saveNote(subjectId: subject, title: ' ', body: 'Body'),
      throwsA(isA<FormatException>()),
    );
    final file = File('${directory.path}/fake.pdf');
    await file.writeAsString('not a PDF');
    await expectLater(
      store.importFile(
        IncomingFile(path: file.path, name: 'fake.pdf', size: 9, type: 'pdf'),
        subjectId: subject,
        title: '',
      ),
      throwsA(isA<FormatException>()),
    );
    expect(await store.count(), 0);
  });
  test(
    'backup validates, restores atomically, keeps recipient profile and skips repeat imports',
    () async {
      await store.saveProfile({'name': 'Original', 'complete': true});
      final id = await store.saveNote(
        subjectId: subject,
        title: 'Revision',
        body: 'Original note text',
      );
      final service = BackupService(store);
      final file = await service.export(full: true);
      final preview = await service.inspect(file);
      expect(preview.materials, 1);
      expect(preview.full, isTrue);
      await store.saveProfile({'name': 'Recipient', 'complete': true});
      await store.saveNote(
        subjectId: subject,
        title: 'New material',
        body: 'Later note',
      );
      final result = await service.restore(preview, replace: true);
      expect(result['created'], 1);
      expect(await store.count(), 1);
      expect(store.profile['name'], 'Recipient');
      expect((await store.materials()).single.body, 'Original note text');
      final repeated = await service.restore(preview, replace: false);
      expect(repeated['created'], 0);
      expect(await store.count(), 1);
      expect(await store.item(id), isNotNull);
      await preview.dispose();
    },
  );
  test(
    'backup rejects traversal and corrupted archives before publication',
    () async {
      final archive = Archive()
        ..addFile(ArchiveFile.string('../escape.txt', 'bad'));
      final file = File('${directory.path}/evil.studybackup');
      await file.writeAsBytes(ZipEncoder().encode(archive));
      final pointer = await File('${directory.path}/active').readAsString();
      await expectLater(
        BackupService(store).inspect(file),
        throwsA(isA<FormatException>()),
      );
      expect(await File('${directory.path}/active').readAsString(), pointer);
    },
  );
  test(
    'library-only backup excludes profile and checksum corruption is rejected',
    () async {
      await store.saveProfile({'name': 'Local', 'complete': true});
      await store.saveNote(
        subjectId: subject,
        title: 'Portable note',
        body: 'Text to protect',
      );
      final service = BackupService(store);
      final backup = await service.export(full: false);
      final preview = await service.inspect(backup);
      expect(preview.full, isFalse);
      expect(preview.profileSettings, isNull);
      await preview.dispose();
      final decoded = ZipDecoder().decodeBytes(await backup.readAsBytes());
      final tampered = Archive();
      for (final entry in decoded) {
        tampered.addFile(
          entry.name == 'records.json'
              ? ArchiveFile.string('records.json', '{}')
              : entry,
        );
      }
      final bad = File('${directory.path}/tampered.studybackup');
      await bad.writeAsBytes(ZipEncoder().encode(tampered));
      await expectLater(service.inspect(bad), throwsA(isA<FormatException>()));
      expect(await store.count(), 1);
    },
  );
}
