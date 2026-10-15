import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show PathMetric, lerpDouble;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

/// Studli's sole motion vocabulary. Durations describe perceptual settling;
/// springs stop at a visual tolerance, never after an arbitrary delay.
abstract final class Motion {
  static const instant = Duration(milliseconds: 100);
  static const fast = Duration(milliseconds: 160);
  static const base = Duration(milliseconds: 250);
  static const slow = Duration(milliseconds: 300);
  static const spatial = Duration(milliseconds: 380);
  static const exit = Duration(milliseconds: 150);
  static const scrim = Duration(milliseconds: 180);
  static const stagger = Duration(milliseconds: 35);
  static const loaderDelay = Duration(milliseconds: 150);
  static const opening = Duration(milliseconds: 1050);
  static const handoff = Duration(milliseconds: 180);
  static const illustrationEntrance = Duration(milliseconds: 440);
  static const inkStep = Duration(milliseconds: 333);
  static const teaReaction = Duration(milliseconds: 680);
  static const steamCurl = Duration(milliseconds: 1200);
  static const undo = Duration(seconds: 6);
  static const chrome = Duration(milliseconds: 200);
  static const navIn = Duration(milliseconds: 260);
  static const navOut = Duration(milliseconds: 250);
  static const containerIn = Duration(milliseconds: 270);
  static const containerOut = Duration(milliseconds: 240);
  static const badgeIn = Duration(milliseconds: 180);
  static const badgeOut = Duration(milliseconds: 140);
  static const easeOut = Cubic(.23, 1, .32, 1);
  static const standard = Cubic(.4, 0, .2, 1);
  static const emphasized = Cubic(.2, 0, 0, 1);
  static final snappy = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 380,
    ratio: .78,
  );
  static const smooth = SpringDescription(mass: 1, stiffness: 640, damping: 46);
  static const gentle = SpringDescription(mass: 1, stiffness: 440, damping: 40);
  static const pagerSpring = SpringDescription(
    mass: 1,
    stiffness: 380,
    damping: 28,
  );
  static const imageDismissSpring = SpringDescription(
    mass: 1,
    stiffness: 450,
    damping: 26,
  );
  static const tolerance = Tolerance(distance: .001, velocity: .01);
  static const edge = 24.0, intent = 10.0, angle = .577350269;
  static const flick = 500.0, projection = .16;
  static const pageCommit = .3, fitTolerance = .02;
  /// Press scales: rows/tiles, buttons, icon buttons — never with overshoot.
  static const pressScale = .97, pressButton = .96, pressIcon = .92;
  static final pressSpring = SpringDescription(
    mass: 1,
    stiffness: 700,
    damping: 56,
  );
  static const bookLift = -10.0, liftScale = 1.08;
  static const heartPop = .22, inkBounce = 1.08;
  static const bookmarkPop = .22, chromeTravel = 90.0;
  static const dialogScale = .90, reorderScale = 1.06;
  // This token is a delta in MotionPager; .06 produces a final 0.94 scale.
  static const parallax = .025, departingScale = .06;
  static const pullThreshold = 88.0, rowExtent = 88.0, fullSwipe = .65;
  static const navSurfacePressX = .018, navSurfacePressY = .075;
  static const navVelocityStretch = .025, navMaxStretch = .18;
  static bool reduced(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context);
  static Duration time(BuildContext context, Duration duration) =>
      reduced(context) ? Duration.zero : duration;
  static double rubberBand(double distance, double extent) =>
      distance.sign * (1 - 1 / (distance.abs() * .55 / extent + 1)) * extent;
  static SpringSimulation simulation(
    double from,
    double to,
    double velocity, [
    SpringDescription spring = smooth,
  ]) => SpringSimulation(
    spring,
    from,
    to,
    velocity,
    tolerance: tolerance,
    snapToEnd: true,
  );
}

/// App-level motion preferences, provided once near the root from the store.
/// `lite` strips blur, shaders, elevation shadows and decorative loops on
/// low-end devices; `haptics` is the user's independent haptics preference.
class MotionScope extends InheritedWidget {
  const MotionScope({
    super.key,
    this.lite = false,
    this.haptics = true,
    required super.child,
  });
  final bool lite, haptics;
  static MotionScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MotionScope>();
  static bool liteOf(BuildContext context) => maybeOf(context)?.lite ?? false;
  static bool hapticsOf(BuildContext context) =>
      maybeOf(context)?.haptics ?? true;
  @override
  bool updateShouldNotify(MotionScope old) =>
      old.lite != lite || old.haptics != haptics;
}

/// The app's only haptic vocabulary — five semantic moments. Everything else
/// stays silent: frequent actions (taps, tabs, typing, navigation) never buzz.
abstract final class Haptics {
  static Future<void> checkbox(BuildContext context) =>
      _fire(context, HapticKind.light);
  static Future<void> pickUp(BuildContext context) =>
      _fire(context, HapticKind.medium);
  static Future<void> drop(BuildContext context) =>
      _fire(context, HapticKind.light);
  static Future<void> favorite(BuildContext context) =>
      _fire(context, HapticKind.light);
  static Future<void> error(BuildContext context) =>
      _fire(context, HapticKind.error);

  static Future<void> _fire(BuildContext context, HapticKind kind) async {
    if (!MotionScope.hapticsOf(context)) return;
    // Respect the system touch-feedback preference.
    if (MediaQuery.accessibleNavigationOf(context)) return;
    try {
      switch (kind) {
        case HapticKind.light:
          await HapticFeedback.lightImpact();
        case HapticKind.medium:
          await HapticFeedback.mediumImpact();
        case HapticKind.error:
          await HapticFeedback.vibrate();
          await Future<void>.delayed(const Duration(milliseconds: 56));
          await HapticFeedback.vibrate();
      }
    } catch (_) {
      /* Unsupported hosts are intentionally silent. */
    }
  }
}

enum HapticKind { light, medium, error }

class MotionPagePhysics extends PageScrollPhysics {
  const MotionPagePhysics({super.parent});
  @override
  SpringDescription get spring => Motion.pagerSpring;
  @override
  MotionPagePhysics applyTo(ScrollPhysics? ancestor) =>
      MotionPagePhysics(parent: buildParent(ancestor));
}

class UndoMessage extends StatelessWidget {
  final String message;
  const UndoMessage({super.key, required this.message});
  @override
  Widget build(BuildContext context) =>
      MediaQuery.accessibleNavigationOf(context) || Motion.reduced(context)
      ? Text(message)
      : Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(message),
            const SizedBox(height: 8),
            ExcludeSemantics(
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 1, end: 0),
                duration: Motion.undo,
                builder: (context, value, _) => LinearProgressIndicator(
                  value: value,
                  minHeight: 1,
                  color: DefaultTextStyle.of(context).style.color,
                  backgroundColor: Colors.transparent,
                ),
              ),
            ),
          ],
        );
}

/// Keeps reverse, interruption and release velocity in one physical controller.
class MotionController extends AnimationController {
  MotionController({required super.vsync, super.value, this.reduced = false})
    : super(
        duration: reduced ? Duration.zero : Motion.base,
        reverseDuration: reduced ? Duration.zero : Motion.exit,
      );
  bool reduced;
  TickerFuture settle(double target, [double? releaseVelocity]) {
    final v = releaseVelocity ?? velocity;
    if (reduced) {
      return target == 0 ? super.reverse() : super.forward();
    }
    final simulation = Motion.simulation(
      value,
      target,
      v,
      target == 0 ? Motion.snappy : Motion.smooth,
    );
    return target == 0 ? animateBackWith(simulation) : animateWith(simulation);
  }

  @override
  TickerFuture forward({double? from}) {
    if (from != null) value = from;
    return settle(1);
  }

  @override
  TickerFuture reverse({double? from}) {
    if (from != null) value = from;
    return settle(0);
  }

  @override
  TickerFuture fling({
    double velocity = 1,
    SpringDescription? springDescription,
    AnimationBehavior? animationBehavior,
  }) => settle(velocity < 0 ? 0 : 1, velocity);
}

/// A Listener observes feedback without claiming taps, scrolling or selection.
class PressScale extends StatefulWidget {
  final Widget child;
  final bool lift;
  const PressScale({super.key, required this.child, this.lift = false});
  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale>
    with SingleTickerProviderStateMixin {
  late final controller = AnimationController.unbounded(vsync: this);
  int? pointer;
  Offset? origin;
  bool get enabled {
    final child = widget.child;
    if (child is ButtonStyleButton) return child.enabled;
    if (child is IconButton) return child.onPressed != null;
    if (child is ListTile) {
      return child.enabled &&
          (child.onTap != null || child.onLongPress != null);
    }
    if (child is CheckboxListTile) return child.onChanged != null;
    if (child is SwitchListTile) return child.onChanged != null;
    if (child is Checkbox) return child.onChanged != null;
    if (child is Switch) return child.onChanged != null;
    if (child is InkWell) {
      return child.onTap != null || child.onLongPress != null;
    }
    return true;
  }

  void target(double value) {
    if (Motion.reduced(context)) {
      controller.value = 0;
      return;
    }
    controller.animateWith(
      Motion.simulation(
        controller.value,
        value,
        controller.velocity,
        widget.lift ? Motion.snappy : Motion.pressSpring,
      ),
    );
  }

  void release() {
    pointer = null;
    origin = null;
    target(0);
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (e) {
      if (!enabled || pointer != null) return;
      pointer = e.pointer;
      origin = e.position;
      target(1);
    },
    onPointerMove: (e) {
      if (e.pointer == pointer &&
          origin != null &&
          (e.position - origin!).distance > Motion.intent) {
        release();
      }
    },
    onPointerUp: (e) {
      if (e.pointer == pointer) {
        if (widget.child is CheckboxListTile || widget.child is Checkbox) {
          Haptics.checkbox(context);
        }
        release();
      }
    },
    onPointerCancel: (e) {
      if (e.pointer == pointer) release();
    },
    child: AnimatedBuilder(
      animation: controller,
      child: widget.child,
      builder: (context, child) {
        final value = Motion.reduced(context) ? 0.0 : controller.value;
        if (!widget.lift) {
          final scale = widget.child is ButtonStyleButton
              ? Motion.pressButton
              : Motion.pressScale;
          return Transform.scale(
            scale: 1 + (scale - 1) * value,
            child: child,
          );
        }
        final shadow =
            !MotionScope.liteOf(context) && !Motion.reduced(context);
        return Transform.translate(
          offset: Offset(0, Motion.bookLift * value),
          child: Transform.scale(
            scale: 1 + (Motion.liftScale - 1) * value,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                boxShadow: shadow && value > 0.001
                    ? [
                        BoxShadow(
                          color: Colors.black.withValues(
                            alpha: (.15 * value).clamp(0.0, 1.0),
                          ),
                          blurRadius: 10 * value,
                          offset: Offset(0, 4 * value),
                        ),
                      ]
                    : null,
              ),
              child: child,
            ),
          ),
        );
      },
    ),
  );
}

class FadeThrough extends StatelessWidget {
  final Widget child;
  final Object identity;
  const FadeThrough({super.key, required this.identity, required this.child});
  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: Motion.time(context, Motion.base),
    reverseDuration: Motion.time(context, Motion.exit),
    switchInCurve: Motion.easeOut,
    switchOutCurve: Motion.standard,
    transitionBuilder: (child, animation) => FadeTransition(
      opacity: animation,
      child: Motion.reduced(context)
          ? child
          : SlideTransition(
              position: Tween(
                begin: const Offset(0, .015),
                end: Offset.zero,
              ).animate(animation),
              child: child,
            ),
    ),
    child: KeyedSubtree(key: ValueKey(identity), child: child),
  );
}

class StaggerIn extends StatefulWidget {
  final Widget child;
  final int index;
  final bool animate;
  final Duration delay;
  final double travel;
  final Duration maxDelay;
  const StaggerIn({
    super.key,
    required this.child,
    this.index = 0,
    this.animate = true,
    this.delay = Motion.stagger,
    this.travel = 8,
    this.maxDelay = const Duration(milliseconds: 280),
  });
  @override
  State<StaggerIn> createState() => _StaggerInState();
}

class _StaggerInState extends State<StaggerIn>
    with SingleTickerProviderStateMixin {
  late final controller = AnimationController(
    vsync: this,
    duration: Motion.base,
  );
  Timer? timer;
  bool started = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (started) return;
    started = true;
    if (!widget.animate || Motion.reduced(context) || widget.index >= 8) {
      controller.value = 1;
      return;
    }
    final requested = widget.delay * widget.index;
    final wait = requested > widget.maxDelay ? widget.maxDelay : requested;
    timer = Timer(wait, () {
      if (mounted) controller.forward();
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    child: widget.child,
    builder: (context, child) {
      final t = Motion.reduced(context)
          ? 1.0
          : Motion.easeOut.transform(controller.value);
      return Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, widget.travel * (1 - t)),
          child: child,
        ),
      );
    },
  );
}

/// Paints actual glyph selection rectangles, so large text and wrapping stay
/// aligned. Text remains present and interactive throughout the marker sweep.
class HighlightSweep extends StatefulWidget {
  final TextSpan text;
  final List<TextSelection> matches;
  const HighlightSweep({super.key, required this.text, required this.matches});
  @override
  State<HighlightSweep> createState() => _HighlightSweepState();
}

class _HighlightSweepState extends State<HighlightSweep>
    with SingleTickerProviderStateMixin {
  late final progress = AnimationController(vsync: this, duration: Motion.slow);
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) {
      progress.value = 1;
    } else {
      progress.forward();
    }
  }

  @override
  void dispose() {
    progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final painter = TextPainter(
        text: widget.text,
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout(maxWidth: c.maxWidth);
      final boxes = [
        for (final selection in widget.matches)
          ...painter.getBoxesForSelection(selection).map((e) => e.toRect()),
      ];
      return CustomPaint(
        painter: _HighlightPainter(boxes, progress),
        child: Text.rich(widget.text),
      );
    },
  );
}

class _HighlightPainter extends CustomPainter {
  final List<Rect> boxes;
  final Animation<double> progress;
  _HighlightPainter(this.boxes, this.progress) : super(repaint: progress);
  @override
  void paint(Canvas canvas, Size size) {
    for (final rect in boxes) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(
            rect.left,
            rect.top,
            rect.left + rect.width * progress.value,
            rect.bottom,
          ),
          const Radius.circular(3),
        ),
        Paint()..color = const Color(0xfffbece5),
      );
    }
  }

  @override
  bool shouldRepaint(_HighlightPainter old) => old.boxes != boxes;
}

class CheckStrike extends StatefulWidget {
  final Widget child;
  final bool checked;
  const CheckStrike({super.key, required this.child, required this.checked});
  @override
  State<CheckStrike> createState() => _CheckStrikeState();
}

class _CheckStrikeState extends State<CheckStrike>
    with SingleTickerProviderStateMixin {
  late final progress = AnimationController(
    vsync: this,
    duration: Motion.base,
    value: widget.checked ? 1 : 0,
  );
  @override
  void didUpdateWidget(CheckStrike old) {
    super.didUpdateWidget(old);
    if (widget.checked != old.checked) {
      Haptics.checkbox(context);
      progress.animateTo(
        widget.checked ? 1 : 0,
        duration: Motion.time(context, Motion.base),
        curve: Motion.easeOut,
      );
    }
  }

  @override
  void dispose() {
    progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    InlineSpan? span;
    if (widget.child is Text) {
      final t = widget.child as Text;
      span = t.textSpan ?? TextSpan(text: t.data, style: t.style);
    }
    return CustomPaint(
      foregroundPainter: _StrikePainter(
        progress,
        Theme.of(context).colorScheme.onSurface,
        span: span,
        direction: Directionality.of(context),
        scaler: MediaQuery.textScalerOf(context),
      ),
      child: FadeTransition(
        opacity: Tween<double>(begin: 1, end: .45).animate(progress),
        child: widget.child,
      ),
    );
  }
}

class _StrikePainter extends CustomPainter {
  final Animation<double> progress;
  final Color color;
  final InlineSpan? span;
  final TextDirection direction;
  final TextScaler scaler;
  _StrikePainter(
    this.progress,
    this.color, {
    this.span,
    this.direction = TextDirection.ltr,
    this.scaler = TextScaler.noScaling,
  }) : super(repaint: progress);

  @override
  void paint(Canvas canvas, Size size) {
    if (progress.value <= 0) return;
    final paint = Paint()
      ..color = color.withValues(alpha: .55)
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.3;

    if (span != null && size.width > 0) {
      final textPainter = TextPainter(
        text: span,
        textDirection: direction,
        textScaler: scaler,
      )..layout(maxWidth: size.width);

      final totalLen = span!.toPlainText().length;
      final boxes = textPainter.getBoxesForSelection(
        TextSelection(baseOffset: 0, extentOffset: totalLen),
      );

      if (boxes.isNotEmpty) {
        final n = boxes.length;
        for (var i = 0; i < n; i++) {
          final box = boxes[i];
          final lineProgress = ((progress.value - i / n) * n).clamp(0.0, 1.0);
          if (lineProgress <= 0) continue;
          final y = (box.top + box.bottom) * 0.52;
          final width = box.right - box.left;
          canvas.drawLine(
            Offset(box.left, y),
            Offset(box.left + width * lineProgress, y),
            paint,
          );
        }
        return;
      }
    }

    canvas.drawLine(
      Offset(0, size.height / 2),
      Offset(size.width * progress.value, size.height / 2),
      paint,
    );
  }

  @override
  bool shouldRepaint(_StrikePainter old) =>
      old.color != color || old.span != span;
}

class LivingInkCheckbox extends StatefulWidget {
  final bool checked;
  final ValueChanged<bool>? onChanged;
  const LivingInkCheckbox({
    super.key,
    required this.checked,
    required this.onChanged,
  });

  @override
  State<LivingInkCheckbox> createState() => _LivingInkCheckboxState();
}

class _LivingInkCheckboxState extends State<LivingInkCheckbox>
    with TickerProviderStateMixin {
  late final stroke = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
    value: widget.checked ? 1 : 0,
  );
  late final bounce = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  );
  late final Animation<double> bounceScale = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween<double>(begin: 1.0, end: 0.84).chain(
        CurveTween(curve: Curves.easeOutCubic),
      ),
      weight: 25,
    ),
    TweenSequenceItem(
      tween: Tween<double>(begin: 0.84, end: 1.15).chain(
        CurveTween(curve: Curves.easeOutBack),
      ),
      weight: 45,
    ),
    TweenSequenceItem(
      tween: Tween<double>(begin: 1.15, end: 1.0).chain(
        CurveTween(curve: Curves.easeInCubic),
      ),
      weight: 30,
    ),
  ]).animate(bounce);

  @override
  void didUpdateWidget(LivingInkCheckbox oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.checked == widget.checked) return;
    if (widget.checked) {
      stroke.animateTo(
        1,
        duration: Motion.time(context, const Duration(milliseconds: 220)),
        curve: Curves.easeOutBack,
      );
      if (!Motion.reduced(context)) {
        bounce.forward(from: 0.0);
      }
      Haptics.checkbox(context);
    } else {
      stroke.animateTo(
        0,
        duration: Motion.time(context, const Duration(milliseconds: 160)),
        curve: Curves.easeInQuad,
      );
      if (!Motion.reduced(context)) {
        bounce.forward(from: 0.0);
      }
    }
  }

  @override
  void dispose() {
    stroke.dispose();
    bounce.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    return Semantics(
      checked: widget.checked,
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onChanged == null
            ? null
            : () => widget.onChanged!(!widget.checked),
        child: SizedBox(
          width: 36,
          height: 36,
          child: Center(
            child: AnimatedBuilder(
              animation: bounce,
              builder: (context, child) => Transform.scale(
                scale: bounce.isAnimating ? bounceScale.value : 1.0,
                child: child,
              ),
              child: SizedBox(
                width: 22,
                height: 22,
                child: CustomPaint(
                  painter: _LivingInkCheckPainter(
                    stroke,
                    scheme.onSurface,
                    dark: dark,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LivingInkCheckPainter extends CustomPainter {
  final Animation<double> progress;
  final Color ink;
  final bool dark;
  _LivingInkCheckPainter(this.progress, this.ink, {this.dark = false})
      : super(repaint: progress);

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final boxRect = Rect.fromCenter(center: center, width: 20, height: 20);
    final box = RRect.fromRectAndRadius(boxRect, const Radius.circular(6.0));
    final t = progress.value.clamp(0.0, 1.0);

    // Subtle outline / border
    final strokeColor = ink.withValues(
      alpha: (.30 + .70 * t).clamp(0.0, 1.0),
    );
    canvas.drawRRect(
      box,
      Paint()
        ..color = strokeColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );

    // Animated fill
    if (t > 0.01) {
      canvas.drawRRect(
        box,
        Paint()
          ..color = ink.withValues(alpha: t)
          ..style = PaintingStyle.fill,
      );

      // Checkmark drawn in contrasting color (white on ink, or dark paper on light surface)
      final checkColor = dark ? const Color(0xff1c1b1a) : Colors.white;
      final check = Path()
        ..moveTo(center.dx - 5.0, center.dy + 0.2)
        ..lineTo(center.dx - 1.2, center.dy + 4.0)
        ..lineTo(center.dx + 5.2, center.dy - 3.5);

      final metrics = check.computeMetrics().toList();
      final path = Path();
      for (final metric in metrics) {
        path.addPath(
          metric.extractPath(0, metric.length * t),
          Offset.zero,
        );
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = checkColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
  }

  @override
  bool shouldRepaint(_LivingInkCheckPainter oldDelegate) =>
      oldDelegate.ink != ink || oldDelegate.dark != dark;
}

class DelayedLoader extends StatefulWidget {
  final Widget child;
  const DelayedLoader({
    super.key,
    this.child = const LinearProgressIndicator(),
  });
  @override
  State<DelayedLoader> createState() => _DelayedLoaderState();
}

class _DelayedLoaderState extends State<DelayedLoader> {
  bool visible = false;
  Timer? timer;
  @override
  void initState() {
    super.initState();
    timer = Timer(Motion.loaderDelay, () {
      if (mounted) setState(() => visible = true);
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
    opacity: visible ? 1 : 0,
    duration: Motion.fast,
    child: widget.child,
  );
}

class DrawOn extends StatefulWidget {
  final Path path;
  final Color color;
  final Size size;
  const DrawOn({
    super.key,
    required this.path,
    required this.color,
    this.size = const Size(32, 32),
  });
  @override
  State<DrawOn> createState() => _DrawOnState();
}

class _DrawOnState extends State<DrawOn> with SingleTickerProviderStateMixin {
  late final controller = AnimationController(
    vsync: this,
    duration: Motion.slow,
  );
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) {
      controller.value = 1;
    } else {
      controller.forward();
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: widget.size,
    painter: _StrokePainter(widget.path, widget.color, controller),
  );
}

class _StrokePainter extends CustomPainter {
  final Path path;
  final Color color;
  final Animation<double> progress;
  final List<PathMetric> metrics;
  _StrokePainter(this.path, this.color, this.progress)
    : metrics = path.computeMetrics().toList(),
      super(repaint: progress);
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 32, size.height / 32);
    final trace = Path();
    for (final metric in metrics) {
      trace.addPath(
        metric.extractPath(0, metric.length * progress.value),
        Offset.zero,
      );
    }
    canvas.drawPath(
      trace,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_StrokePainter old) =>
      old.path != path || old.color != color;
}

class SuccessCheck extends StatelessWidget {
  const SuccessCheck({super.key});
  static final inkPath = Path()
    ..moveTo(5, 16)
    ..quadraticBezierTo(9, 20, 13, 24)
    ..quadraticBezierTo(20, 16, 27, 7);
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Complete',
    child: DrawOn(
      path: inkPath,
      color:
          DefaultTextStyle.of(context).style.color ??
          Theme.of(context).colorScheme.onSurface,
    ),
  );
}

class BookmarkMark extends StatefulWidget {
  final bool active;
  const BookmarkMark({super.key, required this.active});
  @override
  State<BookmarkMark> createState() => _BookmarkMarkState();
}

class _BookmarkMarkState extends State<BookmarkMark>
    with SingleTickerProviderStateMixin {
  late final ink = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
    value: widget.active ? 1 : 0,
  );

  @override
  void didUpdateWidget(BookmarkMark oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) {
      ink.animateTo(
        widget.active ? 1 : 0,
        duration: Motion.time(context, const Duration(milliseconds: 180)),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  void dispose() {
    ink.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: ink,
    builder: (context, _) => Transform.scale(
      scale: Motion.reduced(context)
          ? 1
          : 1 + Motion.bookmarkPop * math.sin(ink.value * math.pi),
      child: CustomPaint(
        size: const Size(24, 24),
        painter: _BookmarkInk(
          ink.value,
          Theme.of(context).colorScheme.onSurface,
        ),
      ),
    ),
  );
}

class _BookmarkInk extends CustomPainter {
  final double fill;
  final Color ink;
  _BookmarkInk(this.fill, this.ink);
  static final ribbon = Path()
    ..moveTo(6.2, 3)
    ..quadraticBezierTo(12, 2.6, 18, 3.2)
    ..quadraticBezierTo(17.7, 12, 18, 21)
    ..lineTo(12, 17)
    ..lineTo(6, 21)
    ..quadraticBezierTo(6.4, 12, 6.2, 3)
    ..close();
  @override
  void paint(Canvas canvas, Size size) {
    if (fill > 0) {
      canvas.save();
      canvas.clipPath(ribbon);
      canvas.drawRect(
        Rect.fromLTWH(0, 24 * (1 - fill), 24, 24 * fill),
        Paint()..color = const Color(0xff1a3a5c),
      );
      canvas.restore();
    }
    canvas.drawPath(
      ribbon,
      Paint()
        ..color = ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_BookmarkInk old) => fill != old.fill || ink != old.ink;
}

/// A brief physical response on a deliberate state change, never on mount.
class ToggleMark extends StatefulWidget {
  final bool active;
  final Widget child;
  const ToggleMark({super.key, required this.active, required this.child});
  @override
  State<ToggleMark> createState() => _ToggleMarkState();
}

class _ToggleMarkState extends State<ToggleMark>
    with SingleTickerProviderStateMixin {
  late final spring = AnimationController.unbounded(vsync: this);
  @override
  void didUpdateWidget(ToggleMark old) {
    super.didUpdateWidget(old);
    if (old.active != widget.active && !Motion.reduced(context)) {
      spring.value = .18;
      spring.animateWith(Motion.simulation(.18, 0, 0, Motion.snappy));
    }
  }

  @override
  void dispose() {
    spring.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: spring,
    builder: (context, child) => Transform.scale(
      scale: Motion.reduced(context) ? 1 : 1 + spring.value,
      child: child,
    ),
    child: AnimatedSwitcher(
      duration: Motion.time(context, Motion.base),
      reverseDuration: Motion.exit,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SizeTransition(
          axis: Axis.horizontal,
          sizeFactor: animation,
          child: child,
        ),
      ),
      child: KeyedSubtree(key: ValueKey(widget.active), child: widget.child),
    ),
  );
}

class ReaderChrome extends StatelessWidget {
  final bool visible;
  final double direction;
  final Widget child;
  final Duration delay;
  const ReaderChrome({
    super.key,
    required this.visible,
    required this.direction,
    required this.child,
    this.delay = Duration.zero,
  });
  @override
  Widget build(BuildContext context) {
    final total = const Duration(milliseconds: 220) + delay;
    final start = total.inMicroseconds == 0
        ? 0.0
        : delay.inMicroseconds / total.inMicroseconds;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: visible ? 1 : 0),
      duration: Motion.time(context, total),
      curve: Interval(start, 1, curve: Curves.fastEaseInToSlowEaseOut),
      child: ExcludeSemantics(
        excluding: !visible,
        child: IgnorePointer(ignoring: !visible, child: child),
      ),
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(
            0,
            Motion.reduced(context) ? 0 : direction * (1 - value) * 90,
          ),
          child: child,
        ),
      ),
    );
  }
}

class PullReveal extends StatefulWidget {
  final ValueNotifier<double>? progress;
  final Widget child;
  const PullReveal({super.key, this.progress, required this.child});
  @override
  State<PullReveal> createState() => _PullRevealState();
}

class _PullRevealState extends State<PullReveal>
    with SingleTickerProviderStateMixin {
  late final spring = AnimationController.unbounded(vsync: this);
  void changed() {
    final value = widget.progress?.value ?? 0;
    if (value == 0 && !Motion.reduced(context)) {
      spring.animateWith(
        Motion.simulation(spring.value, 0, spring.velocity, Motion.gentle),
      );
    } else {
      spring.value = value;
    }
  }

  @override
  void initState() {
    super.initState();
    widget.progress?.addListener(changed);
  }

  @override
  void didUpdateWidget(PullReveal old) {
    super.didUpdateWidget(old);
    if (old.progress != widget.progress) {
      old.progress?.removeListener(changed);
      widget.progress?.addListener(changed);
    }
  }

  @override
  void dispose() {
    widget.progress?.removeListener(changed);
    spring.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: spring,
    child: widget.child,
    builder: (context, child) => Transform.translate(
      offset: Offset(0, Motion.reduced(context) ? 0 : -4 * spring.value),
      child: Transform.scale(
        scale: Motion.reduced(context) ? 1 : 1 + .018 * spring.value,
        child: child,
      ),
    ),
  );
}

class SharedElement extends StatelessWidget {
  final Object tag;
  final Widget child;
  const SharedElement({super.key, required this.tag, required this.child});
  @override
  Widget build(BuildContext context) => HeroMode(
    enabled: !Motion.reduced(context),
    child: Hero(tag: tag, transitionOnUserGestures: false, child: child),
  );
}

/// Expands a paper surface from the exact tapped geometry, then reveals the
/// destination. The surface remains interruptible because it is driven only by
/// the route animation (including reverse pops).
class ContainerRoute<T> extends PageRouteBuilder<T> {
  final Rect sourceBounds;
  ContainerRoute({
    required WidgetBuilder builder,
    required this.sourceBounds,
    super.settings,
  }) : super(
         transitionDuration: const Duration(milliseconds: 320),
         reverseTransitionDuration: const Duration(milliseconds: 280),
         pageBuilder: (context, animation, secondaryAnimation) =>
             builder(context),
         transitionsBuilder: (context, animation, secondaryAnimation, child) =>
             _ContainerTransform(
               sourceBounds: sourceBounds,
               animation: animation,
               child: child,
             ),
       );
}

class _ContainerTransform extends StatelessWidget {
  final Rect sourceBounds;
  final Animation<double> animation;
  final Widget child;
  const _ContainerTransform({
    required this.sourceBounds,
    required this.animation,
    required this.child,
  });

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        if (Motion.reduced(context)) return child!;
        final overlay = Overlay.maybeOf(context)?.context.findRenderObject();
        final origin = overlay is RenderBox
            ? overlay.globalToLocal(sourceBounds.topLeft)
            : sourceBounds.topLeft;
        final localSource = origin & sourceBounds.size;
        final target = Offset.zero & constraints.biggest;
        final t = Curves.easeOutCubic.transform(animation.value.clamp(0.0, 1.0));
        final rect = Rect.lerp(localSource, target, t)!;
        final radius = 14.0 * (1 - t);
        final elevation = 16.0 * (1 - t);

        return Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(
              color: Colors.black.withValues(
                alpha: (t * 0.40).clamp(0.0, 0.40),
              ),
            ),
            Positioned.fromRect(
              rect: rect,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(radius),
                  boxShadow: [
                    if (elevation > 0.5)
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.14 * (1 - t)),
                        blurRadius: elevation,
                        offset: Offset(0, 6 * (1 - t)),
                      ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(radius),
                  child: Material(
                    color: Theme.of(context).scaffoldBackgroundColor,
                    child: OverflowBox(
                      alignment: Alignment.topCenter,
                      minWidth: constraints.maxWidth,
                      maxWidth: constraints.maxWidth,
                      minHeight: constraints.maxHeight,
                      maxHeight: constraints.maxHeight,
                      child: Opacity(
                        opacity: Curves.easeOutCubic.transform(
                          animation.value.clamp(0.0, 1.0),
                        ),
                        child: child,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}

/// Rejects app drags in Android back edges and diagonal intent within ~10 dp.
/// Descendant horizontal scrollers retain gesture-arena priority.
class ContentDragRecognizer extends HorizontalDragGestureRecognizer {
  ContentDragRecognizer({super.debugOwner});
  double viewportWidth = 0;
  bool enabled = true;
  bool Function()? canStart;
  final starts = <int, Offset>{};
  @override
  bool isPointerAllowed(PointerEvent event) =>
      enabled &&
      (canStart?.call() ?? true) &&
      event.position.dx >= Motion.edge &&
      event.position.dx <= viewportWidth - Motion.edge &&
      super.isPointerAllowed(event);
  @override
  void addAllowedPointer(PointerDownEvent event) {
    starts[event.pointer] = event.position;
    super.addAllowedPointer(event);
  }

  @override
  void handleEvent(PointerEvent event) {
    final start = starts[event.pointer];
    if (event is PointerMoveEvent && start != null) {
      final d = event.position - start;
      if (d.distance >= Motion.intent) {
        starts.remove(event.pointer);
        if (d.dy.abs() > d.dx.abs() * Motion.angle) {
          resolve(GestureDisposition.rejected);
          stopTrackingPointer(event.pointer);
          return;
        }
      }
    }
    if (event is PointerUpEvent || event is PointerCancelEvent) {
      starts.remove(event.pointer);
    }
    super.handleEvent(event);
  }
}

class PagerLock extends InheritedWidget {
  final ValueNotifier<bool> locked;
  const PagerLock({super.key, required this.locked, required super.child});
  static ValueNotifier<bool>? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PagerLock>()?.locked;
  @override
  bool updateShouldNotify(PagerLock old) => old.locked != locked;
}

class SwipeActions extends StatefulWidget {
  final Widget child;
  final VoidCallback onFavorite, onMove, onDelete;
  const SwipeActions({
    super.key,
    required this.child,
    required this.onFavorite,
    required this.onMove,
    required this.onDelete,
  });
  @override
  State<SwipeActions> createState() => _SwipeActionsState();
}

class _SwipeActionsState extends State<SwipeActions>
    with SingleTickerProviderStateMixin {
  late final x = AnimationController.unbounded(vsync: this);
  double width = 1, raw = 0;
  bool armed = false;
  void settle(double target, double v) =>
      x.animateWith(Motion.simulation(x.value, target, v, Motion.snappy));
  void action(VoidCallback callback) {
    callback();
    settle(0, 0);
  }

  @override
  void dispose() {
    x.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      width = c.maxWidth;
      return RawGestureDetector(
        gestures: {
          ContentDragRecognizer:
              GestureRecognizerFactoryWithHandlers<ContentDragRecognizer>(
                () => ContentDragRecognizer(debugOwner: this),
                (r) {
                  r.viewportWidth = MediaQuery.sizeOf(context).width;
                  r.onStart = (_) {
                    raw = x.value;
                    x.stop();
                  };
                  r.onUpdate = (d) {
                    raw += d.delta.dx;
                    x.value = raw.abs() <= width * Motion.fullSwipe
                        ? raw
                        : raw.sign * width * Motion.fullSwipe +
                              Motion.rubberBand(
                                raw - raw.sign * width * Motion.fullSwipe,
                                width,
                              );
                    armed = raw.abs() >= width * Motion.fullSwipe;
                  };
                  r.onEnd = (d) {
                    final v = d.velocity.pixelsPerSecond.dx;
                    if (armed) {
                      action(raw > 0 ? widget.onFavorite : widget.onDelete);
                    } else {
                      final projected = x.value + v * Motion.projection;
                      settle(
                        projected.abs() > Motion.rowExtent * .5
                            ? projected.sign * Motion.rowExtent * 2
                            : 0,
                        v,
                      );
                    }
                    armed = false;
                  };
                  r.onCancel = () => settle(0, 0);
                },
              ),
        },
        child: AnimatedBuilder(
          animation: x,
          child: widget.child,
          builder: (context, child) => ClipRect(
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned.fill(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      TextButton(
                        onPressed: () => action(widget.onFavorite),
                        child: const Text('Favorite'),
                      ),
                      Row(
                        children: [
                          TextButton(
                            onPressed: () => action(widget.onMove),
                            child: const Text('Move'),
                          ),
                          TextButton(
                            onPressed: () => action(widget.onDelete),
                            child: const Text('Delete'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Transform.translate(
                  offset: Offset(x.value, 0),
                  child: Material(
                    color: Theme.of(context).colorScheme.surface,
                    child: child,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// Keyed measured layout: capture old positions, perform final layout, then
/// transform back to those positions and spring to zero (FLIP).
class MotionList extends StatefulWidget {
  final List<Widget> children;
  const MotionList({super.key, required this.children});
  @override
  State<MotionList> createState() => _MotionListState();
}

class _MotionListState extends State<MotionList> {
  final keys = <Key, GlobalKey>{};
  final offsets = <Key, Offset>{};
  final leaving = <Key, Widget>{};
  final arriving = <Key>{};
  List<Key> previousOrder = [];
  Map<Key, Offset> positions() => {
    for (final e in keys.entries)
      if (e.value.currentContext?.findRenderObject() case final RenderBox box
          when box.hasSize)
        e.key: box.localToGlobal(Offset.zero),
  };
  @override
  void didUpdateWidget(MotionList old) {
    super.didUpdateWidget(old);
    final before = old.children.map((e) => e.key).toList(),
        after = widget.children.map((e) => e.key).toList();
    if (before.toString() == after.toString()) return;
    arriving.clear();
    arriving.addAll(
      after.whereType<Key>().where(
        (key) => !before.contains(key) && !leaving.containsKey(key),
      ),
    );
    final previous = positions();
    for (final child in old.children) {
      if (!after.contains(child.key)) leaving[child.key!] = child;
    }
    for (final key in after) {
      leaving.remove(key);
    }
    previousOrder = before.cast<Key>();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final next = positions();
      setState(() {
        offsets.clear();
        for (final e in next.entries) {
          if (previous[e.key] != null) {
            offsets[e.key] = previous[e.key]! - e.value;
          }
        }
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final rendered = [...widget.children];
    for (final e in leaving.entries) {
      final index = previousOrder.indexOf(e.key).clamp(0, rendered.length);
      rendered.insert(index, e.value);
    }
    return Column(
      children: [
        for (final e in rendered)
          _LayoutSettle(
            key: e.key,
            offset: offsets[e.key] ?? Offset.zero,
            child: KeyedSubtree(
              key: keys.putIfAbsent(e.key!, () => GlobalKey()),
              child: ListItemExit(
                visible: !leaving.containsKey(e.key),
                enter: arriving.contains(e.key),
                onComplete: () {
                  if (mounted && leaving.containsKey(e.key)) {
                    setState(() => leaving.remove(e.key));
                  }
                },
                child: IgnorePointer(
                  ignoring: leaving.containsKey(e.key),
                  child: ExcludeSemantics(
                    excluding: leaving.containsKey(e.key),
                    child: e,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class ListItemExit extends StatefulWidget {
  final Widget child;
  final VoidCallback onComplete;
  final bool visible, enter;
  const ListItemExit({
    super.key,
    required this.child,
    required this.onComplete,
    this.visible = false,
    this.enter = false,
  });
  @override
  State<ListItemExit> createState() => _ListItemExitState();
}

class _ListItemExitState extends State<ListItemExit>
    with SingleTickerProviderStateMixin {
  late final controller = AnimationController(
    vsync: this,
    value: widget.enter ? 0 : 1,
    duration: Motion.exit,
  );
  bool started = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (started) return;
    started = true;
    if (controller.value != (widget.visible ? 1 : 0)) settle();
  }

  @override
  void didUpdateWidget(ListItemExit old) {
    super.didUpdateWidget(old);
    if (old.visible != widget.visible) settle();
  }

  void settle() {
    final target = widget.visible ? 1.0 : 0.0;
    final velocity = controller.velocity;
    final future = Motion.reduced(context)
        ? controller.animateTo(target, duration: Motion.fast)
        : widget.visible
        ? controller.animateWith(
            Motion.simulation(
              controller.value,
              target,
              velocity,
              Motion.snappy,
            ),
          )
        : controller.animateBackWith(
            Motion.simulation(
              controller.value,
              target,
              velocity,
              Motion.snappy,
            ),
          );
    future.whenCompleteOrCancel(() {
      if (mounted && !widget.visible && controller.value <= .001) {
        widget.onComplete();
      }
    });
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizeTransition(
    sizeFactor: controller,
    alignment: Alignment.topCenter,
    child: FadeTransition(opacity: controller, child: widget.child),
  );
}

class _LayoutSettle extends StatefulWidget {
  final Offset offset;
  final Widget child;
  const _LayoutSettle({super.key, required this.offset, required this.child});
  @override
  State<_LayoutSettle> createState() => _LayoutSettleState();
}

class _LayoutSettleState extends State<_LayoutSettle>
    with SingleTickerProviderStateMixin {
  late final spring = AnimationController.unbounded(vsync: this, value: 1);
  Offset delta = Offset.zero;
  @override
  void didUpdateWidget(_LayoutSettle old) {
    super.didUpdateWidget(old);
    if (widget.offset != old.offset &&
        widget.offset != Offset.zero &&
        !Motion.reduced(context)) {
      delta = widget.offset + delta * (1 - spring.value);
      spring.value = 0;
      spring.animateWith(Motion.simulation(0, 1, 0));
    }
  }

  @override
  void dispose() {
    spring.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: spring,
    child: widget.child,
    builder: (context, child) =>
        Transform.translate(offset: delta * (1 - spring.value), child: child),
  );
}

class Nudge extends StatefulWidget {
  final Widget child;
  final Object? error;
  const Nudge({super.key, required this.child, this.error});
  @override
  State<Nudge> createState() => _NudgeState();
}

class _NudgeState extends State<Nudge> with SingleTickerProviderStateMixin {
  late final animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
  );
  bool started = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!started) {
      started = true;
      if (widget.error != null && !Motion.reduced(context)) {
        animation.forward();
        Haptics.error(context);
      }
    }
  }

  @override
  void didUpdateWidget(Nudge old) {
    super.didUpdateWidget(old);
    if (widget.error != null &&
        widget.error != old.error &&
        !Motion.reduced(context)) {
      Haptics.error(context);
      animation.forward(from: 0);
    }
  }

  @override
  void dispose() {
    animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: animation,
    child: widget.child,
    builder: (context, child) {
      const points = [0.0, -10.0, 10.0, -7.0, 7.0, -3.0, 3.0, 0.0];
      final position = animation.value * (points.length - 1);
      final index = position.floor().clamp(0, points.length - 2);
      final offset = lerpDouble(
        points[index],
        points[index + 1],
        position - index,
      )!;
      return Transform.translate(offset: Offset(offset, 0), child: child);
    },
  );
}

class MotionPager extends StatefulWidget {
  final AnimationController progress;
  final List<Widget> children;
  final int selected;
  final ValueChanged<int> onSelected;
  final ValueChanged<bool>? onDragging;
  final bool reserveEdges;
  final bool externalDriving;
  final int interactionEpoch;
  const MotionPager({
    super.key,
    required this.progress,
    required this.children,
    required this.selected,
    required this.onSelected,
    this.onDragging,
    this.reserveEdges = true,
    this.externalDriving = false,
    this.interactionEpoch = 0,
  });
  @override
  State<MotionPager> createState() => _MotionPagerState();
}

class _MotionPagerState extends State<MotionPager> {
  final warmed = <int>{};
  double width = 1;
  double raw = 0;
  int anchor = 0;
  bool dragging = false, chaining = false;
  Offset? pointerStart;
  VelocityTracker? velocity;
  bool blocked = false;
  ValueNotifier<bool>? lock;
  int get last => widget.children.length - 1;
  void prewarm(int index) {
    for (var i = index - 1; i <= index + 1; i++) {
      if (i >= 0 && i <= last) warmed.add(i);
    }
  }

  @override
  void initState() {
    super.initState();
    prewarm(widget.selected);
  }

  @override
  void didUpdateWidget(MotionPager old) {
    super.didUpdateWidget(old);
    if (old.interactionEpoch != widget.interactionEpoch) {
      dragging = false;
      chaining = false;
      pointerStart = null;
      widget.onDragging?.call(false);
    }
    if (widget.externalDriving) {
      warmed.addAll(List.generate(widget.children.length, (i) => i));
    }
    if (old.selected != widget.selected && !dragging) anchor = old.selected;
    prewarm(widget.selected);
  }

  void begin() {
    if (blocked) return;
    dragging = true;
    anchor = widget.progress.value.round().clamp(0, last);
    raw = widget.progress.value;
    widget.progress.stop();
    widget.onDragging?.call(true);
    FocusManager.instance.primaryFocus?.unfocus();
  }

  void update(double dx) {
    if (!dragging || blocked) return;
    raw -=
        dx / width * (Directionality.of(context) == TextDirection.rtl ? -1 : 1);
    final boundary = raw.clamp(0.0, last.toDouble());
    widget.progress.value =
        boundary + Motion.rubberBand((raw - boundary) * width, width) / width;
    final index = widget.progress.value.round().clamp(0, last);
    if (!warmed.contains(index)) setState(() => prewarm(index));
  }

  void end(double pixelsPerSecond) {
    if (!dragging) return;
    dragging = false;
    chaining = false;
    widget.onDragging?.call(false);
    final v =
        -pixelsPerSecond /
        width *
        (Directionality.of(context) == TextDirection.rtl ? -1 : 1);
    final projected = widget.progress.value + v * Motion.projection;
    final target =
        (pixelsPerSecond.abs() >= Motion.flick
                ? anchor + v.sign.toInt()
                : projected.round())
            .clamp(0, last);
    widget.onSelected(target);
    if (Motion.reduced(context)) {
      widget.progress.value = target.toDouble();
    } else {
      widget.progress.animateWith(
        Motion.simulation(
          widget.progress.value,
          target.toDouble(),
          v,
          Motion.pagerSpring,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    lock = PagerLock.of(context);
    blocked = lock?.value ?? false;
    return LayoutBuilder(
      builder: (context, c) {
        width = c.maxWidth;
        return Listener(
          onPointerDown: (e) {
            pointerStart = e.position;
            velocity = VelocityTracker.withKind(e.kind)
              ..addPosition(e.timeStamp, e.position);
          },
          onPointerMove: (e) => velocity?.addPosition(e.timeStamp, e.position),
          onPointerUp: (_) {
            if (chaining) end(velocity?.getVelocity().pixelsPerSecond.dx ?? 0);
            pointerStart = null;
          },
          onPointerCancel: (_) {
            end(0);
            pointerStart = null;
          },
          child: NotificationListener<ScrollNotification>(
            onNotification: (n) {
              if (n is OverscrollNotification &&
                  n.metrics.axis == Axis.horizontal &&
                  n.dragDetails != null &&
                  pointerStart != null &&
                  !blocked &&
                  pointerStart!.dx >= Motion.edge &&
                  pointerStart!.dx <=
                      MediaQuery.sizeOf(context).width - Motion.edge) {
                if (!chaining) {
                  begin();
                  chaining = true;
                }
                update(-n.overscroll);
              }
              return false;
            },
            child: RawGestureDetector(
              behavior: HitTestBehavior.translucent,
              gestures: {
                ContentDragRecognizer:
                    GestureRecognizerFactoryWithHandlers<ContentDragRecognizer>(
                      () => ContentDragRecognizer(debugOwner: this),
                      (r) {
                        r.viewportWidth = MediaQuery.sizeOf(context).width;
                        r.enabled = !blocked;
                        r.canStart = () => !(lock?.value ?? false);
                        r.onStart = (_) => begin();
                        r.onUpdate = (d) => update(d.delta.dx);
                        r.onEnd = (d) => end(d.velocity.pixelsPerSecond.dx);
                        r.onCancel = () => end(0);
                      },
                    ),
              },
              child: ClipRect(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    for (var i = 0; i <= last; i++)
                      if (warmed.contains(i))
                        AnimatedBuilder(
                          key: ValueKey('pager-slot-$i'),
                          animation: widget.progress,
                          child: RepaintBoundary(
                            child: HeroMode(
                              enabled: i == widget.selected,
                              child: Focus(
                                descendantsAreFocusable: i == widget.selected,
                                descendantsAreTraversable: i == widget.selected,
                                child: KeyedSubtree(
                                  key: ValueKey('tab-page-$i'),
                                  child: widget.children[i],
                                ),
                              ),
                            ),
                          ),
                          builder: (context, child) {
                            final distance = i - widget.progress.value;
                            final active = i == widget.selected;
                            final reduced = Motion.reduced(context);
                            return Offstage(
                              offstage:
                                  distance.abs() > 1.01 ||
                                  (!widget.progress.isAnimating &&
                                      !dragging &&
                                      !widget.externalDriving &&
                                      !active),
                              child: TickerMode(
                                enabled: active || distance.abs() < 1,
                                child: ExcludeSemantics(
                                  excluding: !active,
                                  child: IgnorePointer(
                                    ignoring: !active,
                                    child: Transform.translate(
                                      offset: Offset(
                                        distance *
                                            (Directionality.of(context) ==
                                                    TextDirection.rtl
                                                ? -1
                                                : 1) *
                                            width *
                                            (!reduced && i == anchor
                                                ? 1 - Motion.parallax
                                                : 1),
                                        0,
                                      ),
                                      child: Transform.scale(
                                        scale: reduced
                                            ? 1
                                            : 1 -
                                                  Motion.departingScale *
                                                      distance.abs().clamp(
                                                        0,
                                                        1,
                                                      ),
                                        child: child!,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class FadeIn extends StatefulWidget {
  final Widget child;
  const FadeIn({super.key, required this.child});
  @override
  State<FadeIn> createState() => _FadeInState();
}

class _FadeInState extends State<FadeIn> with SingleTickerProviderStateMixin {
  late final animation = AnimationController(
    vsync: this,
    duration: Motion.base,
  );
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) {
      animation.value = 1;
    } else {
      animation.forward();
    }
  }

  @override
  void dispose() {
    animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: animation.drive(CurveTween(curve: Motion.easeOut)),
    child: widget.child,
  );
}
