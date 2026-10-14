import 'dart:math' as math;

/// A tiny damped spring (unit mass) that keeps its velocity when the target
/// changes, so every animation built on it is naturally interruptible.
///
/// [response] is roughly the time of one oscillation period in seconds
/// (SwiftUI-style); [damping] 1.0 = no overshoot, < 1.0 = bouncy.
///
/// Integrated with fixed sub-steps (<= 1/240 s) so it stays stable no matter
/// how long a frame takes.
class GlassSpring {
  GlassSpring(
    double value, {
    double response = 0.3,
    double damping = 0.7,
    this.restDelta = 0.0008,
    this.restSpeed = 0.01,
  })  : x = value,
        v = 0,
        target = value {
    configure(response: response, damping: damping);
  }

  /// Current value.
  double x;

  /// Current velocity (units per second).
  double v;

  /// Where the spring is heading.
  double target;

  final double restDelta;
  final double restSpeed;

  double _k = 0;
  double _c = 0;

  /// Re-tune the spring without touching position or velocity.
  void configure({required double response, required double damping}) {
    final w = 2 * math.pi / response;
    _k = w * w;
    _c = 2 * damping * w;
  }

  bool get isSettled =>
      (x - target).abs() < restDelta && v.abs() < restSpeed;

  /// Advance the simulation by [dt] seconds.
  void advance(double dt) {
    if (dt <= 0) return;
    final steps = math.min(16, math.max(1, (dt * 240).ceil()));
    final h = dt / steps;
    for (var i = 0; i < steps; i++) {
      v += (-_k * (x - target) - _c * v) * h;
      x += v * h;
    }
    if (isSettled) {
      x = target;
      v = 0;
    }
  }
}
