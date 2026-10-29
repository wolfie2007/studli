import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/core/platform_bridge.dart';
import 'package:study_library/features/classroom_sync/classroom_controller.dart';
import 'package:study_library/features/classroom_sync/classroom_sync_page.dart';
import 'package:study_library/ui/design.dart';
import '../tool/gcr_preview_data.dart';

void main() {
  for (final scale in [1.0, 1.7]) {
    testWidgets('student can inspect course and activity at text scale $scale', (
      tester,
    ) async {
      sqfliteFfiInit();
      late Directory directory;
      late LibraryStore store;
      late ClassroomSyncController controller;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            PlatformBridge.runtime,
            (call) async =>
                call.method == 'freeSpace' ? 1024 * 1024 * 1024 : null,
          );
      await tester.runAsync(() async {
        directory = await Directory.systemTemp.createTemp('studli-gcr-journey');
        store = LibraryStore(directory, factory: databaseFactoryFfiNoIsolate);
        await store.initialize();
        await seedClassroomDemo(store);
        controller = demoController(store, immediate: true);
      });
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      Future<void> settle() async {
        for (var i = 0; i < 20; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 35)),
          );
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(tester.takeException(), isNull);
      }

      addTearDown(() async {
        controller.stop();
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(seconds: 1));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 35)),
          );
        }
        await tester.pumpWidget(const SizedBox());
        controller.dispose();
        await tester.runAsync(() async {
          await controller.shutdownComplete;
          await store.close();
          await directory.delete(recursive: true);
        });
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: libraryTheme(Brightness.light),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: ClassroomSyncPage(store: store, controller: controller),
        ),
      );
      await settle();
      expect(find.text('student@university.example'), findsOneWidget);
      final biology = find.text('Biology').first;
      await tester.ensureVisible(biology);
      await tester.tap(biology);
      await settle();
      expect(find.text('Open subject'), findsOneWidget);
      expect(find.textContaining('Saves to Biology'), findsOneWidget);
      if (scale == 1.0) {
        await tester.runAsync(() => tester.tap(find.text('Review new files')));
        await settle();
        for (var i = 0; i < 150 && controller.busy; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 35)),
          );
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(
          find.text('Save 3 files'),
          findsOneWidget,
          reason:
              'phase=${controller.phase}, busy=${controller.busy}, error=${controller.error}',
        );
        expect(
          find.textContaining('New version available. Current copy kept.'),
          findsOneWidget,
        );
        await tester.runAsync(() => tester.tap(find.text('Save 3 files')));
        await settle();
        await settle();
        await settle();
        for (var i = 0; i < 150 && controller.busy; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 35)),
          );
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(find.text('2 files saved · 1 needs you.'), findsOneWidget);
        expect(find.text('Review problems'), findsOneWidget);
        expect(find.text('Save 3 files'), findsNothing);
        expect(find.text('Cell structure · Slides'), findsNothing);
        await tester.tap(find.text('Done'));
        await settle();
      }
      await tester.pageBack();
      await settle();
      final activity = find.textContaining('Activity ·');
      await tester.scrollUntilVisible(
        activity,
        -250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(activity);
      await settle();
      expect(find.text('Needs you'), findsOneWidget);
      expect(find.text('Saved'), findsOneWidget);
      await tester.tap(find.text('Saved'));
      await settle();
      expect(find.textContaining('Saved offline'), findsWidgets);
    });
  }
}
