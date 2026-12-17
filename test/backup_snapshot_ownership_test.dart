import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:study_library/core/backup_service.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/core/note_drafts.dart';
import 'package:study_library/features/classroom_sync/classroom_models.dart';
import 'package:study_library/features/classroom_sync/sync_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);
  late Directory root;
  late LibraryStore store;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('studli-backup-ownership-');
    store = LibraryStore(root, factory: databaseFactoryFfi);
    await store.initialize();
    await store.saveProfile({'name': 'Backup owner', 'complete': true});
    await store.setSettings({'theme': 'light', 'subjectSort': 'manual'});
    await store.saveSubject('Biology');
  });

  tearDown(() async {
    await store.close();
    await root.delete(recursive: true);
  });

  for (final full in [false, true]) {
    test(
      'export reads committed metadata from another store, full=$full',
      () async {
        final writer = LibraryStore(root, factory: databaseFactoryFfi);
        await writer.initialize(background: true);
        final service = BackupService(store);
        File? archive;
        BackupPreview? preview;
        try {
          await writer.setSettings({
            'theme': 'dark',
            'subjectSort': 'alphabetical',
          });
          await writer.saveProfile({'name': 'Current owner'});
          expect(store.theme, 'light');
          expect(store.profile['name'], 'Backup owner');

          archive = await service.export(full: full);
          preview = await service.inspect(archive);
          expect(preview.records['subjectSort'], 'alphabetical');
          if (full) {
            expect(
              preview.profileSettings!['profile'],
              containsPair('name', 'Current owner'),
            );
            expect(
              preview.profileSettings!['settings'],
              containsPair('theme', 'dark'),
            );
          } else {
            expect(preview.profileSettings, isNull);
          }
        } finally {
          await preview?.dispose();
          if (archive != null) await service.discardExport(archive);
          await writer.close();
        }
      },
    );
  }

  test(
    'merging backup preferences preserves local drafts and account ownership',
    () async {
      final subject = (await store.subjects()).single.id;
      final note = await store.saveNote(
        subjectId: subject,
        title: 'Saved note',
        body: 'Saved content',
      );
      final service = BackupService(store);
      final archive = await service.export(full: true);
      final preview = await service.inspect(archive);
      try {
        await store.saveProfile({'name': 'Device owner'});
        await store.setSettings({
          'theme': 'dark',
          'classroomConnected': true,
          'classroomAccountId': 'current-account',
          'classroomAccountEmail': 'current@example.test',
          'classroomAccountEpoch': 7,
          'classroomNeedsReconnect': false,
          'futureDeviceSetting': {'preserve': true},
        });
        await store.db.insert('classroom_courses', {
          'courseId': 'current-course',
          'name': 'Current course',
          'accountId': 'current-account',
          'subjectId': subject,
        });
        final account = ClassroomSyncRepository(store);
        final newDraft = {'body': 'Unsaved new note', 'subjectId': subject};
        final editedDraft = {'body': 'Unsaved edits', 'subjectId': subject};
        await store.putValue('draft:new', newDraft);
        await store.putValue('draft:$note', editedDraft);
        await store.putValue('queries', ['biology']);

        await service.restore(preview, replace: false, useProfile: true);

        expect(store.profile['name'], 'Backup owner');
        expect(store.theme, 'light');
        expect(store.settings['classroomConnected'], isTrue);
        expect(store.settings['classroomAccountId'], 'current-account');
        expect(store.settings['classroomAccountEmail'], 'current@example.test');
        expect(store.settings['classroomAccountEpoch'], 7);
        expect(store.settings['classroomNeedsReconnect'], isFalse);
        expect(store.settings['futureDeviceSetting'], {'preserve': true});
        expect(await store.db.query('classroom_courses'), hasLength(1));
        await account.assertAccount();
        expect(await store.value('draft:new'), newDraft);
        expect(await store.value('draft:$note'), editedDraft);
        expect(await store.value('queries'), ['biology']);
      } finally {
        await preview.dispose();
        await service.discardExport(archive);
      }
    },
  );

  test('replacement requires fresh consent even with only drafts', () async {
    final service = BackupService(store);
    final archive = await service.export(full: true);
    final preview = await service.inspect(archive);
    try {
      expect(await store.count(), 0);
      await store.putValue('draft:new:one', {'body': 'first'});
      final original = await store.draftFingerprint();
      await expectLater(
        service.restore(preview, replace: true),
        throwsFormatException,
      );
      await store.putValue('draft:new:one', {'body': 'newer'});
      await expectLater(
        service.restore(preview, replace: true, confirmedDrafts: original),
        throwsFormatException,
      );
      expect(await store.value('draft:new:one'), {'body': 'newer'});
      await service.restore(
        preview,
        replace: true,
        confirmedDrafts: await store.draftFingerprint(),
      );
      expect(await store.draftFingerprint(), isNull);
    } finally {
      await preview.dispose();
      await service.discardExport(archive);
    }
  });

  for (final useProfile in [false, true]) {
    test(
      'replacement disconnects and advances the current account epoch, useProfile=$useProfile',
      () async {
        final service = BackupService(store);
        final archive = await service.export(full: true);
        final preview = await service.inspect(archive);
        try {
          await store.saveProfile({'name': 'Device owner'});
          await store.setSettings({
            'theme': 'dark',
            'classroomConnected': true,
            'classroomAccountId': 'current-account',
            'classroomAccountEmail': 'current@example.test',
            'classroomAccountEpoch': 7,
          });
          await store.db.insert('classroom_courses', {
            'courseId': 'current-course',
            'name': 'Current course',
          });
          final account = ClassroomSyncRepository(store);

          await service.restore(preview, replace: true, useProfile: useProfile);

          expect(
            store.profile['name'],
            useProfile ? 'Backup owner' : 'Device owner',
          );
          expect(store.theme, useProfile ? 'light' : 'dark');
          expect(store.settings['classroomConnected'], isFalse);
          expect(store.settings['classroomNeedsReconnect'], isTrue);
          expect(store.settings['classroomAccountEpoch'], 8);
          expect(store.settings['classroomAccountId'], isNull);
          expect(store.settings['classroomAccountEmail'], isNull);
          expect(await store.db.query('classroom_courses'), isEmpty);
          await expectLater(
            account.assertAccount(),
            throwsA(isA<SyncCanceled>()),
          );
        } finally {
          await preview.dispose();
          await service.discardExport(archive);
        }
      },
    );
  }
}
