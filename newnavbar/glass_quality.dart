import 'dart:ui' as ui;

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';

import 'glass_lens_shader.dart';

/// Effect ladder used by every glass widget.
///
/// * [minimal]  - solid surfaces, spring motion only. No blur, no lens, no shader.
/// * [standard] - translucent surface + small blur, per-icon "fake lens" bend.
/// * [full]     - everything in standard, but the lens is the real refraction
///                fragment shader (only mounted while the droplet is moving).
enum GlassTier { minimal, standard, full }

/// Single source of truth for "how fancy may we be on this phone right now".
///
/// The effective tier is the LOWEST of:
///   1. what the device can do (probed once at startup),
///   2. what the runtime governor allows (drops if frames start missing),
///   3. an optional user cap (e.g. a "Reduce effects" switch in Settings).
///
/// It never promotes itself automatically, so it cannot flap.
class GlassQuality extends ChangeNotifier {
  GlassQuality._();
  static final GlassQuality instance = GlassQuality._();

  // ---- thresholds (tune after testing on a real cheap phone) --------------
  /// Android SDK below this => minimal.
  static const int minimalBelowSdk = 26;

  /// Physical RAM (MB, as reported by Android) below this => minimal.
  /// A "2 GB" phone reports roughly 1.7-2.0 GB.
  static const int minimalBelowRamMb = 2500;

  /// Real shader needs Impeller (API 29+ by default) and a strong-ish device.
  static const int fullAtLeastSdk = 29;

  /// 6 GB class phones report roughly 5.5 GB or more.
  static const int fullAtLeastRamMb = 5000;

  GlassTier _device = GlassTier.standard; // safe default until probe finishes
  GlassTier _auto = GlassTier.full; // lowered by the governor
  GlassTier? _user; // lowered by the user
  int _badStreak = 0;
  bool _ready = false;

  /// Called when the governor lowers the tier. Persist it if you want the
  /// lower tier to stick across launches, and feed it back via
  /// `init(restoredAutoCap: ...)`.
  ValueChanged<GlassTier>? onAutoDemoted;

  bool get isReady => _ready;

  GlassTier get tier {
    var t = _device;
    if (_auto.index < t.index) t = _auto;
    final u = _user;
    if (u != null && u.index < t.index) t = u;
    return t;
  }

  /// Call once in main() before runApp, after WidgetsFlutterBinding.ensureInitialized().
  Future<void> init({GlassTier? restoredAutoCap}) async {
    if (_ready) return;
    var t = GlassTier.full;

    try {
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        final info = await DeviceInfoPlugin().androidInfo;
        final sdk = info.version.sdkInt;
        final ram = info.physicalRamSize; // MB
        if (info.isLowRamDevice || sdk < minimalBelowSdk || ram < minimalBelowRamMb) {
          t = GlassTier.minimal;
        } else if (sdk < fullAtLeastSdk || ram < fullAtLeastRamMb) {
          t = GlassTier.standard;
        }
      }
    } catch (_) {
      t = GlassTier.standard;
    }

    if (t == GlassTier.full) {
      final ok = _shaderFilterSupported && await GlassLensShader.load();
      if (!ok) t = GlassTier.standard;
    }

    _device = t;
    if (restoredAutoCap != null) _auto = restoredAutoCap;
    _ready = true;
    notifyListeners();
  }

  /// Optional user cap, e.g. a "Reduce effects" toggle. Pass null to remove it.
  void setUserCap(GlassTier? cap) {
    _user = cap;
    notifyListeners();
  }

  /// Used by the nav when it hits an unexpected shader error at runtime.
  void forceAtMost(GlassTier cap) {
    if (_device.index > cap.index) {
      _device = cap;
      notifyListeners();
    }
  }

  /// Fed by the nav bar after each animation "episode".
  /// [frames] = animated frames measured, [janky] = frames that took > ~26 ms.
  /// Two bad episodes in a row => drop one tier.
  void reportEpisode({required int frames, required int janky}) {
    if (tier == GlassTier.minimal || frames < 10) return;
    if (janky / frames >= 0.25) {
      _badStreak++;
      if (_badStreak >= 2) {
        _badStreak = 0;
        _demote();
      }
    } else {
      _badStreak = 0;
    }
  }

  void _demote() {
    final next = tier == GlassTier.full ? GlassTier.standard : GlassTier.minimal;
    _auto = next;
    if (kDebugMode) debugPrint('[GlassQuality] demoted to $next');
    notifyListeners();
    onAutoDemoted?.call(next);
  }

  static bool get _shaderFilterSupported {
    try {
      return ui.ImageFilter.isShaderFilterSupported;
    } catch (_) {
      return false;
    }
  }
}
