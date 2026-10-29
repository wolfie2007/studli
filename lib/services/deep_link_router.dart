import 'package:flutter/material.dart';
import 'studli_route.dart';
import '../core/indexer.dart';
import '../core/library_store.dart';
import '../features/exams/exam_repository.dart';
import '../features/exams/exam_sheet.dart';
import '../features/timetable/timetable_pages.dart';
import '../ui/design.dart';
import '../ui/library_shell.dart';
import '../ui/note_editor.dart';
import '../ui/reader_page.dart';
import '../ui/search_page.dart';

class DeepLinkRouter {
  static Future<void> handle(
    BuildContext context, {
    required String uriString,
    required LibraryStore store,
    required LibraryIndexer indexer,
    required void Function(int tab) onSelectTab,
    void Function(String subjectId)? onOpenSubject,
    Future<bool> Function()? onPrepareNavigation,
    VoidCallback? onOpenSearch,
  }) async {
    final uri = StudliRoute.parse(uriString)?.uri;
    if (uri == null) return;

    final segments = uri.pathSegments;
    if (!await _revealShell(context)) return;
    if (onPrepareNavigation != null && !await onPrepareNavigation()) return;
    if (!context.mounted) return;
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
        onSelectTab(0);
        if (onOpenSearch != null) {
          onOpenSearch();
        } else {
          // Do not await a secondary screen's lifetime: this link has been
          // handled once it opens, and must not replay after a guarded exit.
          Navigator.of(context).push<void>(
            MaterialPageRoute(
              builder: (_) =>
                  SearchPage(store: store, indexer: indexer, childRoute: true),
            ),
          );
        }
        break;

      case 'favorites':
        onSelectTab(1);
        break;

      case 'tools':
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
          final parsedPage = pageParam != null ? int.tryParse(pageParam) : null;
          final targetPage =
              parsedPage != null && parsedPage > 0 && parsedPage <= 1000000
              ? parsedPage
              : null;

          final direct = await store.item(fileId);
          final legacy = direct == null
              ? await store.db.query(
                  'materials',
                  where: 'fileId=? AND deletedUntil IS NULL',
                  whereArgs: [fileId],
                  limit: 1,
                )
              : const <Map<String, Object?>>[];
          final item =
              direct ??
              (legacy.isEmpty
                  ? null
                  : await store.item(legacy.first['id'] as String));
          if (!context.mounted) return;
          if (item != null && item.data['deletedUntil'] == null) {
            await Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => item.type == 'note'
                    ? NoteEditorPage(store: store, item: item)
                    : ReaderPage(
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
            MaterialPageRoute(builder: (_) => TimetablePage(store: store)),
          );
        }
        break;

      case 'notes':
      case 'note':
        if (segments.length >= 2 && segments[1] == 'new') {
          // The editor opens directly, already on the subject the person was
          // last in, so a note is not a form to fill in before typing.
          await importKind(context, store, indexer, 'note');
        }
        break;

      // The home-screen widget says "Add files" and links here, so the file
      // picker opens directly instead of a menu that asks again (X1).
      case 'files':
        if (segments.length != 2 || segments[1] != 'add') return;
        await addFiles(context, store, indexer);
        break;

      case 'import':
        await addFiles(context, store, indexer);
        break;

      default:
        onSelectTab(0);
        break;
    }
  }

  static Future<bool> _revealShell(BuildContext context) async {
    final shell = ModalRoute.of(context);
    if (shell == null) return true;
    final navigator = Navigator.of(context);
    while (shell.isActive && !shell.isCurrent) {
      Route<dynamic>? coveringRoute;
      // An always-true predicate only reads the top route; it never pops it.
      // Actual dismissal must go through maybePop so form guards still run.
      navigator.popUntil((route) {
        coveringRoute = route;
        return true;
      });
      final covering = coveringRoute;
      if (covering == null) return false;
      await navigator.maybePop();
      if (!context.mounted || covering.isActive) {
        // A veto, confirmation or local back action consumed this request.
        // Stop here instead of closing a protected screen or changing behind it.
        return false;
      }
    }
    return shell.isActive && shell.isCurrent;
  }
}
