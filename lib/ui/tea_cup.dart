import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'motion.dart';

const _designSize = Size(300, 260);
const _coral = Color(0xffe5472b);

class TeaCup extends StatefulWidget {
  const TeaCup({super.key});

  @override
  State<TeaCup> createState() => _TeaCupState();
}

enum _Reaction { hello, sip, cheers, wired }

class _TeaModel extends ChangeNotifier {
  double frameMs = 0;
  double steamTime = 3000;
  double boost = 0;
  _Reaction? reaction;
  double reactionStart = 0;
  double rippleStart = -10000;
  double heartStart = -10000;
  double burstStart = -10000;
  bool reduced = false;

  void notify() => notifyListeners();
}

class _TeaCupState extends State<TeaCup>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _clock;
  final _model = _TeaModel();
  final _tapTimes = <double>[];
  int _tapIndex = 0;
  double _lastMs = 0;
  bool _foreground = true;
  bool _canAnimate = false;
  bool _visibilityPending = false;
  ScrollPosition? _scrollPosition;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _TeaGeometry.variants;
    _clock = AnimationController(vsync: this, duration: const Duration(days: 1))
      ..addListener(_tick);
    final state = WidgetsBinding.instance.lifecycleState;
    _foreground = state == null || state == AppLifecycleState.resumed;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (!_foreground) {
      if (_clock.isAnimating) _clock.stop();
    } else {
      _checkRenderVisibility();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _checkVisibility();
  }

  void _checkVisibility() {
    if (!mounted) return;
    final reduced = Motion.reduced(context) || MotionScope.liteOf(context);
    final tickerEnabled = TickerMode.valuesOf(context).enabled;
    final isCurrent = ModalRoute.isCurrentOf(context) ?? true;
    final scroll = Scrollable.maybeOf(context)?.position;
    if (_scrollPosition != scroll) {
      _scrollPosition?.removeListener(_onScroll);
      _scrollPosition = scroll;
      _scrollPosition?.addListener(_onScroll);
    }
    _model.reduced = reduced;
    _canAnimate = !reduced && tickerEnabled && isCurrent;
    if (!_canAnimate || !_foreground) {
      if (_clock.isAnimating) _clock.stop();
      _model.notify();
    } else {
      _checkRenderVisibility();
    }
  }

  void _onScroll() {
    _checkRenderVisibility();
  }

  void _checkRenderVisibility() {
    if (!_foreground || !_canAnimate || _visibilityPending) return;
    _visibilityPending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _visibilityPending = false;
      if (!mounted || !_foreground || !_canAnimate) return;
      final box = context.findRenderObject();
      if (box is RenderBox && box.hasSize) {
        final screen = Offset.zero & MediaQuery.sizeOf(context);
        final visible = screen.overlaps(
          box.localToGlobal(Offset.zero) & box.size,
        );
        if (!visible && _clock.isAnimating) {
          _clock.stop();
        } else if (visible && !_clock.isAnimating) {
          _lastMs = 0;
          _clock.repeat();
        }
      }
    });
  }

  void _tick() {
    final elapsed = (_clock.lastElapsedDuration?.inMicroseconds ?? 0) / 1000;
    final dt = (elapsed - _lastMs).clamp(0.0, 50.0);
    _lastMs = elapsed;
    // A restarted ticker begins at zero. Keep reactions on the visible clock.
    final now = _model.frameMs + dt;
    final wired =
        _model.reaction == _Reaction.wired && now - _model.reactionStart < 2400;
    _model.boost = wired ? 1.3 : _model.boost * math.pow(.5, dt / 600);
    _model.steamTime += dt * (1 + 3 * _model.boost);
    _model.frameMs = now;
    _model.notify();
  }

  void _tap() {
    if (_model.reduced) return;
    final now = _model.frameMs;
    _tapTimes
      ..removeWhere((time) => now - time >= 2400)
      ..add(now);
    _model.boost = 1;
    _model.rippleStart = now;
    if (_tapTimes.length >= 5) {
      _tapTimes.clear();
      _model.reaction = _Reaction.wired;
    } else {
      _model.reaction = _Reaction.values[_tapIndex++ % 3];
      if (_model.reaction == _Reaction.hello) _model.heartStart = now;
      if (_model.reaction == _Reaction.cheers) _model.burstStart = now;
    }
    _model.reactionStart = now;
    _model.frameMs = now;
    _model.notify();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scrollPosition?.removeListener(_onScroll);
    _clock
      ..removeListener(_tick)
      ..dispose();
    _model.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: 'Animated tea cup. Tap for a tea break.',
      button: true,
      onTap: _tap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _tap,
        child: Stack(
          children: [
            RepaintBoundary(
              child: CustomPaint(
                size: _designSize,
                painter: _TeaEffectsPainter(
                  model: _model,
                  ink: scheme.onSurface,
                ),
              ),
            ),
            RepaintBoundary(
              child: CustomPaint(
                size: _designSize,
                painter: _TeaCupPainter(
                  model: _model,
                  ink: scheme.onSurface,
                  card: scheme.surface,
                  neutral: scheme.outline,
                  inner: Theme.of(context).brightness == Brightness.dark
                      ? const Color(0xff0f0f0e)
                      : const Color(0xffe3e1db),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

void _applyDesignScale(Canvas canvas, Size size) {
  final scale = math.min(size.width / 300, size.height / 260);
  canvas
    ..translate((size.width - 300 * scale) / 2, (size.height - 260 * scale) / 2)
    ..scale(scale);
}

double _ease(double x) => 1 - math.pow(1 - x, 3).toDouble();

/// Steam, heart and burst. Drawn under the cup in its own layer so the
/// steam loop never forces the cup artwork to re-rasterize along with it.
class _TeaEffectsPainter extends CustomPainter {
  _TeaEffectsPainter({required this.model, required this.ink})
    : super(repaint: model);

  final _TeaModel model;
  final Color ink;

  double get frameMs => model.reduced ? 0 : model.frameMs;
  double get steamTime => model.reduced ? 3000 : model.steamTime;
  double get boost => model.reduced ? 0 : model.boost;
  double get heartStart => model.reduced ? -10000 : model.heartStart;
  double get burstStart => model.reduced ? -10000 : model.burstStart;

  @override
  void paint(Canvas canvas, Size size) {
    _applyDesignScale(canvas, size);
    _paintSteam(canvas);
    _paintHeart(canvas);
    _paintBurst(canvas);
  }

  void _paintSteam(Canvas canvas) {
    const wisps = [
      (x: 128.0, h: 96.0, a: 9.0, w: 4.4, per: 5200.0, ph: 0.0),
      (x: 153.0, h: 110.0, a: 11.0, w: 5.0, per: 6300.0, ph: .37),
      (x: 177.0, h: 92.0, a: 8.0, w: 4.0, per: 5700.0, ph: .7),
    ];
    for (final wisp in wisps) {
      final u = ((steamTime / wisp.per) + wisp.ph) % 1;
      final head = u * 1.3;
      final s0 = math.max(0.0, head - .6);
      final s1 = math.min(1.0, head);
      if (s1 - s0 < .03) continue;
      final points = <Offset>[];
      for (var k = 0; k < 26; k++) {
        final s = s0 + (s1 - s0) * k / 25;
        points.add(
          Offset(
            wisp.x +
                wisp.a *
                    (1 + boost * .8) *
                    (.25 + s) *
                    math.sin(5 * s - steamTime * .0011 + wisp.ph * 6),
            106 - s * wisp.h,
          ),
        );
      }
      canvas.drawPath(
        _TeaGeometry.ribbon(
          points,
          (i, n) =>
              wisp.w *
              (1 + boost * .4) *
              math.pow(math.sin(math.pi * (i + .5) / n), .8),
          0,
          0,
        ),
        Paint()..color = ink.withValues(alpha: math.sin(math.pi * u) * .9),
      );
    }
  }

  void _paintHeart(Canvas canvas) {
    final elapsed = (frameMs - heartStart) / 2800;
    if (elapsed < 0 || elapsed >= 1) return;
    final progress = _ease(math.min(1, elapsed / .32));
    final points = <Offset>[];
    for (var k = 0; k <= 34; k++) {
      final t = math.pi + progress * k / 34 * 2 * math.pi;
      final x = 16 * math.pow(math.sin(t), 3);
      final y =
          -(13 * math.cos(t) -
              5 * math.cos(2 * t) -
              2 * math.cos(3 * t) -
              math.cos(4 * t));
      points.add(Offset(150 + x * 1.45, 66 - elapsed * 34 + y * 1.45));
    }
    canvas.drawPath(
      _TeaGeometry.ribbon(
        points,
        (i, n) => 4 * _TeaGeometry.taper(i / (n - 1)),
        3,
        .5,
      ),
      Paint()
        ..color = _coral.withValues(
          alpha: elapsed > .75 ? 1 - (elapsed - .75) / .25 : 1,
        ),
    );
  }

  void _paintBurst(Canvas canvas) {
    final q = (frameMs - burstStart) / 750;
    if (q < 0 || q >= 1) return;
    for (var i = 0; i < 9; i++) {
      final angle = (-165 + i * 18.75) * math.pi / 180;
      final r0 = 94 + (i % 2) * 4;
      final r1 = r0 + 16;
      final head = _ease(math.min(1, q / .55));
      final tail = math.max(0.0, (q - .3) / .7);
      final ra = r0 + (r1 - r0) * tail;
      final rb = r0 + (r1 - r0) * head + 6 * q;
      canvas.drawPath(
        _TeaGeometry.ribbon(
          [
            Offset(150 + math.cos(angle) * ra, 160 + math.sin(angle) * ra),
            Offset(150 + math.cos(angle) * rb, 160 + math.sin(angle) * rb),
          ],
          (_, _) => 3.6 * (1 - q * .5),
          1,
          0,
        ),
        Paint()..color = _coral,
      );
    }
  }

  @override
  bool shouldRepaint(_TeaEffectsPainter old) =>
      model != old.model || ink != old.ink;
}

class _TeaCupPainter extends CustomPainter {
  _TeaCupPainter({
    required this.model,
    required this.ink,
    required this.card,
    required this.neutral,
    required this.inner,
  }) : super(repaint: model);

  final _TeaModel model;
  final Color ink, card, neutral, inner;

  double get frameMs => model.reduced ? 0 : model.frameMs;
  _Reaction? get reaction => model.reduced ? null : model.reaction;
  double get reactionStart => model.reactionStart;
  double get rippleStart => model.reduced ? -10000 : model.rippleStart;

  static final _body = Path()
    ..moveTo(92, 124)
    ..cubicTo(90, 160, 96, 200, 114, 223)
    ..cubicTo(130, 233, 170, 233, 186, 223)
    ..cubicTo(204, 200, 210, 160, 208, 124)
    ..close();
  static final _handle = Path()
    ..moveTo(207, 140)
    ..cubicTo(230, 128, 248, 150, 242, 176)
    ..cubicTo(238, 192, 222, 200, 196, 198)
    ..lineTo(204, 186)
    ..cubicTo(220, 184, 230, 172, 228, 162)
    ..cubicTo(226, 152, 216, 150, 207, 153)
    ..close();
  static final _innerRect = Rect.fromCenter(
    center: const Offset(150, 124),
    width: 110,
    height: 19,
  );

  @override
  void paint(Canvas canvas, Size size) {
    _applyDesignScale(canvas, size);
    canvas.save();
    _transformCup(canvas);
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(150, 239), width: 124, height: 11),
      Paint()..color = ink.withValues(alpha: .1),
    );
    canvas.save();
    canvas.translate(5, 4);
    canvas
      ..drawPath(_body, Paint()..color = neutral)
      ..drawPath(_handle, Paint()..color = neutral);
    canvas.restore();
    canvas
      ..drawPath(_body, Paint()..color = card)
      ..drawPath(_handle, Paint()..color = card)
      ..drawOval(_innerRect, Paint()..color = inner);
    canvas.save();
    canvas.clipPath(Path()..addOval(_innerRect));
    final sipT = reaction == _Reaction.sip
        ? ((frameMs - reactionStart) / 5200).clamp(0.0, 1.0)
        : 0.0;
    final teaDrop = reaction == _Reaction.sip ? _teaDrop.transform(sipT) : 0.0;
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(150, 126.5 + teaDrop),
        width: 104,
        height: 17.2,
      ),
      Paint()..color = _coral,
    );
    _paintRipple(canvas);
    final drift = math.sin(frameMs / 1700) * 7;
    canvas.drawPath(
      _TeaGeometry.ribbon(
        [
          Offset(124 + drift, 126),
          Offset(134 + drift, 124.2),
          Offset(148 + drift, 123.6),
        ],
        (i, n) => 2.6 * _TeaGeometry.taper(i / (n - 1)),
        0,
        0,
      ),
      Paint()..color = card.withValues(alpha: .8),
    );
    canvas.restore();
    final strokes = _TeaGeometry.variants[(frameMs / 125).floor() % 3];
    for (final s in strokes.where((s) => s.layer == _Layer.main)) {
      canvas.drawPath(s.path, Paint()..color = _color(s.kind));
    }
    _paintFaces(canvas, strokes);
    canvas.restore();
  }

  Color _color(_InkKind kind) => switch (kind) {
    _InkKind.ink => ink,
    _InkKind.soft => ink.withValues(alpha: .38),
    _InkKind.highlight => card.withValues(alpha: .8),
  };

  void _paintFaces(Canvas canvas, List<_RenderedStroke> strokes) {
    final elapsed = frameMs - reactionStart;
    final duration = switch (reaction) {
      _Reaction.hello => 2600.0,
      _Reaction.sip => 2000.0,
      _Reaction.cheers => 1800.0,
      _ => 0.0,
    };
    final happy = reaction == _Reaction.wired ? 0.0 : _fade(elapsed, duration);
    final wide = reaction == _Reaction.wired ? _fade(elapsed, 2400) : 0.0;
    if (happy > 0) {
      for (final s in strokes.where((s) => s.layer == _Layer.happy)) {
        canvas.drawPath(
          s.path,
          Paint()..color = _color(s.kind).withValues(alpha: happy),
        );
      }
      final blush = Paint()..color = _coral.withValues(alpha: .5 * happy);
      canvas
        ..drawOval(
          Rect.fromCenter(center: const Offset(116, 188), width: 14, height: 8),
          blush,
        )
        ..drawOval(
          Rect.fromCenter(center: const Offset(184, 188), width: 14, height: 8),
          blush,
        );
    }
    if (wide > 0) {
      for (final s in strokes.where((s) => s.layer == _Layer.wide)) {
        canvas.drawPath(
          s.path,
          Paint()..color = _color(s.kind).withValues(alpha: wide),
        );
      }
      final tick = (elapsed / 60).floorToDouble();
      final dx = math.sin(tick * 1.7) * 2.2;
      final dy = math.cos(tick * 1.3) * 2;
      final pupil = Paint()..color = ink.withValues(alpha: wide);
      canvas
        ..drawCircle(Offset(130 + dx, 172 + dy), 3, pupil)
        ..drawCircle(Offset(170 + dx, 172 + dy), 3, pupil);
    }
  }

  void _paintRipple(Canvas canvas) {
    final raw = (frameMs - rippleStart) / 900;
    if (raw <= 0 || raw >= 1) return;
    final t = Curves.easeOut.transform(raw);
    canvas.drawOval(
      Rect.fromCenter(
        center: const Offset(150, 127),
        width: 44 * (.4 + 2 * t),
        height: 7.2 * (.4 + 2 * t),
      ),
      Paint()
        ..color = card.withValues(alpha: .9 * (1 - t))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  void _transformCup(Canvas canvas) {
    final elapsed = frameMs - reactionStart;
    var x = 0.0, y = 0.0, angle = 0.0, sx = 1.0, sy = 1.0;
    if (reaction == _Reaction.hello || reaction == _Reaction.cheers) {
      final t = (elapsed / 760).clamp(0.0, 1.0);
      final hop = reaction == _Reaction.hello ? _hello : _cheers;
      y = hop.y.transform(t);
      angle = hop.angle.transform(t) * math.pi / 180;
      sx = hop.sx.transform(t);
      sy = hop.sy.transform(t);
    } else if (reaction == _Reaction.sip) {
      final t = (elapsed / 2100).clamp(0.0, 1.0);
      y = _sipY.transform(t);
      angle = _sipAngle.transform(t) * math.pi / 180;
    } else if (reaction == _Reaction.wired && elapsed >= 0 && elapsed < 2340) {
      final cycle = (elapsed / 65).floor();
      final p = (elapsed % 65) / 65;
      final v = cycle.isEven ? -1 + p * 2 : 1 - p * 2;
      x = v * 2;
      y = -(v + 1) / 2;
      angle = v * 1.6 * math.pi / 180;
    }
    canvas
      ..translate(150, 233)
      ..translate(x, y)
      ..rotate(angle)
      ..scale(sx, sy)
      ..translate(-150, -233);
  }

  static double _fade(double elapsed, double duration) {
    if (elapsed < 0 || elapsed >= duration) return 0;
    return math.min(1.0, math.min(elapsed / 120, (duration - elapsed) / 120));
  }

  static final _hello = _HopTweens(18, -3);
  static final _cheers = _HopTweens(26, 5);
  static final _sipY = _sequence(
    [0, 0, -3, -3, 0, 0],
    [.12, .28, .28, .20, .12],
  );
  static final _sipAngle = _sequence(
    [0, 3, -15, -15, 2, 0],
    [.12, .28, .28, .20, .12],
  );
  static final _teaDrop = _sequence([0, 5, 5, 0], [.3, .55, .15]);

  @override
  bool shouldRepaint(_TeaCupPainter old) =>
      model != old.model ||
      ink != old.ink ||
      card != old.card ||
      neutral != old.neutral ||
      inner != old.inner;
}

class _HopTweens {
  _HopTweens(double height, double spin)
    : y = _sequence([0, 0, -height, 0, 0, 0], [.16, .30, .22, .16, .16]),
      angle = _sequence([0, 0, spin, 0, 0, 0], [.16, .30, .22, .16, .16]),
      sx = _sequence([1, 1.09, .95, 1.11, .97, 1], [.16, .30, .22, .16, .16]),
      sy = _sequence([1, .86, 1.1, .87, 1.04, 1], [.16, .30, .22, .16, .16]);
  final Animatable<double> y, angle, sx, sy;
}

Animatable<double> _sequence(List<double> values, List<double> weights) =>
    TweenSequence<double>([
      for (var i = 0; i < weights.length; i++)
        TweenSequenceItem(
          tween: Tween(begin: values[i], end: values[i + 1]).chain(
            CurveTween(
              curve: switch (i) {
                0 => Curves.easeOut,
                1 => const Cubic(.2, .7, .3, 1),
                2 => Curves.easeIn,
                3 => Curves.easeOut,
                _ => Curves.linear,
              },
            ),
          ),
          weight: weights[i] * 100,
        ),
    ]);

enum _Layer { main, happy, wide }

enum _InkKind { ink, soft, highlight }

class _RenderedStroke {
  const _RenderedStroke(this.path, this.kind, this.layer);
  final Path path;
  final _InkKind kind;
  final _Layer layer;
}

class _StrokeSpec {
  const _StrokeSpec(
    this.points,
    this.width,
    this.kind,
    this.layer,
    this.jitter,
    this.seed,
  );
  final List<Offset> points;
  final double width, jitter, seed;
  final _InkKind kind;
  final _Layer layer;
}

class _TeaGeometry {
  static final List<List<_RenderedStroke>> variants = _buildVariants();

  static double noise(double x, double seed) =>
      math.sin(x * 1.3 + seed) * .5 +
      math.sin(x * 2.9 + seed * 1.7 + 1.3) * .3 +
      math.sin(x * 5.3 + seed * 2.3 + .7) * .2;

  static List<Offset> cr(List<Offset> points, int per) {
    final result = <Offset>[];
    for (var i = 0; i < points.length - 1; i++) {
      final a = points[math.max(i - 1, 0)];
      final b = points[i];
      final c = points[i + 1];
      final d = points[math.min(i + 2, points.length - 1)];
      for (var k = 0; k < per; k++) {
        final t = k / per, t2 = t * t, t3 = t2 * t;
        result.add(
          Offset(
            .5 *
                (2 * b.dx +
                    (-a.dx + c.dx) * t +
                    (2 * a.dx - 5 * b.dx + 4 * c.dx - d.dx) * t2 +
                    (-a.dx + 3 * b.dx - 3 * c.dx + d.dx) * t3),
            .5 *
                (2 * b.dy +
                    (-a.dy + c.dy) * t +
                    (2 * a.dy - 5 * b.dy + 4 * c.dy - d.dy) * t2 +
                    (-a.dy + 3 * b.dy - 3 * c.dy + d.dy) * t3),
          ),
        );
      }
    }
    return result..add(points.last);
  }

  static Path ribbon(
    List<Offset> points,
    double Function(int index, int count) width,
    double seed,
    double jitter,
  ) {
    final left = <Offset>[], right = <Offset>[];
    for (var i = 0; i < points.length; i++) {
      final p = points[i];
      final a = points[math.max(i - 1, 0)];
      final b = points[math.min(i + 1, points.length - 1)];
      final dx = b.dx - a.dx, dy = b.dy - a.dy;
      final length = math.sqrt(dx * dx + dy * dy);
      final nx = length == 0 ? 0.0 : -dy / length;
      final ny = length == 0 ? 0.0 : dx / length;
      final j = jitter == 0 ? 0.0 : noise(i * .5, seed) * jitter;
      final w =
          width(i, points.length) /
          2 *
          (jitter == 0 ? 1 : .8 + .3 * noise(i * .37, seed + 9));
      final x = p.dx + nx * j, y = p.dy + ny * j;
      left.add(Offset(_tenth(x + nx * w), _tenth(y + ny * w)));
      right.add(Offset(_tenth(x - nx * w), _tenth(y - ny * w)));
    }
    final path = Path()..moveTo(left.first.dx, left.first.dy);
    for (final point in left.skip(1)) {
      path.lineTo(point.dx, point.dy);
    }
    for (final point in right.reversed) {
      path.lineTo(point.dx, point.dy);
    }
    return path..close();
  }

  static double taper(double t) =>
      .3 + .7 * math.pow(math.sin(math.pi * t), .6);

  static List<Offset> ell(
    double cx,
    double cy,
    double rx,
    double ry,
    double a0,
    double a1,
    int count,
  ) => [
    for (var i = 0; i <= count; i++)
      Offset(
        cx + rx * math.cos((a0 + (a1 - a0) * i / count) * math.pi / 180),
        cy + ry * math.sin((a0 + (a1 - a0) * i / count) * math.pi / 180),
      ),
  ];

  static List<List<_RenderedStroke>> _buildVariants() {
    final specs = <_StrokeSpec>[];
    var id = 0;
    void stroke(
      List<Offset> points,
      double width,
      _Layer layer, {
      _InkKind kind = _InkKind.ink,
      double jitter = 1,
      bool sketch = false,
    }) {
      specs.add(
        _StrokeSpec(cr(points, 6), width, kind, layer, jitter, id++ * 7.7),
      );
      if (sketch) {
        specs.add(
          _StrokeSpec(
            cr(points.map((p) => p + const Offset(1.7, 1.2)).toList(), 6),
            width * .38,
            _InkKind.soft,
            layer,
            1.8,
            id++ * 7.7,
          ),
        );
      }
    }

    stroke(
      const [
        Offset(93, 120),
        Offset(91, 150),
        Offset(95, 184),
        Offset(103, 208),
        Offset(117, 225),
      ],
      4.8,
      _Layer.main,
      sketch: true,
    );
    stroke(
      const [
        Offset(207, 120),
        Offset(209, 150),
        Offset(205, 184),
        Offset(197, 208),
        Offset(183, 225),
      ],
      4.8,
      _Layer.main,
      sketch: true,
    );
    stroke(
      const [
        Offset(110, 221),
        Offset(128, 230),
        Offset(150, 233),
        Offset(172, 230),
        Offset(190, 221),
      ],
      4.8,
      _Layer.main,
      sketch: true,
    );
    stroke(
      ell(150, 124, 58, 11, 3, 177, 8),
      4.6,
      _Layer.main,
      jitter: .8,
      sketch: true,
    );
    stroke(ell(150, 124, 58, 11, 186, 356, 8), 2.8, _Layer.main, jitter: .8);
    stroke(
      const [
        Offset(206, 141),
        Offset(224, 134),
        Offset(240, 146),
        Offset(244, 166),
        Offset(237, 188),
        Offset(218, 198),
        Offset(195, 198),
      ],
      4.6,
      _Layer.main,
      sketch: true,
    );
    stroke(
      const [
        Offset(207, 154),
        Offset(220, 151),
        Offset(229, 160),
        Offset(228, 174),
        Offset(219, 184),
        Offset(204, 186),
      ],
      3.2,
      _Layer.main,
      jitter: .8,
    );
    stroke(
      const [Offset(190, 152), Offset(184, 178)],
      2.4,
      _Layer.main,
      kind: _InkKind.soft,
      jitter: .6,
    );
    stroke(
      const [Offset(197, 162), Offset(190, 190)],
      2.4,
      _Layer.main,
      kind: _InkKind.soft,
      jitter: .6,
    );
    stroke(
      const [Offset(202, 172), Offset(196, 198)],
      2.4,
      _Layer.main,
      kind: _InkKind.soft,
      jitter: .6,
    );
    stroke(
      const [Offset(183, 200), Offset(180, 214)],
      2.2,
      _Layer.main,
      kind: _InkKind.soft,
      jitter: .6,
    );
    stroke(
      const [Offset(103, 140), Offset(102, 166), Offset(105, 188)],
      2.4,
      _Layer.main,
      kind: _InkKind.highlight,
      jitter: .6,
    );
    stroke(
      const [Offset(124, 176), Offset(130, 169), Offset(136, 176)],
      3.6,
      _Layer.happy,
      jitter: .5,
    );
    stroke(
      const [Offset(164, 176), Offset(170, 169), Offset(176, 176)],
      3.6,
      _Layer.happy,
      jitter: .5,
    );
    stroke(
      const [Offset(139, 186), Offset(150, 194), Offset(161, 186)],
      3.4,
      _Layer.happy,
      jitter: .5,
    );
    stroke(ell(130, 172, 8.5, 9, 0, 380, 12), 2.6, _Layer.wide, jitter: .5);
    stroke(ell(170, 172, 8.5, 9, 0, 380, 12), 2.6, _Layer.wide, jitter: .5);
    stroke(
      const [
        Offset(134, 194),
        Offset(141, 188),
        Offset(148, 195),
        Offset(155, 188),
        Offset(162, 195),
        Offset(167, 189),
      ],
      2.6,
      _Layer.wide,
      jitter: .5,
    );

    return [
      for (var variant = 0; variant < 3; variant++)
        [
          for (final spec in specs)
            _RenderedStroke(
              ribbon(
                spec.points,
                (i, n) => spec.width * taper(i / (n - 1)),
                spec.seed + variant * 13.1,
                spec.jitter,
              ),
              spec.kind,
              spec.layer,
            ),
        ],
    ];
  }

  static double _tenth(double value) => (value * 10).round() / 10;
}
