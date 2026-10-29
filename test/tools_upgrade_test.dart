import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/core/platform_bridge.dart';
import 'package:study_library/features/tools/bill_roulette_page.dart';
import 'package:study_library/features/tools/imposter_game_page.dart';
import 'package:study_library/features/tools/imposter_logic.dart';
import 'package:study_library/features/tools/roulette_logic.dart';
import 'package:study_library/features/tools/scan_document.dart';
import 'package:study_library/features/tools/scan_page.dart';
import 'package:study_library/ui/design.dart';

class _Store extends LibraryStore {
  _Store() : super(Directory.systemTemp, factory: databaseFactoryFfiNoIsolate);
  @override
  Future<void> setSettings(
    Map<String, Object?> patch, {
    bool notify = true,
  }) async {
    settings.addAll(patch);
  }
}

Widget _host(Widget page, {double scale = 1}) => MaterialApp(
  theme: libraryTheme(Brightness.light),
  home: Builder(
    builder: (context) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(scale)),
      child: MotionScope(haptics: false, child: page),
    ),
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(PlatformBridge.channel, (_) async => null);
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(PlatformBridge.channel, null);
  });

  test(
    'wheel pointer lands inside every chosen sector from any orientation',
    () {
      for (var count = 2; count <= 24; count++) {
        for (var winner = 0; winner < count; winner++) {
          for (final current in [0.0, pi / 2, 22 * pi]) {
            final end = rouletteLanding(current, count, winner);
            expect(end - current, greaterThanOrEqualTo(10 * pi));
            expect(((-end % (2 * pi)) / (2 * pi / count)).floor(), winner);
          }
        }
      }
    },
  );
  test('word history excludes recent words and safely exhausts a pack', () {
    final round = ImposterRound.create(
      players: ['A', 'B', 'C'],
      random: Random(1),
      category: 'Food',
      excludedWords: imposterWords['Food']!.take(20),
    );
    expect(imposterWords['Food']!.skip(20), contains(round.word));
    final fallback = ImposterRound.create(
      players: ['A', 'B', 'C'],
      random: Random(1),
      category: 'Food',
      previousWord: round.word,
      excludedWords: imposterWords['Food']!,
    );
    expect(fallback.word, isNot(round.word));
  });

  testWidgets(
    'successful recovery clears its failure and allows Back during lookup',
    (tester) async {
      var reads = 0;
      final recovered = Completer<Object?>();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(PlatformBridge.channel, (call) async {
            if (call.method != 'latestScan') return null;
            if (reads++ == 0) {
              throw PlatformException(code: 'services', message: 'Old failure');
            }
            return recovered.future;
          });
      await tester.pumpWidget(_host(const ScanPage()));
      await tester.pump();
      expect(find.text('Old failure'), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(tester.widget<PopScope>(find.byType(PopScope)).canPop, isTrue);
      recovered.complete(null);
      await tester.pump();
      await tester.pump();
      expect(reads, 2);
      expect(find.text('Old failure'), findsNothing);
      expect(find.text('Update Play services'), findsNothing);
    },
  );

  testWidgets('wheel has one simple spin action at 320dp 2x', (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      _host(BillRoulettePage(random: Random(1)), scale: 2),
    );
    expect(find.text('Fingers'), findsNothing);
    expect(
      tester.getSize(find.byKey(const ValueKey('roulette-wheel'))).width,
      greaterThan(200),
    );
    expect(find.text('Spin wheel'), findsOneWidget);
    await tester.ensureVisible(find.text('Spin wheel'));
    await tester.tap(find.text('Spin wheel'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));
    expect(find.textContaining(' pays'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('wheel names reject oversized groups and long names', () {
    expect(
      () => rouletteNames(List.generate(25, (i) => 'Player $i').join('\n')),
      throwsFormatException,
    );
    expect(
      () => rouletteNames('${List.filled(33, 'a').join()}\nB'),
      throwsFormatException,
    );
    expect(rouletteNames(' A\nB\n\n'), ['A', 'B']);
  });
  testWidgets('duplicate seats stay distinct through handoff and accusation', (
    tester,
  ) async {
    final store = _Store()
      ..settings.addAll({
        'tools:imposter:count': 3,
        'tools:imposter:names': ['Sam', 'Sam', 'Lee'],
      });
    await tester.pumpWidget(
      _host(ImposterGamePage(store: store, random: Random(2))),
    );
    await tester.pump();
    await tester.tap(find.text('Start round'));
    await tester.pump();
    expect(find.text('Sam · 1'), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      await tester.ensureVisible(find.text('Reveal role'));
      await tester.tap(find.text('Reveal role'));
      await tester.pump();
      await tester.ensureVisible(find.text('Hide & pass'));
      await tester.tap(find.text('Hide & pass'));
      await tester.pump();
      if (i == 0) expect(find.text('Sam · 2'), findsOneWidget);
    }
    await tester.tap(find.text('Choose suspect'));
    await tester.pump();
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Reveal result'),
          )
          .onPressed,
      isNull,
    );
    await tester.tap(find.byKey(const ValueKey('suspect-1')));
    await tester.pump();
    await tester.ensureVisible(find.text('Reveal result'));
    await tester.tap(find.text('Reveal result'));
    await tester.pump();
    expect(
      find.textContaining('Imposter caught').evaluate().length +
          find.textContaining('Imposter escaped').evaluate().length,
      1,
    );
    expect(find.text('Next round'), findsOneWidget);
  });

  testWidgets('privacy failure has a working retry before exposing roles', (
    tester,
  ) async {
    var attempts = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(PlatformBridge.channel, (call) async {
          if (call.method == 'setToolPrivacy' &&
              (call.arguments as Map)['enabled'] == true &&
              attempts++ == 0) {
            throw PlatformException(code: 'privacy');
          }
          return null;
        });
    await tester.pumpWidget(_host(ImposterGamePage(store: _Store())));
    await tester.pump();
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Start round'),
          )
          .onPressed,
      isNull,
    );
    await tester.ensureVisible(find.text('Retry protection'));
    await tester.tap(find.text('Retry protection'));
    await tester.pump();
    await tester.pump();
    await tester.tap(find.text('Start round'));
    await tester.pump();
    expect(find.text('Reveal role'), findsOneWidget);
    expect(find.byKey(const ValueKey('imposter-secret')), findsNothing);
  });

  test('scan titles and receipts validate without losing Unicode names', () {
    expect(validateScanTitle('  Lecture 3  '), 'Lecture 3');
    expect(validateScanTitle('Lecture 3.PDF'), 'Lecture 3');
    expect(
      validateScanTitle(List.filled(20, '👨‍👩‍👧‍👦').join()),
      isNotEmpty,
    );
    expect(() => validateScanTitle('Folder/file'), throwsFormatException);
    expect(() => validateScanTitle(''), throwsFormatException);
    expect(
      () => ScanDocument.fromMap({'path': '', 'pages': 0, 'bytes': 0}),
      throwsFormatException,
    );
    final scan = ScanDocument.fromMap({
      'path': '/scan.pdf',
      'pages': 2,
      'bytes': 42,
      'createdAt': 1,
      'title': 'Lecture',
    });
    expect(scan.named('Workshop').filename, 'Workshop.pdf');
  });

  test(
    'subject saves deduplicate and survive replacing the retained scan',
    () async {
      sqfliteFfiInit();
      final root = await Directory.systemTemp.createTemp('studli-scan-library');
      final store = LibraryStore(root, factory: databaseFactoryFfiNoIsolate);
      try {
        await store.initialize();
        final a = await store.saveSubject('Physics');
        final b = await store.saveSubject('Maths');
        final file = File('${root.path}/scan-source.pdf');
        await file.writeAsString('%PDF-1.4\nfixture\n%%EOF');
        final scan = ScanDocument(
          path: file.path,
          pages: 1,
          bytes: await file.length(),
          title: 'Lecture 3',
        );
        final first = await saveScanToSubject(store, scan, a);
        expect(await saveScanToSubject(store, scan, a), first);
        final second = await saveScanToSubject(store, scan, b);
        expect(second, isNot(first));
        expect(await saveScanToSubject(store, scan, b), second);
        await file.delete();
        final material = (await store.item(first))!;
        expect(material.title, 'Lecture 3');
        expect(await store.fileFor(material.fileId!).exists(), isTrue);
        expect((await store.materials(subjectId: a)).length, 1);
        expect((await store.materials(subjectId: b)).length, 1);
      } finally {
        await store.db.close();
        await root.delete(recursive: true);
      }
    },
  );
}
