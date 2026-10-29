import 'dart:math';
import 'package:flutter/material.dart';
import '../../core/library_store.dart';
import '../../ui/design.dart';
import 'bill_roulette_page.dart';
import 'imposter_game_page.dart';
import 'scan_page.dart';

class ToolsPage extends StatelessWidget {
  const ToolsPage({super.key, required this.store, this.scrollController});
  final LibraryStore store;
  final ScrollController? scrollController;

  Widget _entry(
    BuildContext context,
    int index,
    String title,
    Widget page, {
    bool wide = false,
  }) {
    final colors = Theme.of(context).colorScheme;
    final titleWidget = Text(
      title,
      style: Theme.of(context).textTheme.titleLarge,
    );
    final mark = ExcludeSemantics(
      child: SizedBox.square(
        dimension: 96,
        child: CustomPaint(painter: _ToolMark(index, colors.onSurface)),
      ),
    );
    return PressScale(
      child: Material(
        color: colors.surfaceContainerHighest,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(26),
          side: BorderSide(color: colors.outline),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('tool-$index'),
          onTap: () => Navigator.of(
            context,
            rootNavigator: true,
          ).push(MaterialPageRoute<void>(builder: (_) => page)),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child:
                wide &&
                    (MediaQuery.sizeOf(context).width - 88).clamp(0.0, 660.0) >=
                        144 +
                            140 *
                                (MediaQuery.textScalerOf(context).scale(26) /
                                    26)
                ? Row(
                    children: [
                      mark,
                      const SizedBox(width: 20),
                      Expanded(child: titleWidget),
                      const SizedBox(width: 8),
                      const AppIcon(AppIcons.chevronRight, size: 20),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Align(alignment: Alignment.centerRight, child: mark),
                      const SizedBox(height: 24),
                      titleWidget,
                      const SizedBox(height: 16),
                      const AppIcon(AppIcons.chevronRight, size: 20),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListView(
    controller: scrollController,
    padding: EdgeInsets.only(bottom: listBottomPadding(context)),
    children: [
      const PageHeading('Tools'),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 700),
            child: LayoutBuilder(
              builder: (context, bounds) {
                final stack =
                    bounds.maxWidth < 300 ||
                    MediaQuery.textScalerOf(context).scale(16) > 22;
                final bill = _entry(
                  context,
                  0,
                  'Bill Roulette',
                  const BillRoulettePage(),
                  wide: stack,
                );
                final game = _entry(
                  context,
                  2,
                  'Imposter Game',
                  ImposterGamePage(store: store),
                  wide: stack,
                );
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _entry(
                      context,
                      1,
                      'Scan to PDF',
                      ScanPage(store: store),
                      wide: true,
                    ),
                    const SizedBox(height: 16),
                    if (stack) ...[
                      bill,
                      const SizedBox(height: 16),
                      game,
                    ] else
                      IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(child: bill),
                            const SizedBox(width: 16),
                            Expanded(child: game),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    ],
  );
}

/// Three quiet ink marks, drawn in the same small footprint as a book stamp.
class _ToolMark extends CustomPainter {
  const _ToolMark(this.kind, this.color);
  final int kind;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(size.shortestSide / 64);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final dot = Paint()..color = color;
    if (kind == 0) {
      canvas.drawCircle(Offset.zero, 23, stroke);
      canvas.drawPath(
        Path()
          ..moveTo(0, 0)
          ..arcTo(const Rect.fromLTWH(-23, -23, 46, 46), -pi / 2, pi / 3, false)
          ..close(),
        Paint()..color = accent,
      );
      for (var i = 0; i < 6; i++) {
        final angle = -pi / 2 + i * pi / 3;
        canvas.drawLine(
          Offset.zero,
          Offset(cos(angle) * 23, sin(angle) * 23),
          stroke,
        );
      }
      canvas.drawCircle(Offset.zero, 4, dot);
      canvas.drawPath(
        Path()
          ..moveTo(-4, -28)
          ..lineTo(4, -28)
          ..lineTo(0, -20)
          ..close(),
        dot,
      );
    } else if (kind == 1) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-17, -24, 36, 45),
          const Radius.circular(4),
        ),
        stroke,
      );
      canvas.drawLine(const Offset(-22, -16), const Offset(-22, 25), stroke);
      canvas.drawLine(const Offset(-22, 25), const Offset(11, 25), stroke);
      canvas.drawLine(const Offset(-9, -11), const Offset(10, -11), stroke);
      canvas.drawLine(const Offset(-9, -3), const Offset(10, -3), stroke);
      canvas.drawLine(
        const Offset(-9, 5),
        const Offset(3, 5),
        Paint()
          ..color = accent
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round,
      );
    } else {
      final mask = Path()
        ..moveTo(-24, -12)
        ..quadraticBezierTo(0, -4, 24, -12)
        ..lineTo(21, 7)
        ..quadraticBezierTo(12, 25, 0, 11)
        ..quadraticBezierTo(-12, 25, -21, 7)
        ..close();
      canvas.drawPath(mask, stroke);
      canvas.drawOval(const Rect.fromLTWH(-16, -2, 10, 7), dot);
      canvas.drawOval(
        const Rect.fromLTWH(6, -2, 10, 7),
        Paint()..color = accent,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ToolMark old) => old.kind != kind || old.color != color;
}
