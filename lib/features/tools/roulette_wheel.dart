import 'dart:math';
import 'package:flutter/material.dart';
import '../../ui/design.dart';

class RouletteWheel extends StatelessWidget {
  const RouletteWheel({
    super.key,
    required this.players,
    required this.textDirection,
  });
  final List<String> players;
  final TextDirection textDirection;
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Spinner with ${players.length} players: ${players.join(', ')}',
    image: true,
    child: ExcludeSemantics(
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _WheelPainter(
            players,
            textDirection,
            Theme.of(context).colorScheme.onSurface,
            Theme.of(context).colorScheme.surface,
          ),
        ),
      ),
    ),
  );
}

class _WheelPainter extends CustomPainter {
  const _WheelPainter(
    this.players,
    this.direction,
    this.outline,
    this.paperColor,
  );
  final List<String> players;
  final TextDirection direction;
  final Color outline, paperColor;
  static const colors = [
    Color(0xffef947e),
    Color(0xffb9d4cc),
    Color(0xffedcf8e),
    Color(0xffc4b6d7),
    Color(0xffa8cadb),
    Color(0xffe8b8b2),
  ];
  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero),
        radius = size.shortestSide / 2 - 14;
    final sweep = 2 * pi / players.length;
    final circle = Rect.fromCircle(center: center, radius: radius);
    for (final (i, name) in players.indexed) {
      final start = -pi / 2 + i * sweep;
      final path = Path()
        ..moveTo(center.dx, center.dy)
        ..arcTo(circle, start, sweep, false)
        ..close();
      canvas.drawPath(path, Paint()..color = colors[i % colors.length]);
      canvas.drawPath(
        path,
        Paint()
          ..color = paperColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(start + sweep / 2);
      final text = TextPainter(
        text: TextSpan(
          text: name,
          style: TextStyle(
            fontFamily: 'Satoshi',
            color: ink,
            fontSize: players.length > 12 ? 12 : 15,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: direction,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: max(10, radius - 46));
      canvas.translate(radius * .58, 0);
      // Wedge thickness bounds the label; full names remain in the editor and
      // accessible wheel summary, and the winning name is shown in full.
      text.paint(canvas, Offset(-text.width / 2, -text.height / 2));
      text.dispose();
      canvas.restore();
    }
    canvas.drawCircle(
      center,
      radius + 4,
      Paint()
        ..color = outline
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
    canvas.drawCircle(
      center,
      radius + 9,
      Paint()
        ..color = outline.withValues(alpha: .18)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_WheelPainter old) =>
      old.players != players ||
      old.outline != outline ||
      old.paperColor != paperColor ||
      old.direction != direction;
}
