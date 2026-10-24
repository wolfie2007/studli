import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_library/ui/design.dart';
import 'package:study_library/ui/pdf_reader_controls.dart';
import 'package:study_library/ui/pdf_reader_search.dart';

void main() {
  test('native occurrences and OCR pages share a sorted navigation order', () {
    final results = readerSearchMatches([2, 2, 8], [1, 2, 6, 6, 9]);
    expect(results.map((m) => m.page), [1, 2, 2, 6, 8, 9]);
    expect(results.map((m) => m.nativeIndex), [null, 0, 1, null, 2, null]);
    expect(
      readerPhraseMatches('Binary trees organize data', 'binary trees'),
      isTrue,
    );
    expect(
      readerPhraseMatches('trees organize binary data', 'binary trees'),
      isFalse,
    );
    expect(readerPhraseMatches('BINary trees', ' BINARY trees '), isTrue);
  });

  for (final scale in [1.0, 1.3, 2.0]) {
    testWidgets(
      'page number is entered directly in a 320 dp toolbar at $scale',
      (tester) async {
        tester.view.physicalSize = const Size(320, 700);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        var current = 12;
        var bookmarks = 0;
        await tester.pumpWidget(
          MaterialApp(
            theme: libraryTheme(Brightness.light),
            home: MediaQuery(
              data: MediaQueryData(
                size: const Size(320, 700),
                textScaler: TextScaler.linear(scale),
              ),
              child: StatefulBuilder(
                builder: (context, set) => Scaffold(
                  bottomNavigationBar: Padding(
                    padding: const EdgeInsets.all(12),
                    child: PdfReaderToolbar(
                      page: current,
                      total: 150,
                      bookmarked: bookmarks.isOdd,
                      enabled: true,
                      onPage: (page) => set(() => current = page),
                      onPrevious: () {},
                      onNext: () {},
                      onFit: () {},
                      onBookmark: () => set(() => bookmarks++),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        final field = find.byKey(const ValueKey('pdf-page-number'));
        expect(field, findsOneWidget);
        await tester.tap(field);
        await tester.enterText(field, '149');
        await tester.testTextInput.receiveAction(TextInputAction.go);
        await tester.pump();
        expect(current, 149);
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.byType(BottomSheet), findsNothing);
        expect(find.byTooltip('Previous page'), findsOneWidget);
        expect(find.byTooltip('Next page'), findsOneWidget);
        await tester.tap(find.byTooltip('Bookmark page'));
        await tester.pump();
        expect(bookmarks, 1);
        expect(find.byTooltip('Remove page bookmark'), findsOneWidget);
        await tester.tap(field);
        await tester.enterText(field, '151');
        await tester.testTextInput.receiveAction(TextInputAction.go);
        await tester.pump();
        expect(current, 149);
        expect(find.text('Use 1–150'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
