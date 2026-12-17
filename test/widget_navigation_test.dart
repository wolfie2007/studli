import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:study_library/core/indexer.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/core/note_drafts.dart';
import 'package:study_library/features/timetable/timetable_pages.dart';
import 'package:study_library/services/deep_link_router.dart';
import 'package:study_library/ui/design.dart';
import 'package:study_library/ui/note_editor.dart';
import 'package:study_library/ui/search_page.dart';

class _Shell {
  final LibraryStore store;
  final LibraryIndexer indexer;
  final navigator = GlobalKey<NavigatorState>();
  late BuildContext context;
  late StateSetter rebuild;
  int tab = 3;
  final selectedTabs = <int>[];

  _Shell(this.store, this.indexer);

  Future<void> follow(String uri) => DeepLinkRouter.handle(
    context,
    uriString: uri,
    store: store,
    indexer: indexer,
    onSelectTab: (value) {
      selectedTabs.add(value);
      rebuild(() => tab = value);
    },
  );

  Widget get app => MaterialApp(
    navigatorKey: navigator,
    theme: libraryTheme(Brightness.light),
    home: StatefulBuilder(
      builder: (context, setState) {
        this.context = context;
        rebuild = setState;
        return Scaffold(body: Center(child: Text('Shell tab $tab')));
      },
    ),
  );

  void push(Widget child) => unawaited(
    navigator.currentState!.push<void>(
      MaterialPageRoute(builder: (_) => child),
    ),
  );
}

Future<_Shell> _mount(WidgetTester tester) async {
  sqfliteFfiInit();
  late Directory directory;
  late LibraryStore store;
  await tester.runAsync(() async {
    directory = await Directory.systemTemp.createTemp(
      'studli-widget-navigation',
    );
    store = LibraryStore(directory, factory: databaseFactoryFfiNoIsolate);
    await store.initialize();
  });
  final indexer = LibraryIndexer(store)..paused = true;
  final shell = _Shell(store, indexer);
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    indexer.close();
    await tester.runAsync(() async {
      await store.db.close();
      await directory.delete(recursive: true);
    });
  });
  await tester.pumpWidget(shell.app);
  return shell;
}

Future<void> _follow(WidgetTester tester, _Shell shell, String uri) async {
  var completed = false;
  unawaited(shell.follow(uri).then((_) => completed = true));
  await tester.pumpAndSettle();
  expect(
    completed,
    isTrue,
    reason: 'Root links must finish without a pop loop',
  );
}

void main() {
  testWidgets('library widget reveals shell after opening actual timetable', (
    tester,
  ) async {
    final shell = await _mount(tester);
    unawaited(shell.follow('studli://app/timetable'));
    // Timetable's database load needs real IO before animation settlement.
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(TimetablePage), findsOneWidget);

    await _follow(tester, shell, 'studli://app/library');

    expect(find.byType(TimetablePage), findsNothing);
    expect(find.text('Shell tab 0'), findsOneWidget);
    expect(shell.selectedTabs, [0]);
    expect(shell.navigator.currentState!.canPop(), isFalse);
    expect(tester.takeException(), isNull);
  });

  for (final target in {
    'library': 0,
    'favorites': 1,
    'tools': 2,
    'settings': 3,
  }.entries) {
    testWidgets('${target.key} widget clears stacked ordinary routes', (
      tester,
    ) async {
      final shell = await _mount(tester);
      shell.push(const Scaffold(body: Text('First detail')));
      await tester.pumpAndSettle();
      shell.push(const Scaffold(body: Text('Second detail')));
      await tester.pumpAndSettle();
      expect(find.text('Second detail'), findsOneWidget);

      await _follow(tester, shell, 'studli://app/${target.key}');

      expect(find.text('Second detail'), findsNothing);
      expect(find.text('First detail'), findsNothing);
      expect(find.text('Shell tab ${target.value}'), findsOneWidget);
      expect(shell.selectedTabs, [target.value]);
      expect(shell.navigator.currentState!.canPop(), isFalse);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('legacy search link opens existing search above Library', (
    tester,
  ) async {
    final shell = await _mount(tester);
    shell.push(const Scaffold(body: Text('Old detail')));
    await tester.pumpAndSettle();
    await _follow(tester, shell, 'studli://app/search');
    expect(shell.selectedTabs, [0]);
    expect(find.byType(SearchPage), findsOneWidget);
    expect(shell.navigator.currentState!.canPop(), isTrue);
    await shell.navigator.currentState!.maybePop();
    await tester.pumpAndSettle();
    expect(find.text('Shell tab 0'), findsOneWidget);
    expect(find.text('Old detail'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'guarded search link is consumed without hidden tab changes or replay',
    (tester) async {
      final shell = await _mount(tester);
      shell.push(
        PopScope<void>(
          canPop: false,
          child: const Scaffold(body: Text('Busy work')),
        ),
      );
      await tester.pumpAndSettle();
      await _follow(tester, shell, 'studli://app/search');
      expect(shell.selectedTabs, isEmpty);
      expect(find.byType(SearchPage), findsNothing);
      shell.navigator.currentState!.pop();
      await tester.pumpAndSettle();
      expect(shell.tab, 3);
      expect(find.byType(SearchPage), findsNothing);
    },
  );

  testWidgets('protected unfinished form vetoes once without changing tab', (
    tester,
  ) async {
    final shell = await _mount(tester);
    var vetoes = 0;
    shell.push(
      PopScope<void>(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) vetoes++;
        },
        child: const Scaffold(body: Text('Unsaved form')),
      ),
    );
    await tester.pumpAndSettle();

    await _follow(tester, shell, 'studli://app/library');

    expect(find.text('Unsaved form'), findsOneWidget);
    expect(shell.tab, 3);
    expect(shell.selectedTabs, isEmpty);
    expect(vetoes, 1);
    expect(shell.navigator.currentState!.canPop(), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'dirty note saves its draft before leaving and discards root jump',
    (tester) async {
      final shell = await _mount(tester);
      shell.push(NoteEditorPage(store: shell.store));
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
      final body = find.byWidgetPredicate(
        (widget) =>
            widget is TextField && widget.controller is NoteTextController,
      );
      const text = 'This unfinished paragraph must survive a widget jump.';
      await tester.enterText(body, text);
      await tester.pump(const Duration(milliseconds: 1));
      expect(await tester.runAsync(shell.store.hasNewDrafts), isFalse);

      // Invoke before the 350ms autosave. PopScope must run leave(), which saves
      // asynchronously; the root jump must stop rather than bypass that guard.
      await _follow(tester, shell, 'studli://app/library');
      expect(shell.selectedTabs, isEmpty);
      expect(shell.tab, 3);
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 50));
        if (find.byType(NoteEditorPage).evaluate().isEmpty) break;
      }
      await tester.pumpAndSettle();
      final rows = await tester.runAsync(
        () => shell.store.db.query(
          'meta',
          columns: ['key'],
          where: "key GLOB 'draft:new:*'",
        ),
      );
      final key = rows!.single['key'] as String;
      final draft = await tester.runAsync(() => shell.store.value(key));
      expect(draft, isA<Map>().having((value) => value['body'], 'body', text));
      expect(find.byType(NoteEditorPage), findsNothing);
      expect(find.text('Shell tab 3'), findsOneWidget);
      expect(
        shell.selectedTabs,
        isEmpty,
        reason: 'Do not replay the guarded link',
      );

      await _follow(tester, shell, 'studli://app/library');
      expect(shell.selectedTabs, [
        0,
      ], reason: 'A fresh user retry can now navigate');
      expect(find.text('Shell tab 0'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  for (final uri in ['https://app/library', 'studli://app/library/extra']) {
    testWidgets('invalid link $uri leaves the current route untouched', (
      tester,
    ) async {
      final shell = await _mount(tester);
      shell.push(const Scaffold(body: Text('Current detail')));
      await tester.pumpAndSettle();

      await _follow(tester, shell, uri);

      expect(find.text('Current detail'), findsOneWidget);
      expect(shell.tab, 3);
      expect(shell.selectedTabs, isEmpty);
      expect(shell.navigator.currentState!.canPop(), isTrue);
      expect(tester.takeException(), isNull);
    });
  }
}
