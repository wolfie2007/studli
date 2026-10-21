import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_library/ui/design.dart';

/// A canvas that keeps the rectangles instead of painting them.
class _RecordingCanvas implements Canvas {
  final List<Rect> rects = [];
  @override
  void drawRRect(ui.RRect rrect, Paint paint) => rects.add(rrect.outerRect);
  @override
  dynamic noSuchMethod(Invocation invocation) {}
}

void main() {
  testWidgets('the marker covers the whole match, even at the end of a line', (
    tester,
  ) async {
    // The text a scanned page produced: a marker word with a number on the
    // end of it. The number used to fall outside the marker, where the ink
    // coloured letters were invisible on the dark surface (IM2).
    const raw =
        'surface. Marker word: scannedquokka3 Marker word: annotatedzebra3';
    final start = raw.indexOf('scannedquokka3');
    final end = start + 'scannedquokka3'.length;
    final composed = TextSpan(
      children: [
        TextSpan(text: raw.substring(0, start)),
        TextSpan(
          text: 'scannedquokka3',
          style: const TextStyle(color: ink),
        ),
        TextSpan(text: raw.substring(end)),
      ],
      style: const TextStyle(
        fontFamily: 'Satoshi',
        fontSize: 15,
        height: 1.6,
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: libraryTheme(Brightness.dark),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 260,
              child: HighlightSweep(
                text: composed,
                matches: [
                  TextSelection(baseOffset: start, extentOffset: end),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    final paragraph = tester.renderObject<RenderParagraph>(
      find.descendant(
        of: find.byType(HighlightSweep),
        matching: find.byType(RichText),
      ),
    );
    final custom = tester.renderObject<RenderCustomPaint>(
      find.descendant(
        of: find.byType(HighlightSweep),
        matching: find.byType(CustomPaint),
      ),
    );
    final canvas = _RecordingCanvas();
    custom.painter!.paint(canvas, custom.size);
    expect(canvas.rects, isNotEmpty, reason: 'the marker has to be painted');

    // Where the words actually are: the last character of the match.
    final lastCharacter = paragraph
        .getBoxesForSelection(
          TextSelection(baseOffset: end - 1, extentOffset: end),
        )
        .first;
    final firstCharacter = paragraph
        .getBoxesForSelection(
          TextSelection(baseOffset: start, extentOffset: start + 1),
        )
        .first;
    final painted = canvas.rects;
    final left = painted.map((r) => r.left).reduce(math.min);
    final right = painted.map((r) => r.right).reduce(math.max);
    expect(
      right,
      greaterThanOrEqualTo(lastCharacter.right - 0.5),
      reason: 'the marker has to reach the last character of the match',
    );
    expect(
      left,
      lessThanOrEqualTo(firstCharacter.left + 0.5),
      reason: 'the marker has to start with the match',
    );

    // Why the marker is measured on the paragraph and not on a text painter of
    // its own: a painter lays the text out with its own defaults, and the
    // rendered text carries the ambient letter spacing, so the two disagree
    // and the old measurement stopped short of the last character.
    final standalone = TextPainter(
      text: composed,
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout(maxWidth: 260);
    final measured = standalone
        .getBoxesForSelection(
          TextSelection(baseOffset: start, extentOffset: end),
        )
        .first;
    expect(
      measured.right,
      lessThan(lastCharacter.right),
      reason: 'the old measurement was short of the last character',
    );
    standalone.dispose();
  });
}
