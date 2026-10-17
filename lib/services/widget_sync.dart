import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';
import '../core/library_store.dart';
import 'widget_snapshot_builder.dart';

class WidgetSync {
  WidgetSync._();
  static const _key = 'widget_snapshot_v1';
  static const _pkg = 'app.studylibrary.study_library.widgets';
  static const _providers = <String>[
    'ExamCountdownProvider',
    'NextClassProvider',
    'ContinueReadingProvider',
    'SearchQuickAddProvider',
    'FavoritesShelfProvider',
  ];
  static Timer? _debounce;
  static String? _last;
  static LibraryStore? _store;

  static void bind(LibraryStore store) {
    _store = store;
  }

  /// Call after any data change. Safe to call often.
  static void request({Duration delay = const Duration(seconds: 2)}) {
    if (kIsWeb || !Platform.isAndroid) return;
    _debounce?.cancel();
    _debounce = Timer(delay, _push);
  }

  /// Call from app pause and right after backup restore or file delete.
  static Future<void> flush() async {
    if (kIsWeb || !Platform.isAndroid) return;
    _debounce?.cancel();
    await _push();
  }

  static Future<void> _push() async {
    final store = _store;
    if (store == null) return;
    try {
      final snapshot = await buildWidgetSnapshot(store);
      final json = jsonEncode(snapshot);
      if (json == _last) return;
      await HomeWidget.saveWidgetData<String>(_key, json);
      _last = json;
      for (final p in _providers) {
        await HomeWidget.updateWidget(qualifiedAndroidName: '$_pkg.$p');
      }
    } catch (e, st) {
      debugPrint('WidgetSync failed: $e\n$st');
    }
  }
}
