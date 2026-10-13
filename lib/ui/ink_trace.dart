import 'dart:ui' show PathMetric;
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_parsing/path_parsing.dart';
import 'package:xml/xml.dart';

/// Original pen contours, parsed and measured once outside paint. No asset
/// conversion, raster texture, runtime path parsing, or animation dependency.
class InkTrace extends StatefulWidget {
  final String asset;
  final double progress;
  const InkTrace(this.asset, {super.key, required this.progress});
  @override
  State<InkTrace> createState() => _InkTraceState();
}

class _InkTraceState extends State<InkTrace> {
  static final cache = <String, Future<_InkDrawing>>{};
  _InkDrawing? drawing;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final result = await cache.putIfAbsent(
        widget.asset,
        () async => _InkDrawing.parse(
          await rootBundle.loadString('assets/studli/${widget.asset}.svg'),
        ),
      );
      if (mounted) setState(() => drawing = result);
    } catch (_) {
      /* The original SVG always remains visible as fallback. */
    }
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: drawing == null || widget.progress >= 1
        ? const SizedBox.shrink()
        : CustomPaint(painter: _TracePainter(drawing!, widget.progress)),
  );
}

class _InkDrawing {
  final Rect bounds;
  final List<_PenStroke> strokes;
  _InkDrawing(this.bounds, this.strokes);
  static _InkDrawing parse(String source) {
    final root = XmlDocument.parse(source).rootElement;
    final view = root
        .getAttribute('viewBox')!
        .split(RegExp(r'[ ,]+'))
        .map(double.parse)
        .toList();
    final strokes = <_PenStroke>[];
    void visit(XmlElement element, Matrix4 matrix, String? inheritedStroke) {
      if (element.name.local == 'defs') return;
      final transform = matrix.clone();
      final text = element.getAttribute('transform') ?? '';
      for (final match in RegExp(
        r'(translate|rotate|scale)\(([^)]+)\)',
      ).allMatches(text)) {
        final n = match[2]!
            .trim()
            .split(RegExp(r'[ ,]+'))
            .map(double.parse)
            .toList();
        switch (match[1]) {
          case 'translate':
            transform.translateByDouble(n[0], n.length > 1 ? n[1] : 0, 0, 1);
          case 'scale':
            transform.scaleByDouble(n[0], n.length > 1 ? n[1] : n[0], 1, 1);
          case 'rotate':
            final x = n.length > 1 ? n[1] : 0.0, y = n.length > 2 ? n[2] : 0.0;
            transform.translateByDouble(x, y, 0, 1);
            transform.rotateZ(n[0] * math.pi / 180);
            transform.translateByDouble(-x, -y, 0, 1);
        }
      }
      final stroke = element.getAttribute('stroke') ?? inheritedStroke;
      final d = element.getAttribute('d');
      if (element.name.local == 'path' &&
          d != null &&
          stroke != null &&
          stroke != 'none') {
        final proxy = _PenProxy();
        writeSvgPathDataToPath(d, proxy);
        final path = proxy.path.transform(transform.storage);
        final color = stroke.startsWith('#') && stroke.length == 7
            ? Color(int.parse(stroke.replaceFirst('#', 'ff'), radix: 16))
            : const Color(0xff191817);
        strokes.add(
          _PenStroke(
            path.computeMetrics().toList(),
            color,
            double.tryParse(element.getAttribute('stroke-width') ?? '2') ?? 2,
            double.tryParse(element.getAttribute('opacity') ?? '1') ?? 1,
          ),
        );
      }
      for (final child in element.childElements) {
        visit(child, transform, stroke);
      }
    }

    visit(root, Matrix4.identity(), null);
    return _InkDrawing(
      Rect.fromLTWH(view[0], view[1], view[2], view[3]),
      strokes,
    );
  }
}

class _PenStroke {
  final List<PathMetric> metrics;
  final Color color;
  final double width, opacity;
  _PenStroke(this.metrics, this.color, this.width, this.opacity);
}

class _PenProxy extends PathProxy {
  final path = Path();
  @override
  void moveTo(double x, double y) => path.moveTo(x, y);
  @override
  void lineTo(double x, double y) => path.lineTo(x, y);
  @override
  void cubicTo(
    double x1,
    double y1,
    double x2,
    double y2,
    double x3,
    double y3,
  ) => path.cubicTo(x1, y1, x2, y2, x3, y3);
  @override
  void close() => path.close();
}

class _TracePainter extends CustomPainter {
  final _InkDrawing drawing;
  final double progress;
  _TracePainter(this.drawing, this.progress);
  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(
      size.width / drawing.bounds.width,
      size.height / drawing.bounds.height,
    );
    canvas.translate(
      (size.width - drawing.bounds.width * scale) / 2,
      (size.height - drawing.bounds.height * scale) / 2,
    );
    canvas.scale(scale);
    canvas.translate(-drawing.bounds.left, -drawing.bounds.top);
    for (final stroke in drawing.strokes) {
      final path = Path();
      for (final metric in stroke.metrics) {
        path.addPath(
          metric.extractPath(0, metric.length * progress),
          Offset.zero,
        );
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = stroke.color.withValues(
            alpha: stroke.opacity * (1 - progress * .25),
          )
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke.width
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
  }

  @override
  bool shouldRepaint(_TracePainter old) =>
      progress != old.progress || drawing != old.drawing;
}
