import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:study_library/core/indexer.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/main.dart';
import 'package:study_library/ui/design.dart';
import 'package:study_library/ui/library_shell.dart';

Future<void> mount(
  WidgetTester tester, {
  ValueChanged<int>? tap,
  VoidCallback? start,
  ValueChanged<double>? update,
  void Function(int, double)? end,
  TextDirection direction = TextDirection.ltr,
  StudliSelectionActions? selection,
  double width = 390,
  double scale = 1,
  bool searchBadge = false,
  bool searchHasFailures = false,
  bool reduced = false,
}) async {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: libraryTheme(Brightness.light),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: reduced,
          size: Size(width, 844),
          textScaler: TextScaler.linear(scale),
        ),
        child: child!,
      ),
      home: Directionality(
        textDirection: direction,
        child: Scaffold(
          bottomNavigationBar: StudliNav(
            selected: 0,
            onTap: tap ?? (_) {},
            onDragStart: start,
            onDragUpdate: update,
            onDragEnd: end,
            selection: selection,
            searchBadge: searchBadge,
            searchHasFailures: searchHasFailures,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('selection actions never follow an external jump off Library', (
    tester,
  ) async {
    sqfliteFfiInit();
    late Directory directory;
    late LibraryStore store;
    await tester.runAsync(() async {
      directory = await Directory.systemTemp.createTemp('studli-navbar-review');
      store = LibraryStore(directory, factory: databaseFactoryFfiNoIsolate);
      await store.initialize();
      await store.saveProfile({'name': '', 'complete': true});
      final subject = await store.saveSubject('Navbar review subject');
      await store.saveNote(
        subjectId: subject,
        title: 'Navbar review note',
        body: 'Selection must stay with the Library tab.',
      );
    });
    final indexer = LibraryIndexer(store)..paused = true;
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(() async {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      indexer.close();
      await tester.runAsync(() async {
        await store.db.close();
        await directory.delete(recursive: true);
      });
    });
    Future<void> frames() async {
      for (var i = 0; i < 12; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await tester.pumpWidget(StudyLibraryApp(store: store, indexer: indexer));
    await frames();
    await tester.tap(find.text('Navbar review subject').first);
    await frames();
    await tester.longPress(find.text('Navbar review note').first);
    await frames();
    expect(
      tester.widget<StudliNav>(find.byType(StudliNav)).selection,
      isNotNull,
    );

    final dynamic shell = tester.state(find.byType(LibraryShell));
    shell.goToTab(3);
    await frames();
    var nav = tester.widget<StudliNav>(find.byType(StudliNav));
    expect(nav.selected, 3);
    expect(
      nav.selection,
      isNull,
      reason: 'Move / Star / Delete must not operate on a hidden subject (N01)',
    );
    expect(find.byKey(const ValueKey('nav-3')).hitTestable(), findsOneWidget);
    expect(find.text('Move').hitTestable(), findsNothing);

    shell.goToTab(0);
    await frames();
    nav = tester.widget<StudliNav>(find.byType(StudliNav));
    expect(
      nav.selection,
      isNotNull,
      reason: 'returning to Library restores the temporary selection mode',
    );
    expect(find.text('Move').hitTestable(), findsOneWidget);

    expect(find.byTooltip('Done'), findsOneWidget);
    expect(
      find.byTooltip('Add material'),
      findsNothing,
      reason: 'subject actions step aside while selection is active',
    );
    await tester.tap(find.byTooltip('Done'));
    await frames();
    nav = tester.widget<StudliNav>(find.byType(StudliNav));
    expect(nav.selection, isNull);
    expect(find.text('Move').hitTestable(), findsNothing);
    expect(find.byTooltip('Add material'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a tiny scrub starts from the lens, not half a tab away', (
    tester,
  ) async {
    double? value;
    await mount(tester, start: () {}, update: (v) => value = v, end: (_, _) {});
    final start = tester.getCenter(find.byKey(const ValueKey('nav-0')));
    final gesture = await tester.startGesture(start);
    await gesture.moveBy(const Offset(7, 0));
    await tester.pump();
    expect(value, closeTo(7 / 84.5, .02));
    await gesture.up();
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a scrub begun on another destination stays continuous', (
    tester,
  ) async {
    double? value;
    await mount(tester, start: () {}, update: (v) => value = v, end: (_, _) {});
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('nav-2'))),
    );
    await gesture.moveBy(const Offset(-7, 0));
    await tester.pump();
    expect(value, isNotNull);
    expect(value!.abs(), lessThan(.2));
    await gesture.up();
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('leaving the bar vertically cancels the pending tap', (
    tester,
  ) async {
    int? tapped;
    await mount(tester, tap: (i) => tapped = i);
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('nav-2'))),
    );
    await gesture.moveBy(const Offset(0, -160));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(tapped, isNull);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a canceled scrub settles at its origin with no momentum', (
    tester,
  ) async {
    int? target;
    double? velocity;
    await mount(
      tester,
      start: () {},
      update: (_) {},
      end: (i, v) {
        target = i;
        velocity = v;
      },
    );
    final start = tester.getCenter(find.byKey(const ValueKey('nav-0')));
    final gesture = await tester.startGesture(start);
    await gesture.moveTo(
      start + const Offset(10, 0),
      timeStamp: const Duration(milliseconds: 10),
    );
    await gesture.moveTo(
      start + const Offset(20, 0),
      timeStamp: const Duration(milliseconds: 20),
    );
    await gesture.moveTo(
      start + const Offset(30, 0),
      timeStamp: const Duration(milliseconds: 30),
    );
    await gesture.cancel();
    expect(target, 0);
    expect(velocity, 0);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('canceling a settled hold releases the surface compression', (
    tester,
  ) async {
    await mount(tester);
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('nav-0'))),
    );
    await tester.pumpAndSettle();
    double scale() => tester
        .widget<Transform>(
          find
              .ancestor(
                of: find.byType(StudliFrost),
                matching: find.byType(Transform),
              )
              .first,
        )
        .transform
        .storage[0];
    expect(scale(), lessThan(1));
    await gesture.cancel();
    await tester.pumpAndSettle();
    expect(scale(), closeTo(1, .0005));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a second finger never takes over the first press', (
    tester,
  ) async {
    int? tapped;
    await mount(tester, tap: (i) => tapped = i);
    final first = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('nav-0'))),
      pointer: 1,
    );
    final second = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('nav-3'))),
      pointer: 2,
    );
    await second.up();
    expect(tapped, isNull);
    await first.up();
    expect(tapped, 0);
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('RTL physical taps match the visible destination', (
    tester,
  ) async {
    int? tapped;
    await mount(tester, direction: TextDirection.rtl, tap: (i) => tapped = i);
    await tester.tap(find.byKey(const ValueKey('nav-2')));
    expect(tapped, 2);
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final (width, scale, count) in [(390.0, 1.0, 12), (320.0, 2.0, 12)]) {
    testWidgets(
      'selection toolbar fits at ${width.toInt()}px and ${scale}x text',
      (tester) async {
        final counter = ValueNotifier(count);
        addTearDown(counter.dispose);
        await mount(
          tester,
          width: width,
          scale: scale,
          selection: StudliSelectionActions(
            count: counter,
            onMove: () {},
            onStar: () {},
            onDelete: () {},
          ),
        );
        expect(tester.takeException(), isNull);
        expect(find.byTooltip('Move').hitTestable(), findsOneWidget);
        expect(find.byTooltip('Star').hitTestable(), findsOneWidget);
        expect(find.byTooltip('Delete').hitTestable(), findsOneWidget);
        await tester.tap(find.byTooltip('Delete'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets('keyboard focus and activation reach every destination', (
    tester,
  ) async {
    int? tapped;
    await mount(tester, tap: (i) => tapped = i);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(tapped, 0);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(tapped, 1);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('focus alone no longer hides the bar; a real inset still does', (
    tester,
  ) async {
    sqfliteFfiInit();
    late Directory directory;
    late LibraryStore store;
    await tester.runAsync(() async {
      directory = await Directory.systemTemp.createTemp('studli-navbar-focus');
      store = LibraryStore(directory, factory: databaseFactoryFfiNoIsolate);
      await store.initialize();
      await store.saveProfile({'name': '', 'complete': true});
      await store.saveSubject('Focus subject');
    });
    final indexer = LibraryIndexer(store)..paused = true;
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(() async {
      tester.view.resetViewInsets();
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      indexer.close();
      await tester.runAsync(() async {
        await store.db.close();
        await directory.delete(recursive: true);
      });
    });
    Future<void> frames() async {
      for (var i = 0; i < 12; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await tester.pumpWidget(StudyLibraryApp(store: store, indexer: indexer));
    await frames();
    await tester.tap(find.byKey(const ValueKey('nav-1')));
    await frames();
    await tester.tap(find.byType(TextField).hitTestable().first);
    await frames();
    expect(FocusManager.instance.primaryFocus, isNotNull);

    tester.testTextInput.hide();
    await frames();
    expect(
      tester.widget<StudliNav>(find.byType(StudliNav)).visible,
      isTrue,
      reason: 'focus is not a keyboard: the bar must return (N08)',
    );

    tester.view.viewInsets = const FakeViewPadding(bottom: 320);
    await frames();
    expect(
      tester.widget<StudliNav>(find.byType(StudliNav)).visible,
      isFalse,
      reason: 'a real keyboard inset still steps the bar aside',
    );

    tester.view.resetViewInsets();
    await frames();
    expect(
      tester.widget<StudliNav>(find.byType(StudliNav)).visible,
      isTrue,
      reason: 'dismissing the IME restores navigation even if focus remains',
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Library announces search failures and uses the attention dot', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await mount(tester, searchHasFailures: true);
    final search = find.bySemanticsLabel('Library');
    expect(search, findsWidgets);
    expect(
      tester.getSemantics(search.first).value,
      'Some files need text extraction retry',
    );
    semantics.dispose();
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('reduced motion removes badge entrance animation', (
    tester,
  ) async {
    await mount(tester, searchBadge: true, reduced: true);
    final scales = tester.widgetList<AnimatedScale>(
      find.descendant(
        of: find.byType(StudliNav),
        matching: find.byType(AnimatedScale),
      ),
    );
    expect(scales, isNotEmpty);
    expect(scales.map((scale) => scale.duration), everyElement(Duration.zero));
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
