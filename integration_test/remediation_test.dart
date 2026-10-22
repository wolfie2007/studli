import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/core/indexer.dart';
import 'package:study_library/core/backup_service.dart';
import 'package:study_library/features/exams/exam_models.dart';
import 'package:study_library/features/exams/exam_repository.dart';
import 'package:study_library/features/timetable/timetable_repository.dart';
import 'package:study_library/features/timetable/timetable_models.dart';
import 'package:study_library/features/timetable/timetable_pages.dart';
import 'package:study_library/services/deep_link_router.dart';
import 'package:study_library/services/widget_sync.dart';
import 'package:study_library/ui/design.dart';
import 'package:study_library/ui/note_editor.dart';
import 'package:study_library/ui/backup_pages.dart';

/// Deployment is permitted only on the disposable Studli_Remediation AVD.
/// Storage isolation here does not isolate Flutter package installation.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'dated cancellation, exam restore, old widget link and native publication',
    (tester) async {
      final support = await getApplicationSupportDirectory();
      final root = await Directory(
        '${support.path}/remediation-${uuid.v4()}',
      ).create();
      final store = LibraryStore(root);
      await store.initialize();
      final indexer = LibraryIndexer(store, startupDeferred: true)
        ..paused = true;
      Future<void> settle() async {
        for (var i = 0; i < 15; i++) {
          await tester.pump(const Duration(milliseconds: 100));
          await Future<void>.delayed(const Duration(milliseconds: 30));
        }
        expect(tester.takeException(), isNull);
      }

      addTearDown(() async {
        WidgetSync.unbind(store);
        await indexer.shutdown();
        await store.close();
        await root.delete(recursive: true);
      });
      final subject = await store.saveSubject('Biology');
      final oldest = await store.saveNote(
        subjectId: subject,
        title: 'Oldest starred note',
        body: 'Preserved older material',
      );
      await store.updateItem(oldest, {'favorite': 1, 'opened': 1});
      for (var i = 0; i < 64; i++) {
        await store.saveNote(
          subjectId: subject,
          title: 'New material $i',
          body: 'New content $i',
        );
      }
      final repository = TimetableRepository(store);
      final now = DateTime.now();
      final today = epochDayOf(now);
      final term = await repository.saveTerm(
        name: 'Remediation term',
        startDay: today,
        endDay: today + 60,
      );
      final classId = await repository.saveClass(
        termId: term,
        subjectId: subject,
        title: 'Biology class',
        day: now.weekday,
        startMin: 14 * 60 + 32,
        endMin: 15 * 60 + 32,
        room: 'Lab 2',
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: libraryTheme(Brightness.light),
          home: TimetablePage(store: store),
        ),
      );
      await settle();
      await tester.tap(find.bySemanticsLabel('Class options'));
      await settle();
      await tester.tap(find.text('Cancel just today'));
      await settle();
      expect(find.text('Cancelled today'), findsOneWidget);
      expect((await repository.overrides()).single.day, today);
      expect(
        (await repository.occurrences(
          fromDay: today,
          toDay: today,
        )).single.cancelled,
        isTrue,
      );
      expect(
        (await repository.occurrences(
          fromDay: today + 7,
          toDay: today + 7,
        )).single.cancelled,
        isFalse,
      );
      expect(
        (await repository.reminderPayload()).where(
          (entry) => entry['id'] == '$classId#$today',
        ),
        isEmpty,
      );
      // Final UI QA capture window for host binary-safe screencap/pull.
      debugPrint('REMEDIATION_SCREEN_TIMETABLE');
      await Future<void>.delayed(const Duration(seconds: 12));
      await tester.tap(find.byTooltip('Add exam date'));
      await settle();
      expect(find.text('Add exam'), findsWidgets);
      debugPrint('REMEDIATION_SCREEN_EXAM');
      await Future<void>.delayed(const Duration(seconds: 12));
      await tester.pumpWidget(const SizedBox());
      await settle();
      final exams = ExamRepository(store);
      await exams.saveExam(
        Exam(
          id: uuid.v4(),
          subjectId: subject,
          subject: 'Biology',
          date: '2026-12-02',
          time: '09:32',
          room: 'D1',
        ),
      );
      final backup = BackupService(store);
      final archive = await backup.export(full: false);
      final preview = await backup.inspect(archive);
      await backup.restore(preview, replace: false);
      expect(await exams.allExams(), hasLength(1));
      expect((await repository.overrides()).single.day, today);
      await preview.dispose();
      await tester.pumpWidget(
        MaterialApp(
          theme: libraryTheme(Brightness.light),
          home: RestoreBackupPage(store: store, source: archive),
        ),
      );
      for (var i = 0; i < 20; i++) {
        await settle();
        if (find.text('Use the backup instead').evaluate().isNotEmpty) break;
      }
      await tester.tap(find.text('Use the backup instead'));
      await settle();
      await tester.ensureVisible(find.text('Replace with backup'));
      await tester.tap(find.text('Replace with backup'));
      await settle();
      expect(
        find.textContaining('Google Classroom will be disconnected'),
        findsOneWidget,
      );
      debugPrint('REMEDIATION_SCREEN_REPLACE');
      await Future<void>.delayed(const Duration(seconds: 12));
      await tester.tap(find.text('Cancel').last);
      await settle();
      expect(await store.count(), 65);
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          theme: libraryTheme(Brightness.light),
          home: const Scaffold(body: Text('Route host')),
        ),
      );
      await settle();
      final route = DeepLinkRouter.handle(
        navigator.currentContext!,
        uriString: 'studli://app/file/$oldest',
        store: store,
        indexer: indexer,
        onSelectTab: (_) {},
        onOpenImport: () {},
        onOpenSubject: (_) {},
      );
      await settle();
      expect(find.byType(NoteEditorPage), findsOneWidget);
      expect(find.text('Oldest starred note'), findsWidgets);
      debugPrint('REMEDIATION_SCREEN_OLD_NOTE');
      await Future<void>.delayed(const Duration(seconds: 12));
      navigator.currentState!.pop();
      await settle();
      await route;
      WidgetSync.bind(store);
      await WidgetSync.flush();
      await tester.pumpWidget(const SizedBox());
      await settle();
    },
  );
}
