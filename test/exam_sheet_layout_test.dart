import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/features/exams/exam_sheet.dart';
import 'package:study_library/ui/design.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  late Directory root;
  late LibraryStore store;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('studli-exam-sheet-');
    store = LibraryStore(root, factory: databaseFactoryFfi);
    await store.initialize();
  });

  tearDown(() async {
    await store.close();
    await root.delete(recursive: true);
  });

  testWidgets('exam sheet lays out long subject names without overflow', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await store.saveSubject(
        'Advanced molecular biology and neuroscience revision for the final examination',
      );
    });

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: libraryTheme(Brightness.light),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => showExamSheet(context, store: store),
                child: const Text('Open exam sheet'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open exam sheet'));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
    }
    await tester.pump(const Duration(milliseconds: 300));

    expect(tester.takeException(), isNull);
    expect(find.text('Add exam date'), findsOneWidget);
    expect(find.text('Link to subject (optional)'), findsOneWidget);
  });
}
