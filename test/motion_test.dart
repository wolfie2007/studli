import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_library/ui/design.dart';
import 'package:study_library/ui/tea_cup.dart';

class _PagerFixture extends StatefulWidget {
  final bool reduced;
  const _PagerFixture({super.key, this.reduced = false});
  @override
  State<_PagerFixture> createState() => _PagerFixtureState();
}

class _PagerFixtureState extends State<_PagerFixture>
    with SingleTickerProviderStateMixin {
  late final progress = AnimationController.unbounded(vsync: this);
  final lock = ValueNotifier(false);
  int selected = 0;
  int? jumpFrom;

  /// Mirrors the shell: a deliberate jump records where it started so the
  /// pager can exchange just the two pages involved.
  void select(int i) {
    if (i == selected) return;
    setState(() {
      jumpFrom = selected;
      selected = i;
    });
    if (widget.reduced) {
      progress.value = i.toDouble();
    } else {
      progress.animateWith(
        Motion.simulation(progress.value, i.toDouble(), progress.velocity),
      );
    }
  }

  /// Mirrors a nav tap on the tab we are already settling towards: the shell
  /// re-arms jumpFrom, re-commits the same tab and re-targets the spring.
  void retap() {
    setState(() => jumpFrom = selected);
    progress.animateWith(
      Motion.simulation(progress.value, selected.toDouble(), progress.velocity),
    );
  }

  @override
  void dispose() {
    progress.dispose();
    lock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    theme: libraryTheme(Brightness.light),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: widget.reduced),
      child: child!,
    ),
    home: Scaffold(
      body: PagerLock(
        locked: lock,
        child: MotionPager(
          progress: progress,
          selected: selected,
          jumpFrom: jumpFrom,
          onSettled: (i) => setState(() => selected = i),
          children: List.generate(
            4,
            (i) => ListView(
              key: PageStorageKey('root-$i'),
              children: [
                Text('root $i'),
                SizedBox(
                  height: 80,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SizedBox(width: 900, child: Text('horizontal $i')),
                  ),
                ),
                for (var row = 0; row < 30; row++)
                  SizedBox(height: 60, child: Text('$i row $row')),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: StudliNav(
        selected: selected,
        progress: progress,
        onTap: (i) {
          setState(() => selected = i);
          progress.animateWith(
            Motion.simulation(progress.value, i.toDouble(), progress.velocity),
          );
        },
        onDragStart: () {
          progress.stop();
          lock.value = true;
        },
        onDragUpdate: (target) => progress.value = target,
        onDragEnd: (target, velocity) {
          lock.value = false;
          setState(() => selected = target);
          progress.animateWith(
            Motion.simulation(progress.value, target.toDouble(), velocity),
          );
        },
      ),
    ),
  );
}

void main() {
  testWidgets('cup pauses offstage and stays idle in Lite mode', (
    tester,
  ) async {
    Widget cup({bool active = true, bool lite = false}) => MaterialApp(
      home: MotionScope(
        lite: lite,
        child: TickerMode(
          enabled: active,
          child: const Center(child: TeaCup()),
        ),
      ),
    );
    await tester.pumpWidget(cup());
    await tester.pump(const Duration(milliseconds: 32));
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    await tester.pumpWidget(cup(active: false));
    await tester.pump();
    expect(tester.binding.transientCallbackCount, 0);
    await tester.pumpWidget(cup(lite: true));
    await tester.pump();
    expect(tester.binding.transientCallbackCount, 0);
    await tester.pumpWidget(cup());
    await tester.pump();
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'a tap between frames still compresses without delaying activation',
    (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: PressScale(
              child: GestureDetector(
                onTap: () => taps++,
                child: const Text('Quick tap'),
              ),
            ),
          ),
        ),
      );
      double scale() => tester
          .widget<Transform>(
            find
                .descendant(
                  of: find.byType(PressScale),
                  matching: find.byType(Transform),
                )
                .first,
          )
          .transform
          .storage[0];
      await tester.tap(find.text('Quick tap'));
      expect(taps, 1);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 36));
      expect(scale(), lessThan(.997));
      await tester.pumpAndSettle();
      expect(scale(), 1);
    },
  );

  testWidgets('reversing a long jump keeps both pages in place', (
    tester,
  ) async {
    final key = GlobalKey<_PagerFixtureState>();
    await tester.pumpWidget(_PagerFixture(key: key));
    key.currentState!.select(3);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 65));
    final start = tester.getTopLeft(find.text('root 0'));
    final end = tester.getTopLeft(find.text('root 3'));
    key.currentState!.select(0);
    await tester.pump();
    expect(tester.getTopLeft(find.text('root 0')), start);
    expect(tester.getTopLeft(find.text('root 3')), end);
    expect(find.text('root 1'), findsNothing);
    expect(find.text('root 2'), findsNothing);
    await tester.pumpAndSettle();
    expect(key.currentState!.progress.value, 0);
  });

  testWidgets(
    'chrome reverses continuously and reduced motion stops the spring',
    (tester) async {
      Widget chrome(bool visible, {bool reduced = false}) => MediaQuery(
        data: MediaQueryData(disableAnimations: reduced),
        child: Center(
          child: ReaderChrome(
            visible: visible,
            direction: -1,
            child: const SizedBox(
              key: ValueKey('toolbar'),
              width: 200,
              height: 80,
            ),
          ),
        ),
      );
      double top() =>
          tester.getTopLeft(find.byKey(const ValueKey('toolbar'))).dy;
      await tester.pumpWidget(chrome(true));
      final resting = top();
      await tester.pumpWidget(chrome(false));
      await tester.pump(const Duration(milliseconds: 60));
      final midway = top();
      expect(midway, inExclusiveRange(resting - 80, resting));
      await tester.pumpWidget(chrome(true));
      expect(top(), closeTo(midway, .01));
      await tester.pumpWidget(chrome(true, reduced: true));
      expect(top(), resting);
      await tester.pumpWidget(chrome(false, reduced: true));
      expect(top(), resting - 80);
    },
  );

  testWidgets('Undo reverses the row collapse from its current height', (
    tester,
  ) async {
    late StateSetter update;
    var visible = true;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, set) {
              update = set;
              return MotionList(
                children: [
                  if (visible)
                    const SizedBox(
                      key: ValueKey('row-a'),
                      height: 100,
                      child: Text('A'),
                    ),
                  const SizedBox(
                    key: ValueKey('row-b'),
                    height: 100,
                    child: Text('B'),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
    update(() => visible = false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    final during = tester.getSize(find.byType(SizeTransition).first).height;
    expect(during, inExclusiveRange(0, 100));
    update(() => visible = true);
    await tester.pump();
    expect(
      tester.getSize(find.byType(SizeTransition).first).height,
      closeTo(during, .01),
    );
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(SizeTransition).first).height, 100);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'pager follows drag, slow short drag returns, flick commits and indicator follows',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final key = GlobalKey<_PagerFixtureState>();
      await tester.pumpWidget(_PagerFixture(key: key));
      final gesture = await tester.startGesture(const Offset(220, 260));
      await gesture.moveBy(const Offset(-30, 0));
      await tester.pump();
      await gesture.moveBy(const Offset(-35, 0));
      await tester.pump();
      expect(key.currentState!.progress.value, greaterThan(0));
      expect(key.currentState!.progress.value, lessThan(1));
      await tester.pump(const Duration(milliseconds: 500));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(key.currentState!.selected, 0);
      expect(key.currentState!.progress.value, 0);
      await tester.flingFrom(
        const Offset(220, 260),
        const Offset(-70, 0),
        1500,
      );
      await tester.pumpAndSettle();
      expect(key.currentState!.selected, 1);
      expect(find.bySemanticsLabel('Favourites'), findsWidgets);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'nav bar drag scrubs the shared pager and release projects the tab',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final key = GlobalKey<_PagerFixtureState>();
      await tester.pumpWidget(_PagerFixture(key: key));
      final bar = tester.getRect(find.byType(StudliNav));
      // Cell 0 centre: side margin 20, indicator inset 3.5, four equal cells.
      final start = Offset(bar.left + 66, bar.center.dy);
      final pageZeroAtRest = tester.getTopLeft(find.text('root 0')).dx;
      final gesture = await tester.startGesture(start);
      await gesture.moveBy(const Offset(25, 0));
      await tester.pump();
      await gesture.moveBy(const Offset(18, 0));
      await tester.pump();
      expect(key.currentState!.lock.value, isTrue);
      expect(key.currentState!.progress.value, greaterThan(.5));
      expect(
        tester.getTopLeft(find.text('root 0')).dx,
        lessThan(pageZeroAtRest - 100),
        reason: 'the pager must scrub live with the nav drag',
      );
      await tester.pump(const Duration(milliseconds: 500));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(key.currentState!.lock.value, isFalse);
      expect(key.currentState!.selected, 1);
      expect(key.currentState!.progress.value, closeTo(1, .01));
      await tester.flingFrom(start, const Offset(120, 0), 1500);
      await tester.pumpAndSettle();
      expect(key.currentState!.selected, 3);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'edge, diagonal, nested horizontal scroll and selection lock do not change root',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final key = GlobalKey<_PagerFixtureState>();
      await tester.pumpWidget(_PagerFixture(key: key));
      await tester.dragFrom(const Offset(12, 260), const Offset(200, 0));
      await tester.pumpAndSettle();
      expect(key.currentState!.selected, 0);
      await tester.dragFrom(const Offset(220, 260), const Offset(-90, -130));
      await tester.pumpAndSettle();
      expect(key.currentState!.selected, 0);
      await tester.dragFrom(const Offset(220, 65), const Offset(-100, 0));
      await tester.pumpAndSettle();
      expect(key.currentState!.selected, 0);
      key.currentState!.lock.value = true;
      await tester.flingFrom(
        const Offset(220, 260),
        const Offset(-220, 0),
        1800,
      );
      await tester.pumpAndSettle();
      expect(key.currentState!.selected, 0);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'interrupted settle reverses from current position and reduced motion retains swipes',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final key = GlobalKey<_PagerFixtureState>();
      await tester.pumpWidget(_PagerFixture(key: key));
      key.currentState!.progress.animateWith(Motion.simulation(0, 1, 0));
      await tester.pump(const Duration(milliseconds: 45));
      final before = key.currentState!.progress.value;
      final gesture = await tester.startGesture(const Offset(160, 260));
      await gesture.moveBy(const Offset(45, 0));
      await tester.pump();
      await gesture.moveBy(const Offset(60, 0));
      await tester.pump();
      expect(key.currentState!.progress.value, lessThan(before));
      await gesture.up();
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox.shrink());
      final reduced = GlobalKey<_PagerFixtureState>();
      await tester.pumpWidget(_PagerFixture(key: reduced, reduced: true));
      await tester.flingFrom(
        const Offset(220, 260),
        const Offset(-180, 0),
        1800,
      );
      await tester.pumpAndSettle();
      expect(reduced.currentState!.selected, 1);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'a jump across tabs exchanges two pages and never sweeps the ones between',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final key = GlobalKey<_PagerFixtureState>();
      await tester.pumpWidget(_PagerFixture(key: key));
      final width = tester.getSize(find.byType(MotionPager)).width;
      expect(find.text('root 0'), findsOneWidget);
      expect(find.text('root 3'), findsNothing);

      key.currentState!.select(3);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));

      // Only the page we left and the page we land on may be visible; the
      // tabs in between used to fly past as the pager crossed them.
      expect(
        find.text('root 0'),
        findsOneWidget,
        reason: 'the page we left stays on screen while it travels out',
      );
      expect(
        find.text('root 3'),
        findsOneWidget,
        reason: 'the page we land on travels in from the side we moved to',
      );
      expect(find.text('root 1'), findsNothing);
      expect(find.text('root 2'), findsNothing);
      expect(
        key.currentState!.progress.value,
        inExclusiveRange(0, 3),
        reason: 'the jump still settles through the shared spring',
      );

      final leaving = tester.getTopLeft(find.text('root 0')).dx;
      final arriving = tester.getTopLeft(find.text('root 3')).dx;
      expect(leaving, lessThan(0), reason: 'the old page is leaving');
      expect(
        arriving,
        greaterThan(0),
        reason: 'the new page is still arriving',
      );
      expect(
        arriving - leaving,
        inInclusiveRange(width * .93, width * 1.001),
        reason: 'the two pages stay one page apart instead of a carousel gap',
      );

      await tester.pumpAndSettle();
      expect(key.currentState!.selected, 3);
      expect(key.currentState!.progress.value, closeTo(3, .01));
      expect(find.text('root 3'), findsOneWidget);
      expect(find.text('root 0'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets('retapping a tab mid-jump keeps the exchange and does not snap', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final key = GlobalKey<_PagerFixtureState>();
    await tester.pumpWidget(_PagerFixture(key: key));
    key.currentState!.select(3);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    final leaving = tester.getTopLeft(find.text('root 0')).dx;
    key.currentState!.retap();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.text('root 1'), findsNothing);
    expect(find.text('root 2'), findsNothing);
    expect(
      tester.getTopLeft(find.text('root 0')).dx,
      lessThan(leaving),
      reason: 'the outgoing page keeps travelling instead of snapping back',
    );
    await tester.pumpAndSettle();
    expect(key.currentState!.selected, 3);
    expect(key.currentState!.progress.value, closeTo(3, .01));
    expect(find.text('root 3'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets(
    'interrupting a jump lands on the tapped tab without a middle page',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final key = GlobalKey<_PagerFixtureState>();
      await tester.pumpWidget(_PagerFixture(key: key));
      key.currentState!.select(3);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      key.currentState!.select(1);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      expect(find.text('root 2'), findsNothing);
      expect(find.text('root 3'), findsNothing);
      expect(find.text('root 1'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(key.currentState!.selected, 1);
      expect(key.currentState!.progress.value, closeTo(1, .01));
      expect(find.text('root 1'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets('a reduced-motion jump lands on the target with no sweep', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final key = GlobalKey<_PagerFixtureState>();
    await tester.pumpWidget(_PagerFixture(key: key, reduced: true));
    key.currentState!.select(3);
    await tester.pump();
    expect(key.currentState!.progress.value, 3);
    expect(find.text('root 3'), findsOneWidget);
    expect(find.text('root 1'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('predictive back slides the current page right and cancels', (
    tester,
  ) async {
    late MaterialPageRoute<void> route;
    await tester.pumpWidget(
      MaterialApp(
        theme: libraryTheme(Brightness.light),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () {
                route = MaterialPageRoute<void>(
                  builder: (_) => const Scaffold(
                    body: Align(
                      alignment: Alignment.topLeft,
                      child: Text('Front page'),
                    ),
                  ),
                );
                Navigator.push(context, route);
              },
              child: const Text('Previous page'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Previous page'));
    await tester.pumpAndSettle();
    final before = tester.getTopLeft(find.text('Front page'));
    route.handleStartBackGesture(progress: 1);
    route.handleUpdateBackGestureProgress(progress: .6);
    await tester.pump();
    final during = tester.getTopLeft(find.text('Front page'));
    expect(during.dx, greaterThan(before.dx + 10));
    expect(during.dy, closeTo(before.dy, .1));
    route.handleCancelBackGesture();
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('Front page')).dx,
      closeTo(before.dx, .1),
    );
  });

  testWidgets('Android back gesture tracks, cancels and commits', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: libraryTheme(Brightness.light),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => const Scaffold(
                    body: Align(
                      alignment: Alignment.topLeft,
                      child: Text('Front'),
                    ),
                  ),
                ),
              ),
              child: const Text('Behind'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Behind'));
    await tester.pumpAndSettle();
    Future<void> event(String method, [Map<String, Object>? args]) async {
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'flutter/backgesture',
        const StandardMethodCodec().encodeMethodCall(MethodCall(method, args)),
        (_) {},
      );
      await tester.pump();
    }

    final initial = tester.getTopLeft(find.text('Front'));
    final start = <String, Object>{
      'touchOffset': <double>[5, 300],
      'progress': 0.0,
      'swipeEdge': 0,
    };
    final update = <String, Object>{
      'x': 100.0,
      'y': 300.0,
      'progress': 0.4,
      'swipeEdge': 0,
    };
    await event('startBackGesture', start);
    await event('updateBackGestureProgress', update);
    expect(
      tester.getTopLeft(find.text('Front')).dx,
      greaterThan(initial.dx + 10),
    );
    expect(find.text('Behind'), findsOneWidget);
    await event('cancelBackGesture');
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Front')).dx, closeTo(initial.dx, .1));
    await event('startBackGesture', start);
    await event('updateBackGestureProgress', update);
    await event('commitBackGesture');
    await tester.pumpAndSettle();
    expect(find.text('Front'), findsNothing);
    expect(find.text('Behind'), findsOneWidget);
  });

  testWidgets(
    'predictive Back can repeatedly cancel then commit with the shared dock',
    (tester) async {
      late MaterialPageRoute<void> route;
      await tester.pumpWidget(
        MaterialApp(
          theme: libraryTheme(Brightness.light),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () {
                    route = MaterialPageRoute<void>(
                      builder: (_) => Scaffold(
                        body: const Center(
                          child: SharedElement(
                            tag: 'back-card',
                            child: Text('Destination'),
                          ),
                        ),
                        bottomNavigationBar: StudliNav(
                          selected: 0,
                          onTap: (_) {},
                        ),
                      ),
                    );
                    Navigator.push(context, route);
                  },
                  child: const SharedElement(
                    tag: 'back-card',
                    child: Text('Open route'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open route'));
      await tester.pumpAndSettle();
      for (final progress in [.95, .6, .1]) {
        route.handleStartBackGesture(progress: 1);
        route.handleUpdateBackGestureProgress(progress: progress);
        await tester.pump();
        expect(route.popGestureInProgress, isTrue);
        route.handleCancelBackGesture();
        await tester.pumpAndSettle();
        expect(route.isCurrent, isTrue);
        expect(route.popGestureInProgress, isFalse);
        expect(find.bySemanticsLabel('Settings').hitTestable(), findsWidgets);
        expect(tester.takeException(), isNull);
      }
      route.handleStartBackGesture(progress: 1);
      route.handleUpdateBackGestureProgress(progress: .4);
      route.handleCommitBackGesture();
      await tester.pumpAndSettle();
      expect(find.text('Open route'), findsOneWidget);
      expect(find.text('Destination'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'page route settles full screen and pops back with no container peephole',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: libraryTheme(Brightness.light),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          const Scaffold(body: Center(child: Text('Opened'))),
                    ),
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(
        find.byType(OverflowBox),
        findsNothing,
        reason: 'arriving pages never build the old clipping peephole',
      );
      expect(find.byType(ClipRRect), findsNothing);
      await tester.pumpAndSettle();
      expect(find.text('Opened'), findsOneWidget);
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(find.byType(OverflowBox), findsNothing);
      expect(find.text('Opened'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.text('Opened'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('page route still arrives under the lite tier', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: libraryTheme(Brightness.light),
        builder: (context, child) => MotionScope(lite: true, child: child!),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        const Scaffold(body: Center(child: Text('Opened'))),
                  ),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('Opened'), findsOneWidget);
    expect(find.byType(OverflowBox), findsNothing);
    expect(find.byType(ClipRRect), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'sheet can reverse during entrance and dialog keeps visible dismiss controls',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: libraryTheme(Brightness.light),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => sheet(
                  context,
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      sheetHeader(context, 'Actions'),
                      const Text('A calm sheet'),
                    ],
                  ),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pump(const Duration(milliseconds: 60));
      final context = tester.element(find.text('A calm sheet'));
      Navigator.pop(context);
      await tester.pumpAndSettle();
      expect(find.text('A calm sheet'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a press belongs to the deepest pressable, not its row', (
    tester,
  ) async {
    final outer = GlobalKey();
    final inner = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        theme: libraryTheme(Brightness.light),
        home: Scaffold(
          body: Center(
            child: PressScale(
              key: outer,
              child: InkWell(
                onTap: () {},
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: PressScale(
                    key: inner,
                    child: FilledButton(
                      onPressed: () {},
                      child: const Text('Retry'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    double scaleOf(Key key) => tester
        .widget<Transform>(
          find
              .descendant(of: find.byKey(key), matching: find.byType(Transform))
              .first,
        )
        .transform
        .storage[0];

    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(inner)),
    );
    // The first frame starts the ticker; the second advances the spring.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));

    expect(scaleOf(inner), lessThan(1));
    expect(
      scaleOf(outer),
      1,
      reason: 'the row must not flinch with the button',
    );

    await gesture.up();
    await tester.pumpAndSettle();
    expect(scaleOf(inner), 1);
    expect(scaleOf(outer), 1);
  });
}
