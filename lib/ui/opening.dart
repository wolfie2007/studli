import 'dart:convert';
import 'dart:ui' show PathMetric;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_parsing/path_parsing.dart';
import 'design.dart';

/// A non-blocking brand trace for the Library header. Asset parsing is shared
/// with the legacy opening painter, but the header draws directly with path
/// metrics and never allocates an offscreen saveLayer.
class HeaderMonogram extends StatefulWidget {
  const HeaderMonogram({super.key});

  /// The single header instance's key. The cold launch reads it to aim the
  /// travelling mark at the real slot, so the handoff never guesses a position.
  static final GlobalKey headerKey = GlobalKey();

  /// 1 while the header owns the mark, 0 while the cold-launch handoff is
  /// still carrying it. A notifier is used because the header lives deep in
  /// the shell while the launch overlay is its sibling.
  static final ValueNotifier<double> reveal = ValueNotifier(1);

  @override
  State<HeaderMonogram> createState() => _HeaderMonogramState();
}

class _HeaderMonogramState extends State<HeaderMonogram>
    with SingleTickerProviderStateMixin {
  static bool _sessionRevealed = false;
  late final progress = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
    value: _sessionRevealed ? 1.0 : 0.0,
  );
  Map? data;

  @override
  void initState() {
    super.initState();
    _StudliOpeningState.logo.then((value) {
      if (!mounted) return;
      setState(() => data = value);
      if (_sessionRevealed || Motion.reduced(context)) {
        progress.value = 1.0;
        _sessionRevealed = true;
      } else {
        _sessionRevealed = true;
        progress.forward();
      }
    });
  }

  @override
  void dispose() {
    progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<double>(
    valueListenable: HeaderMonogram.reveal,
    builder: (context, reveal, child) => Opacity(
      opacity: reveal.clamp(0.0, 1.0),
      child: child,
    ),
    child: RepaintBoundary(
      child: SizedBox.square(
        dimension: 44,
        child: data == null
            ? const SizedBox.shrink()
            : CustomPaint(painter: _HeaderLogoPainter(data!, progress)),
      ),
    ),
  );
}

/// The complete Studli mark (book and ribbon) at any size. The header keeps
/// its own animated monogram; this is the intact mark the cold launch carries
/// into that slot.
class StudliMark extends StatefulWidget {
  final double size;
  const StudliMark({super.key, this.size = 160});

  /// Loads and caches the shared vector path data. Safe to call before
  /// `runApp` so the first painted frame already has the mark.
  static Future<Map> load() => _StudliOpeningState.logo;

  @override
  State<StudliMark> createState() => _StudliMarkState();
}

class _StudliMarkState extends State<StudliMark> {
  Map? data;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final value = await StudliMark.load();
      if (!mounted) return;
      setState(() => data = value);
    } catch (_) {
      // The wordmark still carries the brand if the vector is unavailable.
    }
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: SizedBox.square(
      dimension: widget.size,
      child: data == null
          ? null
          : CustomPaint(painter: _LogoPainter(data!, 1950)),
    ),
  );
}

class _HeaderLogoPainter extends CustomPainter {
  final Map data;
  final Animation<double> progress;
  _HeaderLogoPainter(this.data, this.progress) : super(repaint: progress);

  @override
  void paint(Canvas canvas, Size size) {
    final logo = _LogoPainter(data, 0);
    canvas.scale(size.width / 160, size.height / 160);
    logo.draw(canvas, data['logo-book'] as List);

    final t = Curves.easeOutCubic.transform(progress.value);
    if (t > 0) {
      if (t >= 1.0) {
        logo.draw(canvas, data['logo-ribbon'] as List);
      } else {
        final mask = logo.parse(data['mask'] as String);
        final partialMask = logo.partial(mask, t);
        final metrics = partialMask.computeMetrics().toList();
        if (metrics.isNotEmpty) {
          final tangent = metrics.last.getTangentForOffset(metrics.last.length);
          if (tangent != null) {
            canvas.save();
            canvas.clipRect(Rect.fromLTWH(0, 0, 160, tangent.position.dy + 20));
            logo.draw(canvas, data['logo-ribbon'] as List);
            canvas.restore();
          }
        }
      }
    }
  }

  @override
  bool shouldRepaint(_HeaderLogoPainter oldDelegate) =>
      oldDelegate.data != data;
}

class StudliOpening extends StatefulWidget {
  final VoidCallback onComplete;
  final bool reduced;
  const StudliOpening({
    super.key,
    required this.onComplete,
    this.reduced = false,
  });
  @override
  State<StudliOpening> createState() => _StudliOpeningState();
}

class _StudliOpeningState extends State<StudliOpening>
    with SingleTickerProviderStateMixin {
  late final animation = AnimationController(
    vsync: this,
    duration: Motion.opening,
  );
  Map? paths;
  bool started = false, ready = false, completed = false;
  static final logo = rootBundle
      .loadString('assets/studli/logo-paths.json')
      .then((source) => jsonDecode(source) as Map);
  @override
  void initState() {
    super.initState();
    load();
    animation.addStatusListener((s) {
      if (s == AnimationStatus.completed) complete();
    });
  }

  Future<void> load() async {
    try {
      final data = await logo;
      if (!mounted) return;
      final prepared = _LogoPainter(data, 0);
      for (final raw in [
        ...data['logo-book'] as List,
        ...data['logo-ribbon'] as List,
      ]) {
        final path = prepared.parse((raw as Map)['d'] as String);
        _LogoPainter.metrics.putIfAbsent(
          path,
          () => path.computeMetrics().toList(),
        );
      }
      final mask = prepared.parse(data['mask'] as String);
      _LogoPainter.metrics.putIfAbsent(
        mask,
        () => mask.computeMetrics().toList(),
      );
      setState(() {
        paths = data;
        ready = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => ready = true);
    }
    start();
  }

  void complete() {
    if (!mounted || completed) return;
    completed = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onComplete();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (started && Motion.reduced(context)) animation.value = 1;
    start();
  }

  void start() {
    if (started || !ready) return;
    started = true;
    if (Motion.reduced(context) || widget.reduced) {
      animation.value = 1;
    } else {
      animation.forward();
    }
  }

  @override
  void didUpdateWidget(StudliOpening oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.reduced && !completed) animation.value = 1;
  }

  @override
  void dispose() {
    animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Theme.of(context).colorScheme.surface,
    body: SafeArea(
      child: Center(
        child: AnimatedBuilder(
          animation: animation,
          builder: (context, _) {
            // Keep the original choreography normalized to elapsed time.
            final ms = animation.value * 1950;
            double reveal(double start, double end) =>
                ((ms - start) / (end - start)).clamp(0, 1);
            return Semantics(
              label: 'Studli. Your study shelf. Offline.',
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (paths != null)
                    SizedBox(
                      width: 180,
                      height: 180,
                      child: RepaintBoundary(
                        child: Transform.translate(
                          offset: Offset(0, -3 * reveal(1740, 1950)),
                          child: Transform.scale(
                            scale: 1 - .015 * reveal(1740, 1950),
                            child: CustomPaint(
                              painter: _LogoPainter(paths!, ms),
                            ),
                          ),
                        ),
                      ),
                    ),
                  Opacity(
                    opacity: reveal(1180, 1680),
                    child: Transform.translate(
                      offset: Offset(0, 5 * (1 - reveal(1180, 1680))),
                      child: Text(
                        'studli',
                        style: TextStyle(
                          fontFamily: 'Cabinet Grotesk',
                          fontSize: 49,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -1.2,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Opacity(
                    opacity: reveal(1550, 1950),
                    child: Text(
                      'Your study shelf. Offline.',
                      style: TextStyle(
                        fontSize: 14,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    ),
  );
}

class _Proxy extends PathProxy {
  final Path path = Path();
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

class _LogoPainter extends CustomPainter {
  final Map data;
  final double ms;
  _LogoPainter(this.data, this.ms);
  static final cache = <String, Path>{};
  static final metrics = <Path, List<PathMetric>>{};
  Path parse(String d) => cache.putIfAbsent(d, () {
    final proxy = _Proxy();
    writeSvgPathDataToPath(d, proxy);
    return proxy.path;
  });
  Color? color(String? c) {
    if (c == null || c == 'none') return null;
    if (c == 'white') return paper;
    return Color(int.parse(c.replaceFirst('#', 'ff'), radix: 16));
  }

  Path partial(Path p, double fraction) {
    final result = Path();
    for (final m in metrics.putIfAbsent(p, () => p.computeMetrics().toList())) {
      result.addPath(m.extractPath(0, m.length * fraction), Offset.zero);
    }
    return result;
  }

  void draw(
    Canvas c,
    List paths, {
    double opacity = 1,
    bool outlines = false,
    double fraction = 1,
  }) {
    for (final raw in paths) {
      final a = raw as Map;
      final path = parse(a['d'] as String);
      final fill = color(a['fill'] as String?);
      final stroke = color(a['stroke'] as String?);
      if (fill != null && !outlines) {
        c.drawPath(path, Paint()..color = fill.withValues(alpha: opacity));
      }
      if (stroke != null) {
        c.drawPath(
          outlines ? partial(path, fraction) : path,
          Paint()
            ..color = stroke.withValues(
              alpha:
                  opacity *
                  (double.tryParse(a['opacity'] as String? ?? '1') ?? 1),
            )
            ..style = PaintingStyle.stroke
            ..strokeWidth =
                double.tryParse(a['stroke-width'] as String? ?? '1') ?? 1
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
      }
    }
  }

  @override
  void paint(Canvas c, Size size) {
    c.scale(size.width / 160, size.height / 160);
    draw(c, data['logo-book'] as List, opacity: ((ms - 180) / 440).clamp(0, 1));
    if (ms < 620) {
      draw(
        c,
        data['logo-book'] as List,
        outlines: true,
        fraction: (ms / 460).clamp(0, 1),
        opacity: 1 - (ms / 620).clamp(0, 1),
      );
    }
    final fraction = ((ms - 380) / 1140).clamp(0.0, 1.0);
    if (fraction <= 0) return;
    if (fraction >= 1) {
      draw(c, data['logo-ribbon'] as List);
      return;
    }
    c.drawPath(
      partial(parse(data['mask'] as String), fraction),
      Paint()
        ..color = const Color(0xffeb603c)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 11
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_LogoPainter old) => ms != old.ms || data != old.data;
}
