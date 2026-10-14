import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'glass_quality.dart';

/// The "material" of every glass capsule in Studli.
///
/// Layers, bottom to top:
///   1. outer soft shadow (clipped so it never shows through the glass)
///   2. fill  (solid on [GlassTier.minimal], translucent + blur above that)
///   3. 1px lit rim (bright top-left, faint bottom-right)
///   4. your [child]  (NOT clipped, so things inside may swell past the edge)
///
/// Reuse it for chips, toasts, segmented controls, mini-players, etc. It reads
/// [GlassQuality] itself, so low-end phones automatically get the cheap version.
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    this.child,
    this.color = const Color(0xFF0E0F12),
    this.glassAlpha = 0.74,
    this.blurSigma = 14,
    this.borderRadius = const BorderRadius.all(Radius.circular(999)),
    this.padding = EdgeInsets.zero,
  });

  final Widget? child;
  final Color color;

  /// Opacity of [color] when blur is available (standard / full tiers).
  final double glassAlpha;
  final double blurSigma;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: GlassQuality.instance,
      builder: (context, _) {
        final tier = GlassQuality.instance.tier;
        final glassy = tier != GlassTier.minimal;

        final fill = DecoratedBox(
          decoration: BoxDecoration(
            color: glassy ? color.withValues(alpha: glassAlpha) : color,
            borderRadius: borderRadius,
          ),
        );

        Widget body = fill;
        if (glassy) {
          body = ClipRRect(
            borderRadius: borderRadius,
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
              child: fill,
            ),
          );
        }

        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(painter: _ShadowPainter(borderRadius, tier)),
              ),
            ),
            Positioned.fill(child: body),
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(painter: _RimPainter(borderRadius)),
              ),
            ),
            Padding(padding: padding, child: child),
          ],
        );
      },
    );
  }
}

class _ShadowPainter extends CustomPainter {
  const _ShadowPainter(this.radius, this.tier);

  final BorderRadius radius;
  final GlassTier tier;

  @override
  void paint(Canvas canvas, Size size) {
    final rr = radius.toRRect(Offset.zero & size);
    final shape = Path()..addRRect(rr);

    // Draw the shadow only OUTSIDE the capsule so it can't darken the glass.
    final outside = Path.combine(
      PathOperation.difference,
      Path()..addRect((Offset.zero & size).inflate(80)),
      shape,
    );
    canvas.save();
    canvas.clipPath(outside);
    canvas.drawShadow(
      shape.shift(const Offset(0, 4)),
      const Color(0xFF000000),
      tier == GlassTier.minimal ? 5 : 11,
      true,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ShadowPainter old) =>
      old.radius != radius || old.tier != tier;
}

class _RimPainter extends CustomPainter {
  const _RimPainter(this.radius);

  final BorderRadius radius;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rr = radius.toRRect(rect);

    final outer = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..shader = ui.Gradient.linear(
        rect.topLeft,
        rect.bottomRight,
        [
          const Color(0xFFFFFFFF).withValues(alpha: 0.26),
          const Color(0xFFFFFFFF).withValues(alpha: 0.05),
          const Color(0xFFFFFFFF).withValues(alpha: 0.12),
        ],
        const [0.0, 0.6, 1.0],
      );
    canvas.drawRRect(rr.deflate(0.5), outer);

    final inner = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..shader = ui.Gradient.linear(
        rect.topCenter,
        rect.bottomCenter,
        [
          const Color(0xFFFFFFFF).withValues(alpha: 0.10),
          const Color(0x00FFFFFF),
        ],
        const [0.0, 0.5],
      );
    canvas.drawRRect(rr.deflate(1.6), inner);
  }

  @override
  bool shouldRepaint(_RimPainter old) => old.radius != radius;
}
