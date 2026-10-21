import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/core/indexer.dart';
import 'package:study_library/main.dart';
import 'package:study_library/ui/design.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'Native TalkBack actions, large font, rotation and reduced motion',
    (tester) async {
      final support = await getApplicationSupportDirectory();
      final root = await Directory(
        '${support.path}/motion-accessibility-'
        '${DateTime.now().microsecondsSinceEpoch}',
      ).create();
      final store = LibraryStore(root);
      await store.initialize();
      final indexer = LibraryIndexer(store)..paused = true;
      addTearDown(() async {
        await SystemChrome.setPreferredOrientations([]);
        indexer.close();
        await store.db.close();
        await root.delete(recursive: true);
      });
      await store.saveProfile({'name': '', 'complete': true});
      final subject = await store.saveSubject('Accessible revision');
      await store.saveNote(
        subjectId: subject,
        title: 'Checklist revision',
        body: '☐ Read the next chapter\nKeep this thought.',
      );
      // The accessibility preconditions are set here, so the test says what
      // it needs instead of hoping the device is already in that state
      // (NB2).
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(accessibleNavigation: true);
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(() {
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
        tester.platformDispatcher.clearTextScaleFactorTestValue();
      });
      await tester.pumpWidget(StudyLibraryApp(store: store, indexer: indexer));
      await tester.pumpAndSettle();
      expect(
        MediaQuery.accessibleNavigationOf(
          tester.element(find.byKey(const ValueKey('nav-0'))),
        ),
        isTrue,
        reason: 'The test turns native navigation on for itself.',
      );
      expect(
        MediaQuery.textScalerOf(
          tester.element(find.byKey(const ValueKey('nav-0'))),
        ).scale(16),
        greaterThan(24),
        reason: 'The test sets the font scale to 2.0 for itself.',
      );
      Future<void> activate(Finder finder) async {
        final node = tester.getSemantics(finder.first);
        expect(
          node.getSemanticsData().hasAction(ui.SemanticsAction.tap),
          isTrue,
        );
        node.owner!.performAction(node.id, ui.SemanticsAction.tap);
        await tester.pumpAndSettle();
      }

      await activate(find.bySemanticsLabel('Settings'));
      expect(find.text('Settings'), findsWidgets);
      await activate(find.bySemanticsLabel('Library'));
      await activate(find.text('Accessible revision'));
      expect(find.byTooltip('Add material'), findsOneWidget);
      await activate(find.byTooltip('Back'));
      await store.setSetting('motion', 'reduced');
      await store.setSetting('theme', 'dark');
      await tester.pumpAndSettle();
      expect(
        Motion.reduced(tester.element(find.byKey(const ValueKey('nav-0')))),
        isTrue,
      );
      await activate(find.bySemanticsLabel('Favorites'));
      expect(find.text('Keep the useful ones close.'), findsOneWidget);
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
      ]);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
      ]);
      await tester.pumpAndSettle();
      await activate(find.bySemanticsLabel('Library'));
      expect(tester.takeException(), isNull);
      debugPrint('NATIVE_TALKBACK_ACTIONS_PASSED');
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
