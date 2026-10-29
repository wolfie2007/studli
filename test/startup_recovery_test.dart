import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_library/core/library_store.dart';
import 'package:study_library/main.dart';

void main() {
  testWidgets('slow opening explains the wait without starting a second open', (
    tester,
  ) async {
    final opening = Completer<LibraryStore>();
    var calls = 0;
    await tester.pumpWidget(
      StudyLibraryBootstrap(
        openStore: () {
          calls++;
          return opening.future;
        },
        slowOpeningDelay: const Duration(seconds: 1),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Opening library'), findsOneWidget);
    expect(find.textContaining('Close Studli'), findsOneWidget);
    expect(find.text('Try opening again'), findsNothing);
    expect(calls, 1);
    opening.completeError(TimeoutException('busy'));
    await tester.pump();
    expect(find.text('Library is busy. Try opening again.'), findsOneWidget);
    expect(find.text('Try opening again'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
