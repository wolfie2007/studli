import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  String read(String path) => File(path).readAsStringSync();

  test('every widget receiver has its own picker label and preview', () {
    final manifest = read('android/app/src/main/AndroidManifest.xml');
    const receivers = {
      '.widgets.SearchQuickAddProvider': 'widget_search_label',
      '.widgets.ExamCountdownProvider': 'widget_exam_label',
      '.widgets.NextClassProvider': 'widget_class_label',
      '.widgets.ContinueReadingProvider': 'widget_reading_label',
      '.widgets.FavoritesShelfProvider': 'widget_favorites_label',
    };

    receivers.forEach((receiver, label) {
      expect(manifest, contains('android:name="$receiver"'));
      expect(manifest, contains('android:label="@string/$label"'));
    });

    final previewLayouts = <String, String>{
      'widget_exam_info': 'widget_exam_preview',
      'widget_class_info': 'widget_class_preview',
      'widget_reading_info': 'widget_reading_preview',
      'widget_search_info': 'widget_search_4x1',
      'widget_favorites_info': 'widget_favorites_preview',
    };

    previewLayouts.forEach((info, expectedLayout) {
      final xml = read('android/app/src/main/res/xml/$info.xml');
      final match = RegExp(
        r'android:previewLayout="@layout/([^"]+)"',
      ).firstMatch(xml);
      expect(match, isNotNull, reason: '$info has no previewLayout');
      expect(match!.group(1), expectedLayout);

      final layout = File(
        'android/app/src/main/res/layout/${match.group(1)}.xml',
      );
      expect(layout.existsSync(), isTrue);
      expect(layout.readAsStringSync(), contains('@string/widget_'));
    });

    for (final name in [
      'widget_exam_preview',
      'widget_class_preview',
      'widget_reading_preview',
      'widget_favorites_preview',
    ]) {
      expect(
        read('android/app/src/main/res/layout/$name.xml'),
        contains('@string/widget_preview_'),
      );
    }
  });

  test('next class and favorites accept a one row height', () {
    for (final info in ['widget_class_info', 'widget_favorites_info']) {
      final xml = read('android/app/src/main/res/xml/$info.xml');
      expect(xml, contains('android:minHeight="110dp"'));
      expect(xml, contains('android:minResizeHeight="56dp"'));
    }
  });

  test('compact class ring fits the smallest advertised height', () {
    final info = read('android/app/src/main/res/xml/widget_class_info.xml');
    final layout = read('android/app/src/main/res/layout/widget_class_4x1.xml');
    int dp(String xml, String attribute) => int.parse(
      RegExp('android:$attribute="(\\d+)dp"').firstMatch(xml)!.group(1)!,
    );
    final ring = layout.substring(layout.indexOf('<FrameLayout'));
    final requiredHeight =
        dp(layout, 'paddingTop') +
        dp(ring, 'layout_height') +
        dp(layout, 'paddingBottom');
    expect(requiredHeight, lessThanOrEqualTo(dp(info, 'minResizeHeight')));
  });
}
