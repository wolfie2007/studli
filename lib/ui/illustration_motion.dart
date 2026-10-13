import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'motion.dart';
import 'ambient_motion.dart';
import 'ink_trace.dart';
import 'dart:math' as math;

/// A finite, gentle entrance. The SVG is a cached child and is never rebuilt
/// per frame; hidden pages inherit TickerMode and reduced motion is immediate.
class GentleIllustration extends StatefulWidget {
  final Widget child;
  final bool active, enabled;
  final String? personality;
  const GentleIllustration({
    super.key,
    required this.child,
    this.active = true,
    this.enabled = true,
    this.personality,
  });
  @override
  State<GentleIllustration> createState() => _GentleIllustrationState();
}

class _GentleIllustrationState extends State<GentleIllustration>
    with TickerProviderStateMixin {
  late final entrance = AnimationController(
    vsync: this,
    duration: Motion.illustrationEntrance,
  );
  late final reaction = AnimationController(
    vsync: this,
    duration: Motion.teaReaction,
  );
  bool played = false;
  bool touched = false;
  void start() {
    if (!widget.enabled || Motion.reduced(context)) {
      entrance.value = 1;
      played = true;
      return;
    }
    if (widget.active && !played) {
      played = true;
      entrance.forward();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    start();
  }

  @override
  void didUpdateWidget(GentleIllustration oldWidget) {
    super.didUpdateWidget(oldWidget);
    start();
  }

  @override
  void dispose() {
    entrance.dispose();
    reaction.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: Listener(
      onPointerDown: (_) {
        if (widget.active &&
            widget.enabled &&
            !Motion.reduced(context) &&
            AmbientMotion.allowed.value &&
            !reaction.isAnimating) {
          reaction.forward(from: 0);
          setState(() => touched = true);
        }
      },
      child: AnimatedBuilder(
        animation: Listenable.merge([entrance, reaction]),
        child: RepaintBoundary(child: widget.child),
        builder: (context, child) {
          final t = Motion.reduced(context) || !widget.enabled
              ? 1.0
              : Motion.easeOut.transform(entrance.value);
          final ink = Stack(
            alignment: Alignment.center,
            children: [
              Opacity(opacity: .3 + .7 * t, child: child),
              if (widget.personality != null &&
                  widget.enabled &&
                  !Motion.reduced(context) &&
                  entrance.isAnimating)
                Positioned.fill(
                  child: InkTrace(
                    widget.personality!,
                    progress: entrance.value,
                  ),
                ),
            ],
          );
          final art = Transform.translate(
            offset: Offset(0, 12 * (1 - t)),
            child: Transform.rotate(
              angle: -.035 * (1 - t),
              child: Transform.scale(scale: .96 + .04 * t, child: ink),
            ),
          );
          return LivingInk(
            enabled: widget.enabled && widget.active,
            builder: (context, seconds) {
              // Three discrete stepped holds cycling at 3.0 Hz (333ms hold)
              // simulate authentic hand-drawn pen contour line boil without shaking the widget.
              final step = (seconds * 3).floor() % 3;
              final boilScale = seconds == 0 ? 1.0 : const [1.0, 1.008, 0.995][step];
              final boilAngle = seconds == 0 ? 0.0 : const [0.0, 0.003, -0.003][step];
              return Transform.rotate(
                angle: boilAngle,
                alignment: Alignment.center,
                child: Transform.scale(
                  scale: boilScale,
                  alignment: Alignment.center,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      art,
                      if (touched &&
                          widget.personality != null &&
                          reaction.isAnimating)
                        Positioned.fill(
                          child: IgnorePointer(
                            child: CustomPaint(
                              painter: _DoodleReply(
                                widget.personality!,
                                reaction.value,
                                Theme.of(context).colorScheme.onSurface,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    ),
  );
}

/// Touch-only discoveries: a pencil leaves a line, a favorite gets a small
/// constellation, and the About mark releases a little orange ribbon.
class _DoodleReply extends CustomPainter {
  final String kind;
  final double t;
  final Color ink;
  _DoodleReply(this.kind, this.t, this.ink);
  static final scribble = Path()
    ..moveTo(16, 75)
    ..quadraticBezierTo(29, 70, 40, 75)
    ..quadraticBezierTo(48, 79, 57, 73)
    ..quadraticBezierTo(63, 70, 70, 73);
  static final ribbon = Path()
    ..moveTo(49, 57)
    ..cubicTo(58, 70, 68, 55, 76, 71)
    ..quadraticBezierTo(81, 80, 86, 73);
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100, size.height / 100);
    final alpha = math.sin(t * math.pi);
    final pen = Paint()
      ..color = ink.withValues(alpha: alpha * .65)
      ..strokeWidth = .7
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    if (kind == 'screen-01-0') {
      canvas.drawPath(
        ribbon,
        pen..color = const Color(0xffeb603c).withValues(alpha: alpha),
      );
    } else if (kind == 'screen-20-1') {
      for (final x in [21.0, 78.0]) {
        canvas.drawLine(Offset(x, 22), Offset(x, 27), pen);
        canvas.drawLine(Offset(x - 2.5, 24.5), Offset(x + 2.5, 24.5), pen);
      }
    } else if (kind == 'screen-18-1') {
      canvas.drawPath(scribble, pen);
    }
  }

  @override
  bool shouldRepaint(_DoodleReply old) =>
      t != old.t || ink != old.ink || kind != old.kind;
}

class DrawnStoryArt extends StatelessWidget {
  final String asset;
  final double height;
  final bool active;
  const DrawnStoryArt(
    this.asset, {
    super.key,
    required this.height,
    this.active = true,
  });
  @override
  Widget build(BuildContext context) => GentleIllustration(
    active: active,
    personality: asset,
    child: SvgPicture.asset(
      'assets/studli/$asset.svg',
      height: height,
      excludeFromSemantics: true,
    ),
  );
}
