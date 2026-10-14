import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

/// Loads the refraction fragment program once and hands out shader instances.
///
/// The shader is used through `ImageFilter.shader` inside a `BackdropFilter`,
/// which only works on Impeller. `GlassQuality.init()` checks
/// `ImageFilter.isShaderFilterSupported` before it ever calls [load].
class GlassLensShader {
  GlassLensShader._();

  static ui.FragmentProgram? _program;

  static bool get isReady => _program != null;

  static Future<bool> load() async {
    if (_program != null) return true;
    try {
      _program =
          await ui.FragmentProgram.fromAsset('shaders/studli_glass_lens.frag');
      return true;
    } catch (e) {
      debugPrint('[GlassLensShader] failed to load: $e');
      return false;
    }
  }

  /// A fresh shader instance (one per widget; reuse it across frames).
  static ui.FragmentShader? create() => _program?.fragmentShader();
}
