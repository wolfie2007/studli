import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/ui/design.dart';
import 'package:study_library/ui/note_editor.dart';

/// Deploy only to the disposable Studli_Reliability_20261030 AVD.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  for (final scale in [1.0, 2.0]) {
    testWidgets('clear formatting round trip at text scale $scale', (
      tester,
    ) async {
      final support = await getApplicationSupportDirectory();
      final root = await Directory(
        '${support.path}/reliability-note-${uuid.v4()}',
      ).create();
      final store = LibraryStore(root);
      await store.initialize();
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await store.close();
        await root.delete(recursive: true);
      });
      final subject = await store.saveSubject('Biology');
      final id = await store.saveNote(
        subjectId: subject,
        title: 'Cell structure',
        body: 'The nucleus contains genetic material.',
        document: jsonEncode({
          'spans': [
            {'start': 0, 'end': 11, 'kind': 'bold'},
          ],
        }),
      );
      final item = (await store.item(id))!;
      await tester.pumpWidget(
        MaterialApp(
          theme: libraryTheme(Brightness.light),
          builder: (context, child) => ColoredBox(
            color: const Color(0xfffffefc),
            child: Align(
              alignment: Alignment.topCenter,
              child: SizedBox(
                width: scale == 2 ? 320 : double.infinity,
                child: MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    size: Size(
                      scale == 2 ? 320 : MediaQuery.sizeOf(context).width,
                      MediaQuery.sizeOf(context).height,
                    ),
                    textScaler: TextScaler.linear(scale),
                  ),
                  child: child!,
                ),
              ),
            ),
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => NoteEditorPage(store: store, item: item),
                    ),
                  ),
                  child: const Text('Open fixture'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open fixture'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Style'));
      await tester.pumpAndSettle();
      final controller =
          tester
                  .widget<TextField>(
                    find.byWidgetPredicate(
                      (widget) =>
                          widget is TextField &&
                          widget.controller is NoteTextController,
                    ),
                  )
                  .controller!
              as NoteTextController;
      controller.selection = const TextSelection(
        baseOffset: 0,
        extentOffset: 11,
      );
      await tester.pump();
      await tester.tap(find.bySemanticsLabel('Clear formatting'));
      await tester.pumpAndSettle();
      expect(controller.spans, isEmpty);
      await Future<void>.delayed(const Duration(seconds: 1));
      final draft = await store.value('draft:$id') as Map;
      expect(
        (jsonDecode(draft['document'] as String) as Map)['spans'],
        isEmpty,
      );
      // Native IME metrics can arrive after the first settled Flutter frame.
      await tester.pumpAndSettle();
      // ignore: avoid_print
      print(
        scale == 1 ? 'AUDIT_CAPTURE_EDIT_NORMAL' : 'AUDIT_CAPTURE_EDIT_320',
      );
      await Future<void>.delayed(const Duration(seconds: 4));
      await tester.tap(find.bySemanticsLabel('Hide keyboard'));
      await tester.pumpAndSettle();
      await Future<void>.delayed(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      // The host captures using adb shell screencap + adb pull during this hold.
      // ignore: avoid_print
      print(scale == 1 ? 'AUDIT_CAPTURE_NORMAL' : 'AUDIT_CAPTURE_320_200');
      await Future<void>.delayed(const Duration(seconds: 5));
      await tester.tap(find.bySemanticsLabel('Style'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Undo'));
      await tester.pumpAndSettle();
      expect(controller.spans.single['kind'], 'bold');
      await tester.tap(find.bySemanticsLabel('Clear formatting'));
      await tester.pump();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('Open fixture'), findsOneWidget);
      expect(
        (jsonDecode((await store.item(id))!.document) as Map)['spans'],
        isEmpty,
      );
      expect(await store.value('draft:$id'), isNull);
    });
  }
}
