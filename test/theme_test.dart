import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_library/ui/design.dart';

/// The relative luminance of a colour.
double luminance(Color color) {
  double channel(double value) => value <= 0.03928
      ? value / 12.92
      : math.pow((value + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * channel(color.r) +
      0.7152 * channel(color.g) +
      0.0722 * channel(color.b);
}

/// The contrast ratio between two colours, from 1 to 21.
double contrast(Color a, Color b) {
  final first = luminance(a);
  final second = luminance(b);
  final light = first > second ? first : second;
  final dark = first > second ? second : first;
  return (light + 0.05) / (dark + 0.05);
}

void main() {
  group('muted text', () {
    test('the light tone clears 4.5:1 on every surface it sits on', () {
      final scheme = libraryTheme(Brightness.light).colorScheme;
      expect(
        contrast(scheme.onSurfaceVariant, scheme.surfaceContainerHighest),
        greaterThanOrEqualTo(4.5),
        reason: 'a hint on a field has to be readable, not a whisper (AX3)',
      );
      expect(
        contrast(scheme.onSurfaceVariant, scheme.surface),
        greaterThanOrEqualTo(4.5),
      );
    });

    test('the dark tone keeps its contrast', () {
      final scheme = libraryTheme(Brightness.dark).colorScheme;
      expect(
        contrast(scheme.onSurfaceVariant, scheme.surfaceContainerHighest),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        contrast(scheme.onSurfaceVariant, scheme.surface),
        greaterThanOrEqualTo(4.5),
      );
    });

    test('the body text is still the strongest voice on the page', () {
      final scheme = libraryTheme(Brightness.light).colorScheme;
      expect(
        contrast(scheme.onSurface, scheme.surface),
        greaterThan(contrast(scheme.onSurfaceVariant, scheme.surface)),
      );
    });
  });

  group('modal layers', () {
    test('a sheet in the dark theme is lifted off the page', () {
      final theme = libraryTheme(Brightness.dark);
      expect(
        theme.bottomSheetTheme.backgroundColor,
        isNot(theme.colorScheme.surface),
        reason: 'a sheet has to read as a layer above the page (M5)',
      );
      expect(
        theme.bottomSheetTheme.backgroundColor!.computeLuminance(),
        greaterThan(theme.colorScheme.surface.computeLuminance()),
      );
    });

    test('a sheet in the dark theme has a scrim behind it', () {
      final theme = libraryTheme(Brightness.dark);
      final scrim = theme.bottomSheetTheme.modalBarrierColor;
      expect(scrim, isNotNull, reason: 'the layer has to be dismissible (M5)');
      expect(scrim!.a, greaterThanOrEqualTo(0.5));
    });

    test('the light theme keeps a plain sheet', () {
      final theme = libraryTheme(Brightness.light);
      expect(
        theme.bottomSheetTheme.backgroundColor,
        theme.colorScheme.surface,
      );
      expect(theme.dialogTheme.backgroundColor, theme.colorScheme.surface);
    });

    test('a dialog in the dark theme is lifted off the page', () {
      final theme = libraryTheme(Brightness.dark);
      expect(theme.dialogTheme.backgroundColor, isNot(theme.colorScheme.surface));
    });
  });
}
