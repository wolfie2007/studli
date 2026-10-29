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
import 'package:study_library/ui/design.dart';

class _SequenceRandom implements Random {
  _SequenceRandom(this.values);
  final List<int> values;
  int calls = 0;
  @override
  int nextInt(int max) {
    final value = values[calls++];
    expect(value, inInclusiveRange(0, max - 1));
    return value;
  }

  @override
  bool nextBool() => throw UnimplementedError();
  @override
  double nextDouble() => throw UnimplementedError();
}

class _MemoryStore extends LibraryStore {
  _MemoryStore()
    : super(Directory.systemTemp, factory: databaseFactoryFfiNoIsolate);
  @override
  Future<void> setSettings(
    Map<String, Object?> patch, {
    bool notify = true,
  }) async {
    expect(
      notify,
      isFalse,
      reason: 'Tool setup must not refresh library/widgets.',
    );
    settings.addAll(patch);
  }
}

Widget _host(Widget page, {double scale = 1, bool reduced = false}) =>
    MaterialApp(
      theme: libraryTheme(Brightness.light),
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
            disableAnimations: reduced,
          ),
          child: MotionScope(haptics: false, child: page),
        ),
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(PlatformBridge.channel, (call) async => null);
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(PlatformBridge.channel, null);
  });

  test('roulette gives every entry a selectable equal-width random index', () {
    final entries = ['A', 'B', 'C', 'D'];
    for (var i = 0; i < entries.length; i++) {
      final random = _SequenceRandom([i]);
      final draw = RouletteDraw.choose(entries, random);
      expect(draw.winner, entries[i]);
      expect(random.calls, 1);
      entries[0] = 'Changed';
      expect(draw.participants.length, 4);
      expect(() => draw.participants.add('E'), throwsUnsupportedError);
    }
    expect(
      () => RouletteDraw.choose(['A'], _SequenceRandom([])),
      throwsArgumentError,
    );
  });

  test(
    'imposter round has one role, shared word, bounded setup and fresh word',
    () {
      final names = ['A', 'B', 'C'];
      for (var imposter = 0; imposter < names.length; imposter++) {
        final round = ImposterRound.create(
          players: names,
          random: _SequenceRandom([0, imposter]),
          category: 'Food',
        );
        expect(round.imposterIndex, imposter);
        expect(
          List.generate(3, round.roleFor).where((v) => v == 'Imposter'),
          hasLength(1),
        );
        expect(
          List.generate(3, round.roleFor).where((v) => v == round.word),
          hasLength(2),
        );
        final next = ImposterRound.create(
          players: names,
          random: _SequenceRandom([0, 0]),
          category: 'Food',
          previousWord: round.word,
        );
        expect(next.word, isNot(round.word));
        expect(() => round.players.clear(), throwsUnsupportedError);
      }
      expect(
        () => ImposterRound.create(players: ['A', 'B'], random: Random(1)),
        throwsArgumentError,
      );
      expect(
        () => ImposterRound.create(
          players: List.filled(13, 'A'),
          random: Random(1),
        ),
        throwsArgumentError,
      );
      expect(
        () => ImposterRound.create(
          players: names,
          random: Random(1),
          category: 'Missing',
        ),
        throwsArgumentError,
      );
    },
  );

  testWidgets(
    'wheel effects follow movement and stay quiet after backgrounding',
    (tester) async {
      final sounds = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(PlatformBridge.channel, (call) async {
            if (call.method == 'playInteractionSound') {
              sounds.add(call.arguments['sound'] as String);
            }
            return null;
          });
      await tester.pumpWidget(
        _host(BillRoulettePage(random: _SequenceRandom([1, 0]))),
      );
      await tester.tap(find.text('Spin wheel'));
      await tester.pump();
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(sounds, contains('tick'));
      expect(sounds.where((s) => s == 'result').length, 1);
      sounds.clear();
      await tester.tap(find.text('Spin again'));
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(sounds, isEmpty);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    },
  );

  testWidgets('wheel locks one draw through repeated taps and interruption', (
    tester,
  ) async {
    final random = _SequenceRandom([1, 0]);
    await tester.pumpWidget(_host(BillRoulettePage(random: random)));
    expect(find.text('Fingers'), findsNothing);
    await tester.tap(find.text('Spin wheel'));
    await tester.pump();
    await tester.tap(find.text('Spin again'));
    await tester.pump();
    expect(random.calls, 1);
    expect(find.text('Spinning…'), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(find.text('Player 2 pays'), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(random.calls, 1);
    await tester.ensureVisible(find.text('Spin again'));
    await tester.tap(find.text('Spin again'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));
    expect(find.text('Player 1 pays'), findsOneWidget);
    expect(random.calls, 2);
  });

  testWidgets('players edit validates names and reduced motion picks once', (
    tester,
  ) async {
    final random = _SequenceRandom([1]);
    await tester.pumpWidget(
      _host(BillRoulettePage(random: random), reduced: true),
    );
    await tester.tap(find.byKey(const ValueKey('roulette-edit-players')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'A');
    await tester.tap(find.text('Save players'));
    await tester.pump();
    expect(
      find.text('Enter at least two names, one per line.'),
      findsOneWidget,
    );
    await tester.enterText(find.byType(TextField), 'A\nB\nC');
    await tester.tap(find.text('Save players'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Spin wheel'));
    await tester.pump();
    expect(find.text('B pays'), findsOneWidget);
    expect(random.calls, 1);
    await tester.pumpWidget(
      _host(BillRoulettePage(random: random), reduced: true, scale: 1.3),
    );
    await tester.pump();
    expect(find.text('B pays'), findsOneWidget);
    expect(random.calls, 1);
  });
  testWidgets(
    'game hides private semantics on lifecycle and preserves assignments through handoffs',
    (tester) async {
      final random = _SequenceRandom([0, 1, 0, 2]);
      final store = _MemoryStore();
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(ImposterGamePage(store: store, random: random)),
      );
      await tester.pump();
      await tester.tap(find.text('Start round'));
      await tester.pump();
      expect(find.byKey(const ValueKey('imposter-secret')), findsNothing);
      expect(find.bySemanticsLabel('Mango'), findsNothing);
      await tester.tap(find.text('Reveal role'));
      await tester.pump();
      expect(find.text('Mango'), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(find.text('Mango'), findsNothing);
      expect(find.bySemanticsLabel('Mango'), findsNothing);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(find.text('Mango'), findsNothing);
      await tester.tap(find.text('Reveal role'));
      await tester.pump();
      expect(find.text('Mango'), findsOneWidget);
      expect(random.calls, 2);
      await tester.tap(find.text('Hide & pass'));
      await tester.pump();
      expect(find.text('Player 2'), findsOneWidget);
      expect(find.text('Mango'), findsNothing);
      await tester.tap(find.text('Reveal role'));
      await tester.pump();
      expect(find.text('Imposter'), findsOneWidget);
      expect(find.text('Mango'), findsNothing);
      await tester.tap(find.text('Hide & pass'));
      await tester.pump();
      for (var i = 0; i < 2; i++) {
        await tester.tap(find.text('Reveal role'));
        await tester.pump();
        await tester.tap(find.text('Hide & pass'));
        await tester.pump();
      }
      expect(find.text('Discuss'), findsOneWidget);
      await tester.tap(find.text('Choose suspect'));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('suspect-1')));
      await tester.pump();
      expect(find.text('Mango'), findsNothing);
      await tester.tap(find.text('Reveal result'));
      await tester.pump();
      expect(find.text('Player 2'), findsOneWidget);
      expect(find.text('Mango'), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(find.text('Mango'), findsNothing);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.tap(find.text('Reveal result'));
      await tester.pump();
      await tester.tap(find.text('Next round'));
      await tester.pump();
      await tester.tap(find.text('Reveal role'));
      await tester.pump();
      expect(find.text('Mango'), findsNothing);
      expect(random.calls, 4);
      semantics.dispose();
    },
  );

  testWidgets(
    'game count stays within 3–12 and narrow large-text setup is usable',
    (tester) async {
      tester.view.physicalSize = const Size(320, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = _MemoryStore()..settings['tools:imposter:count'] = 3;
      await tester.pumpWidget(_host(ImposterGamePage(store: store), scale: 2));
      await tester.pump();
      var remove = tester.widget<AppIconButton>(
        find.byWidgetPredicate(
          (w) => w is AppIconButton && w.semanticLabel == 'Remove player',
        ),
      );
      expect(remove.onPressed, isNull);
      for (var i = 0; i < 9; i++) {
        await tester.tap(find.bySemanticsLabel('Add player'));
        await tester.pump();
      }
      final add = tester.widget<AppIconButton>(
        find.byWidgetPredicate(
          (w) => w is AppIconButton && w.semanticLabel == 'Add player',
        ),
      );
      expect(add.onPressed, isNull);
      await tester.ensureVisible(find.text('Start round'));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'saved optional names are reused without changing default labels',
    (tester) async {
      final store = _MemoryStore();
      await tester.pumpWidget(
        _host(ImposterGamePage(store: store, random: _SequenceRandom([0, 1]))),
      );
      await tester.pump();
      await tester.ensureVisible(find.byKey(const ValueKey('edit-player-0')));
      await tester.tap(find.byKey(const ValueKey('edit-player-0')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'Sam');
      await tester.ensureVisible(find.text('Save names'));
      await tester.tap(find.text('Save names'));
      await tester.pumpAndSettle();
      expect((store.settings['tools:imposter:names'] as List).first, 'Sam');
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        _host(ImposterGamePage(store: store, random: _SequenceRandom([0, 1]))),
      );
      await tester.pump();
      await tester.tap(find.text('Start round'));
      await tester.pump();
      expect(find.text('Sam'), findsOneWidget);
      await tester.tap(find.text('Reveal role'));
      await tester.pump();
      await tester.tap(find.text('Hide & pass'));
      await tester.pump();
      expect(find.text('Player 2'), findsOneWidget);
    },
  );

  testWidgets(
    'Back hides a role and keeping the round preserves its assignment',
    (tester) async {
      final store = _MemoryStore();
      final random = _SequenceRandom([0, 1]);
      await tester.pumpWidget(
        MaterialApp(
          theme: libraryTheme(Brightness.light),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        ImposterGamePage(store: store, random: random),
                  ),
                ),
                child: const Text('Open game'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open game'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Start round'));
      await tester.pump();
      await tester.tap(find.text('Reveal role'));
      await tester.pumpAndSettle();
      expect(find.text('Mango'), findsOneWidget);
      final context = tester.element(find.byType(ImposterGamePage));
      await Navigator.of(context).maybePop();
      await tester.pumpAndSettle();
      expect(find.text('End this round?'), findsOneWidget);
      expect(find.text('Mango'), findsNothing);
      await tester.tap(find.text('Keep playing'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reveal role'));
      await tester.pumpAndSettle();
      expect(find.text('Mango'), findsOneWidget);
      expect(random.calls, 2);
      await Navigator.of(context).maybePop();
      await tester.pumpAndSettle();
      await tester.tap(find.text('End round'));
      await tester.pumpAndSettle();
      expect(find.text('Open game'), findsOneWidget);
    },
  );

  testWidgets('privacy bridge failure cannot expose a role', (tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(PlatformBridge.channel, (call) async {
          throw PlatformException(code: 'PRIVACY_FAILED');
        });
    await tester.pumpWidget(_host(ImposterGamePage(store: _MemoryStore())));
    await tester.pumpAndSettle();
    expect(find.text('Privacy protection failed. Try again.'), findsOneWidget);
    final start = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Start round'),
    );
    expect(start.onPressed, isNull);
    expect(find.byKey(const ValueKey('imposter-secret')), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
