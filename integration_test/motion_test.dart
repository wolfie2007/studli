import 'dart:convert';
import 'dart:io';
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
      final store = LibraryStore(root);
      await store.initialize();
      final indexer = LibraryIndexer(store)..paused = true;
      addTearDown(() async {
        indexer.close();
        await store.db.close();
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
      await tester.pumpAndSettle();
      final size = tester.view.physicalSize / tester.view.devicePixelRatio;
      final origin = Offset(size.width * .6, size.height * .35);
      await binding.watchPerformance(() async {
        for (var i = 0; i < 18; i++) {
          final left = i % 6 < 3;
          await tester.flingFrom(
            origin,
            Offset(left ? -size.width * .35 : size.width * .35, 0),
            1800,
          );
          await tester.pumpAndSettle();
        }
        await tester.tap(find.byKey(const ValueKey('nav-0')));
        await tester.pumpAndSettle();
        final gesture = await tester.startGesture(origin);
        await gesture.moveBy(const Offset(-80, 0));
        await tester.pump();
        await gesture.up();
        await tester.pump(const Duration(milliseconds: 45));
        final reverse = await tester.startGesture(origin);
        await reverse.moveBy(const Offset(90, 0));
        await tester.pump();
        await reverse.up();
        await tester.pumpAndSettle();
      }, reportKey: 'root_swipes');
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const ValueKey('nav-0')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.text('Advanced Digital Signal Processing and Applications').first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Add material'));
      await tester.pump(const Duration(milliseconds: 60));
      Navigator.pop(tester.element(find.text('Add material').last));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Back').first);
      await tester.pumpAndSettle();
      await store.setSetting('motion', 'reduced');
      await store.setSetting('theme', 'dark');
      await tester.pumpAndSettle();
      await tester.flingFrom(origin, Offset(-size.width * .45, 0), 1600);
      await tester.pumpAndSettle();
      expect(find.text('Search inside your files'), findsWidgets);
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
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next').first);
      await tester.pumpAndSettle();
      await tester.flingFrom(origin, Offset(-size.width * .4, 0), 1700);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final report = File('${support.path}/motion-performance.json');
      await report.writeAsString(jsonEncode(binding.reportData));
      debugPrint(
        'MOTION_REPORT ${report.path} ${jsonEncode(binding.reportData)}',
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );
}
