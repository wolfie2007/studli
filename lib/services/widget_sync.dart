import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';
import '../core/library_store.dart';
import 'widget_snapshot_builder.dart';

/// Single-flight publication; delivery is acknowledged only after all providers
/// refresh. A failed delivery can be retried with an identical payload.
class WidgetSync {
  WidgetSync._();
  static const _key = 'widget_snapshot_v1';
  static const _pkg = 'app.studylibrary.study_library.widgets';
  static const _providers = [
    'ExamCountdownProvider',
    'NextClassProvider',
    'ContinueReadingProvider',
    'SearchQuickAddProvider',
    'FavoritesShelfProvider',
  ];
  static Timer? _debounce;
  static LibraryStore? _store;
  static String? _last;
  static int _revision = 0;
  static bool _dirty = false;
  static Future<void>? _running;

  static bool _testHost = false;
  static Future<Map<String, dynamic>> Function(LibraryStore) _build =
      buildWidgetSnapshot;
  static Future<void> Function(String) _save = (json) async {
    await HomeWidget.saveWidgetData<String>(_key, json);
  };
  static Future<void> Function(String) _refresh = (provider) async {
    await HomeWidget.updateWidget(qualifiedAndroidName: '$_pkg.$provider');
  };

  @visibleForTesting
  static void configureForTesting({
    required Future<Map<String, dynamic>> Function(LibraryStore) build,
    required Future<void> Function(String) save,
    required Future<void> Function(String) refresh,
  }) {
    unbind();
    _testHost = true;
    _build = build;
    _save = save;
    _refresh = refresh;
  }

  @visibleForTesting
  static void resetForTesting() {
    unbind();
    _testHost = false;
    _build = buildWidgetSnapshot;
    _save = (json) async {
      await HomeWidget.saveWidgetData<String>(_key, json);
    };
    _refresh = (provider) async {
      await HomeWidget.updateWidget(qualifiedAndroidName: '$_pkg.$provider');
    };
  }

  static void bind(LibraryStore store) {
    if (identical(_store, store)) return;
    unbind();
    _store = store;
  }

  static void unbind([LibraryStore? owner]) {
    if (owner != null && !identical(owner, _store)) return;
    _debounce?.cancel();
    _store = null;
    _last = null;
    _revision++;
    _dirty = false;
  }

  static void request({Duration delay = const Duration(seconds: 2)}) {
    if (!_testHost && (kIsWeb || !Platform.isAndroid)) return;
    _revision++;
    _dirty = true;
    _debounce?.cancel();
    _debounce = Timer(delay, () {
      unawaited(_push());
    });
  }

  static Future<void> flush() async {
    if (!_testHost && (kIsWeb || !Platform.isAndroid)) return;
    _debounce?.cancel();
    _dirty = true;
    await _push();
  }

  static Future<void> _push() =>
      _running ??= _drain().whenComplete(() => _running = null);

  static Future<void> _drain() async {
    while (_dirty) {
      _dirty = false;
      final owner = _store;
      if (owner == null) return;
      final revision = _revision;
      final generation = owner.generation.path;
      try {
        final snapshot = await _build(owner);
        if (!identical(owner, _store) ||
            revision != _revision ||
            generation != owner.generation.path) {
          _dirty = _store != null;
          continue;
        }
        final payload = '$generation|${jsonEncode(snapshot)}';
        if (payload == _last) continue;
        snapshot['revision'] = '$generation#$revision';
        final json = jsonEncode(snapshot);
        await _save(json);
        for (final provider in _providers) {
          if (!identical(owner, _store)) return;
          await _refresh(provider);
        }
        if (revision == _revision && generation == owner.generation.path) {
          _last = payload;
        } else {
          _dirty = true;
        }
      } catch (error, stack) {
        debugPrint('WidgetSync failed: $error\n$stack');
        // Retain no acknowledgment; schedule a bounded retry without hot-looping.
        _debounce?.cancel();
        _debounce = Timer(const Duration(seconds: 30), () {
          _dirty = true;
          unawaited(_push());
        });
        return;
      }
    }
  }
}
