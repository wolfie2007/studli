import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_library/ui/design.dart';

void main() {
  testWidgets('empty state stays readable at large text scales', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: libraryTheme(Brightness.light),
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: const Scaffold(
            body: SingleChildScrollView(
              child: EmptyState(
                title: 'Start with a subject.',
                body: 'Give your study materials a place to belong.',
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('Start with a subject.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
