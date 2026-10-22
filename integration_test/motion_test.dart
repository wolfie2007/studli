import 'dart:convert';
import 'dart:io';
import 'dart:ui' show FrameTiming;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/core/indexer.dart';
import 'package:study_library/main.dart';
import 'package:study_library/ui/design.dart';
import 'package:study_library/ui/onboarding.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'Android root gestures, interruption, ink, reduced motion and frame timings',
    (tester) async {
      final support = await getApplicationSupportDirectory();
      final root = await Directory(
        '${support.path}/motion-qa-${DateTime.now().microsecondsSinceEpoch}',
      ).create();
      // Artwork loops indefinitely; settling all scheduled frames would hang.
      // Sample the actual animation over a bounded one-second interval.
      Future<void> settle() async {
        for (var frame = 0; frame < 20; frame++) {
          await tester.pump(const Duration(milliseconds: 50));
          await Future<void>.delayed(const Duration(milliseconds: 5));
        }
      }

      final store = LibraryStore(root);
      await store.initialize();
      final indexer = LibraryIndexer(store)..paused = true;
      addTearDown(() async {
        await indexer.shutdown();
        await store.close();
        await root.delete(recursive: true);
      });
      await store.saveProfile({'name': '', 'complete': true});
      for (var i = 0; i < 12; i++) {
        final subject = await store.saveSubject(
          i == 0
              ? 'Advanced Digital Signal Processing and Applications'
              : 'Subject $i',
          cover: i % 3 == 0 ? 'orange' : 'paper',
        );
        final note = await store.saveNote(
          subjectId: subject,
          title: 'Revision $i',
          body: '☐ Review the next chapter\nKeep the thought.',
        );
        if (i.isEven) await store.toggleFavorite((await store.item(note))!);
      }
      await tester.pumpWidget(StudyLibraryApp(store: store, indexer: indexer));
      await settle();
      final size = tester.view.physicalSize / tester.view.devicePixelRatio;
      final origin = Offset(size.width * .6, size.height * .35);
      final frames = <FrameTiming>[];
      void collectFrames(List<FrameTiming> batch) => frames.addAll(batch);
      WidgetsBinding.instance.addTimingsCallback(collectFrames);
      try {
        for (var i = 0; i < 18; i++) {
          final left = i % 6 < 3;
          await tester.flingFrom(
            origin,
            Offset(left ? -size.width * .35 : size.width * .35, 0),
            1800,
          );
          await settle();
        }
        await tester.tap(find.byKey(const ValueKey('nav-0')));
        await settle();
        final gesture = await tester.startGesture(origin);
        await gesture.moveBy(const Offset(-80, 0));
        await tester.pump();
        await gesture.up();
        await tester.pump(const Duration(milliseconds: 45));
        final reverse = await tester.startGesture(origin);
        await reverse.moveBy(const Offset(90, 0));
        await tester.pump();
        await reverse.up();
        await settle();
      } finally {
        WidgetsBinding.instance.removeTimingsCallback(collectFrames);
      }
      expect(frames, isNotEmpty);
      binding.reportData = {
        'mode': 'debug emulator; diagnostic, not a performance benchmark',
        'frames': frames.length,
        'buildMicros': frames
            .map((f) => f.buildDuration.inMicroseconds)
            .toList(),
        'rasterMicros': frames
            .map((f) => f.rasterDuration.inMicroseconds)
            .toList(),
      };
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const ValueKey('nav-0')));
      await settle();
      await tester.tap(
        find.text('Advanced Digital Signal Processing and Applications').first,
      );
      await settle();
      await tester.tap(find.byTooltip('Add material'));
      await tester.pump(const Duration(milliseconds: 60));
      Navigator.pop(tester.element(find.text('Add material').last));
      await settle();
      await tester.tap(find.byTooltip('Back').first);
      await settle();
      await store.setSetting('motion', 'reduced');
      await store.setSetting('theme', 'dark');
      await settle();
      await tester.flingFrom(origin, Offset(-size.width * .45, 0), 1600);
      await settle();
      expect(find.text('Search inside your materials'), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(
        MaterialApp(
          theme: libraryTheme(Brightness.light),
          home: OnboardingPage(
            store: store,
            indexer: indexer,
            onRestore: () {},
          ),
        ),
      );
      await settle();
      await tester.tap(find.text('Next').first);
      await settle();
      await tester.flingFrom(origin, Offset(-size.width * .4, 0), 1700);
      await settle();
      expect(tester.takeException(), isNull);
      final report = File('${support.path}/motion-performance.json');
      await report.writeAsString(jsonEncode(binding.reportData));
      debugPrint(
        'MOTION_REPORT ${report.path} ${jsonEncode(binding.reportData)}',
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await settle();
    },
  );
}
