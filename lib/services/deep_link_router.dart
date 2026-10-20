import 'package:flutter/material.dart';
import '../core/indexer.dart';
import '../core/library_store.dart';
import '../features/exams/exam_repository.dart';
import '../features/exams/exam_sheet.dart';
import '../features/timetable/timetable_pages.dart';
import '../ui/design.dart';
import '../ui/library_shell.dart';
import '../ui/note_editor.dart';
import '../ui/reader_page.dart';

class DeepLinkRouter {
  static Future<void> handle(
    BuildContext context, {
    required String uriString,
    required LibraryStore store,
    required LibraryIndexer indexer,
    required void Function(int tab) onSelectTab,
    VoidCallback? onOpenImport,
    void Function(String subjectId)? onOpenSubject,
  }) async {
    final uri = Uri.tryParse(uriString);
    if (uri == null || uri.scheme != 'studli' || uri.host != 'app') return;

    final segments = uri.pathSegments;
    if (segments.isEmpty) {
      onSelectTab(0);
      return;
    }

    final first = segments.first;

    switch (first) {
      case 'library':
        onSelectTab(0);
        break;

      case 'search':
        onSelectTab(1);
        break;

      case 'favorites':
        onSelectTab(2);
        break;

      case 'settings':
        onSelectTab(3);
        break;

      case 'exam':
        if (segments.length >= 2) {
          final examId = segments[1];
          if (examId == 'new') {
            await showExamSheet(context, store: store);
          } else {
            final exam = await ExamRepository(store).examById(examId);
            if (!context.mounted) return;
            if (exam != null) {
              await showExamSheet(context, store: store, examId: examId);
            } else {
              onSelectTab(0);
              feedback(context, 'That material is no longer available.');
            }
          }
        }
        break;

      case 'subject':
        if (segments.length >= 2) {
          final subjectId = segments[1];
          final subjects = await store.subjects();
          final exists = subjects.any((s) => s.id == subjectId);
          if (!context.mounted) return;
          if (exists) {
            if (onOpenSubject != null) {
              onOpenSubject(subjectId);
            } else {
              await Navigator.pushNamed(context, '/subject/$subjectId');
            }
          } else {
            onSelectTab(0);
            feedback(context, 'That material is no longer available.');
          }
        }
        break;

      case 'file':
        if (segments.length >= 2) {
          final fileId = segments[1];
          final pageParam = uri.queryParameters['page'];
          final targetPage = pageParam != null ? int.tryParse(pageParam) : null;

          final materials = await store.materials(verifyFiles: false);
          final matching = materials.where(
            (m) => m.id == fileId || m.fileId == fileId,
          ).toList();

          if (!context.mounted) return;
          if (matching.isNotEmpty) {
            final item = matching.first;
            await Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ReaderPage(
                  store: store,
                  indexer: indexer,
                  item: item,
                  matchPage: targetPage,
                ),
              ),
            );
          } else {
            onSelectTab(0);
            feedback(context, 'That material is no longer available.');
          }
        }
        break;

      case 'timetable':
        if (segments.length >= 2 && segments[1] == 'import') {
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => TimetableImportPage(store: store),
            ),
          );
        } else {
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => TimetablePage(store: store),
            ),
          );
        }
        break;

      case 'note':
        if (segments.length >= 2 && segments[1] == 'new') {
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => NoteEditorPage(store: store),
            ),
          );
        }
        break;

      case 'import':
        if (onOpenImport != null) {
          onOpenImport();
        } else {
          await addMaterial(context, store, indexer);
        }
        break;

      default:
        onSelectTab(0);
        break;
    }
  }
}
