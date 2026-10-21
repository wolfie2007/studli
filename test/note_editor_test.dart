import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/ui/design.dart';
import 'package:study_library/ui/note_editor.dart';

void main() {
  sqfliteFfiInit();

  late Directory directory;
  late LibraryStore store;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('studli-note');
    store = LibraryStore(directory, factory: databaseFactoryFfiNoIsolate);
    await store.initialize();
  });

  tearDown(() async {
    await store.db.close();
    if (await directory.exists()) await directory.delete(recursive: true);
  });

  testWidgets('the note editor has one tool dock and one way into the text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: libraryTheme(Brightness.light),
        home: NoteEditorPage(store: store),
      ),
    );
    await tester.pumpAndSettle();

    // Four tools, each with its own name (U4).
    expect(find.bySemanticsLabel('Edit note text'), findsOneWidget);
    expect(find.bySemanticsLabel('Text style'), findsOneWidget);
    expect(find.bySemanticsLabel('Highlight selection'), findsOneWidget);
    expect(find.bySemanticsLabel('Add images'), findsOneWidget);

    // The body has no second entry point for the same action.
    expect(find.text('Edit note text'), findsNothing);

    // The keyboard is hidden with a word, not with a mystery arrow.
    expect(find.text('Hide keyboard'), findsNothing);

    // While the keyboard is up, the way to put it away is named.
    await tester.tap(find.byType(TextField).last);
    await tester.pump();
    expect(find.text('Hide keyboard'), findsOneWidget);
    await tester.tap(find.text('Hide keyboard'));
    await tester.pump();
    expect(find.text('Hide keyboard'), findsNothing);
  });
}
