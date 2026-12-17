import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:study_library/core/backup_service.dart';
import 'package:study_library/core/library_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);
  late Directory root;
  late LibraryStore foreground;
  late LibraryStore worker;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('studli-external-refresh-');
    foreground = LibraryStore(root, factory: databaseFactoryFfi);
    await foreground.initialize();
    worker = LibraryStore(root, factory: databaseFactoryFfi);
    await worker.initialize(background: true);
  });
  tearDown(() async {
    await worker.close();
    await foreground.close();
    await root.delete(recursive: true);
  });

  test('resume invalidates scoped views after another store commits', () async {
    final subject = await foreground.saveSubject('Biology');
    final id = await foreground.saveNote(
      subjectId: subject,
      title: 'Before',
      body: 'original',
    );
    var subjects = 0, timetable = 0, items = 0;
    foreground.subjectsNotifier.addListener(() => subjects++);
    foreground.timetableNotifier.addListener(() => timetable++);
    foreground.itemNotifier(id).addListener(() => items++);
    await worker.saveNote(
      id: id,
      subjectId: subject,
      title: 'After',
      body: 'updated elsewhere',
    );
    await worker.saveSubject('Physics');
    await worker.setSetting('theme', 'dark');
    expect(subjects, 0);
    await foreground.refreshSettings();
    expect(subjects, 1);
    expect(timetable, 1);
    expect(items, 1);
    expect((await foreground.item(id))!.title, 'After');
    expect(await foreground.subjects(), hasLength(2));
    expect(foreground.theme, 'dark');
  });

  test(
    'resume switches generation and invalidates all retained views',
    () async {
      final subject = await foreground.saveSubject('Retained');
      final id = await foreground.saveNote(
        subjectId: subject,
        title: 'Old note',
        body: 'content',
      );
      final oldGeneration = foreground.generation.path;
      final backup = BackupService(worker);
      final preview = await backup.inspect(await backup.export(full: false));
      try {
        await backup.restore(preview, replace: false);
      } finally {
        await preview.dispose();
      }
      var subjects = 0, timetable = 0, items = 0;
      foreground.subjectsNotifier.addListener(() => subjects++);
      foreground.timetableNotifier.addListener(() => timetable++);
      foreground.itemNotifier(id).addListener(() => items++);
      await foreground.refreshSettings();
      expect(foreground.generation.path, isNot(oldGeneration));
      expect(subjects, 1);
      expect(timetable, 1);
      expect(items, 1);
      expect((await foreground.item(id))!.body, 'content');
    },
  );
}
