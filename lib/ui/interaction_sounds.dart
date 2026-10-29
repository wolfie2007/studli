import 'dart:async';
import 'package:flutter/services.dart';

/// Short optional Android interaction sounds; the native side respects silent mode.
abstract final class InteractionSounds {
  static const _channel = MethodChannel('study_library/platform');
  static void prepare() {
    unawaited(
      _channel
          .invokeMethod<void>('prepareInteractionSounds')
          .catchError((Object _) {}),
    );
  }

  static void play(String sound) {
    unawaited(
      _channel
          .invokeMethod<void>('playInteractionSound', {'sound': sound})
          .catchError((Object _) {}),
    );
  }
}
