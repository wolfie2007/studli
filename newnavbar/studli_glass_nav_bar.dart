import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'glass_lens_shader.dart';
import 'glass_quality.dart';
import 'glass_spring.dart';
import 'glass_surface.dart';

// =============================================================================
// Public API
// =============================================================================

/// One tab. [icon] is the outline version, [activeIcon] the filled one.
/// Both are wrapped in an IconTheme, so Icon(...) just works; custom widgets
/// should read IconTheme.of(context).color / .size.
class GlassNavItem {
  const GlassNavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
  });

  final Widget icon;
  final Widget activeIcon;

  /// Used for accessibility (TalkBack).
  final String label;
}

/// All tunables in one place. Sizes are logical pixels.
class GlassNavConfig {
  const GlassNavConfig({
    this.height = 62,
    this.maxWidth = 320,
    this.padding = 6,
    this.indicatorInset = 4,
    this.overflow = 10,
    this.iconSize = 24,
    this.capsuleColor = const Color(0xFF0E0F12),
    this.glassAlpha = 0.74,
    this.activeColor = Colors.white,
    this.inactiveColor = const Color(0x99FFFFFF),
    this.indicatorTint = Colors.white,
    this.activeScale = 0.06,
    this.glideResponse = 0.32,
    this.glideDamping = 0.64,
    this.collapsedAlignment = Alignment.centerLeft,
    this.haptics = true,
  });

  final double height;

  /// The bar never gets wider than this (it is centred by the parent).
  final double maxWidth;

  /// Space between capsule edge and the first/last cell.
  final double padding;

  /// Gap between the sliding droplet and the capsule edge.
  final double indicatorInset;

  /// Extra room above/below so the droplet can swell past the capsule edge.
  final double overflow;
  final double iconSize;
  final Color capsuleColor;
  final double glassAlpha;
  final Color activeColor;
  final Color inactiveColor;
  final Color indicatorTint;

  /// Extra scale of the selected icon (0.06 = +6%).
  final double activeScale;

  /// Spring feel of the glide: response ~ seconds per period, damping < 1 = bouncy.
  final double glideResponse;
  final double glideDamping;

  /// Where the small pill sits (inside the bar's own width) when collapsed.
  final Alignment collapsedAlignment;
  final bool haptics;
}

/// Drive collapse from anywhere. Usually you just use [GlassNavScrollWatcher].
class GlassNavController extends ChangeNotifier {
  bool _collapsed = false;
  bool get collapsed => _collapsed;

  void collapse() => _set(true);
  void expand() => _set(false);

  void _set(bool v) {
    if (_collapsed == v) return;
    _collapsed = v;
    notifyListeners();
  }
}

/// Wrap your page area (PageView / tab body). Collapses the bar when the user
/// scrolls any vertical list down, expands it when they scroll up or reach the top.
class GlassNavScrollWatcher extends StatefulWidget {
  const GlassNavScrollWatcher({
    super.key,
    required this.controller,
    required this.child,
    this.threshold = 18,
    this.minOffset = 56,
  });

  final GlassNavController controller;
  final Widget child;

  /// Pixels of continuous scrolling in one direction before reacting.
  final double threshold;

  /// Never collapse until the list is scrolled at least this far.
  final double minOffset;

  @override
  State<GlassNavScrollWatcher> createState() => _GlassNavScrollWatcherState();
}

class _GlassNavScrollWatcherState extends State<GlassNavScrollWatcher> {
  double _acc = 0;

  bool _onScroll(ScrollNotification n) {
    if (n.metrics.axis != Axis.vertical) return false; // ignore PageView swipes
    if (n is! ScrollUpdateNotification) return false;
    final delta = n.scrollDelta ?? 0;
    if (delta == 0) return false;

    if ((delta > 0) != (_acc > 0)) _acc = 0; // direction flipped
    _acc += delta;

    final px = n.metrics.pixels;
    if (px <= 8) {
      widget.controller.expand();
      _acc = 0;
    } else if (_acc > widget.threshold && px > widget.minOffset) {
      widget.controller.collapse();
    } else if (_acc < -widget.threshold) {
      widget.controller.expand();
    }
    return false; // never swallow the notification
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: _onScroll,
      child: widget.child,
    );
  }
}

/// The bar.
///
/// * [selectedIndex] / [onSelected]: controlled selection.
/// * [pageController]: optional. If given, the droplet follows finger-swipes
///   between pages 1:1 (and springs home when you let go).
/// * [controller]: optional collapse controller (see [GlassNavScrollWatcher]).
class StudliGlassNavBar extends StatefulWidget {
  StudliGlassNavBar({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
    this.onReselect,
    this.controller,
    this.pageController,
    this.config = const GlassNavConfig(),
  }) : assert(items.length >= 2, 'Need at least two items');

  final List<GlassNavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final ValueChanged<int>? onReselect;
  final GlassNavController? controller;
  final PageController? pageController;
  final GlassNavConfig config;

  @override
  State<StudliGlassNavBar> createState() => _StudliGlassNavBarState();
}

// =============================================================================
// State
// =============================================================================

class _StudliGlassNavBarState extends State<StudliGlassNavBar>
    with SingleTickerProviderStateMixin {
  // ---- physics: every moving value is a spring ------------------------------
  late final GlassSpring _pos; // droplet centre, as a fractional tab index
  late final GlassSpring _press; // 0..1 finger-down swell
  late final GlassSpring _pulse; // rests at 0; kicked by a re-tap (squash pulse)
  late final GlassSpring _land; // rests at 0; kicked on arrival (icon pop)
  late final GlassSpring _collapse; // 0 expanded .. 1 collapsed
  late final Ticker _ticker;
  final ValueNotifier<int> _frame = ValueNotifier<int>(0);

  Duration _last = Duration.zero;
  bool _firstTick = true;
  bool _awaitLand = false;

  // ---- gesture state ----------------------------------------------------------
  int? _pointer;
  Offset _downLocal = Offset.zero;
  VelocityTracker? _vt;
  bool _dragging = false;
  bool _scrubbing = false;
  bool _downWhileCollapsed = false;

  // ---- geometry cached from the last build (used by pointer maths) ------------
  double _geoW = 0;
  double _geoCell = 1;

  // ---- runtime governor bookkeeping ---------------------------------------------
  int _epFrames = 0;
  int _epJank = 0;

  ui.FragmentShader? _shader;

  GlassNavConfig get _c => widget.config;
  int get _n => widget.items.length;

  @override
  void initState() {
    super.initState();
    _pos = GlassSpring(
      widget.selectedIndex.toDouble(),
      response: _c.glideResponse,
      damping: _c.glideDamping,
    );
    _press = GlassSpring(0, response: 0.22, damping: 0.68);
    _pulse = GlassSpring(0, response: 0.30, damping: 0.45);
    _land = GlassSpring(0, response: 0.28, damping: 0.40);
    final startCollapsed = widget.controller?.collapsed ?? false;
    _collapse = GlassSpring(
      startCollapsed ? 1 : 0,
      response: 0.42,
      damping: 0.82,
    );
    _ticker = createTicker(_onTick);
    widget.controller?.addListener(_onController);
    widget.pageController?.addListener(_onPage);
  }

  @override
  void didUpdateWidget(covariant StudliGlassNavBar old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller?.removeListener(_onController);
      widget.controller?.addListener(_onController);
      _onController();
    }
    if (old.pageController != widget.pageController) {
      old.pageController?.removeListener(_onPage);
      widget.pageController?.addListener(_onPage);
    }
    if (old.selectedIndex != widget.selectedIndex && !_dragging && !_scrubbing) {
      _pos.target = widget.selectedIndex.toDouble();
      _awaitLand = true;
      _wake();
    }
  }

  @override
  void dispose() {
    widget.controller?.removeListener(_onController);
    widget.pageController?.removeListener(_onPage);
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  // ===========================================================================
  // Ticker
  // ===========================================================================

  void _wake() {
    if (_ticker.isActive) return;
    _firstTick = true;
    _last = Duration.zero;
    _ticker.start();
  }

  void _onTick(Duration elapsed) {
    final raw = (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;

    var dt = raw;
    if (_firstTick) {
      _firstTick = false;
      dt = 1 / 60;
    } else if (GlassQuality.instance.tier != GlassTier.minimal &&
        _energy() > 0.04) {
      // Frame-pacing sample, only while the effect is actually alive.
      _epFrames++;
      if (raw > 0.026) _epJank++;
    }
    dt = math.min(math.max(dt, 0.0), 1 / 20);

    _pos.advance(dt);
    _press.advance(dt);
    _pulse.advance(dt);
    _land.advance(dt);
    _collapse.advance(dt);

    // First time the droplet gets close to its target: pop the icon.
    if (_awaitLand &&
        !_dragging &&
        !_scrubbing &&
        (_pos.x - _pos.target).abs() < 0.05) {
      _awaitLand = false;
      _land.v += 2.4;
    }

    _frame.value++;

    if (_pos.isSettled &&
        _press.isSettled &&
        _pulse.isSettled &&
        _land.isSettled &&
        _collapse.isSettled) {
      _ticker.stop();
      if (_epFrames > 0) {
        GlassQuality.instance
            .reportEpisode(frames: _epFrames, janky: _epJank);
      }
      _epFrames = 0;
      _epJank = 0;
    }
  }

  /// 0..1: how "alive" the droplet is. Drives lens strength.
  double _energy() {
    final e = _pos.v.abs() * 0.16 + _press.x * 0.55 + _pulse.x.abs() * 3.0;
    return (e * (1 - _collapse.x)).clamp(0.0, 1.0);
  }

  // ===========================================================================
  // External drivers
  // ===========================================================================

  void _onController() {
    final collapsed = widget.controller?.collapsed ?? false;
    _collapse.target = collapsed ? 1 : 0;
    _wake();
  }

  /// Follow a PageView finger-swipe 1:1; let the spring take over after release.
  void _onPage() {
    final pc = widget.pageController;
    if (pc == null || !pc.hasClients || _dragging) return;
    final pos = pc.position;
    if (!pos.haveDimensions) return;

    final byUser = pos.userScrollDirection != ScrollDirection.idle;
    if (!byUser) {
      if (_scrubbing) _endScrub();
      return;
    }
    final page = pc.page;
    if (page == null) return;
    if (!_scrubbing) {
      _scrubbing = true;
      _pos.configure(response: 0.09, damping: 1.0);
    }
    _pos.target = page.clamp(0.0, _n - 1.0).toDouble();
    _wake();
  }

  void _endScrub() {
    _scrubbing = false;
    _pos.configure(response: _c.glideResponse, damping: _c.glideDamping);
    _pos.target = widget.selectedIndex.toDouble();
    _awaitLand = true;
    _wake();
  }

  // ===========================================================================
  // Pointer handling (raw pointers: no gesture-arena delay, instant press)
  // ===========================================================================

  double _fingerIndex(double x) {
    final mid = (_n - 1) / 2;
    final f = (x - _geoW / 2) / _geoCell + mid;
    final maxI = _n - 1.0;
    if (f < 0) return -_rubber(-f);
    if (f > maxI) return maxI + _rubber(f - maxI);
    return f;
  }

  /// Elastic resistance past the first/last tab (max 0.14 of a cell).
  double _rubber(double over) => 0.14 * (1 - math.exp(-over * 2.2));

  int _indexAt(double x) {
    final mid = (_n - 1) / 2;
    final f = (x - _geoW / 2) / _geoCell + mid;
    return f.round().clamp(0, _n - 1);
  }

  void _onDown(PointerDownEvent e) {
    if (_pointer != null) return;
    _pointer = e.pointer;
    _downLocal = e.localPosition;
    _dragging = false;
    _vt = VelocityTracker.withKind(e.kind)
      ..addPosition(e.timeStamp, e.localPosition);
    _downWhileCollapsed = _collapse.x > 0.5;
    _press.target = 1;
    _wake();
  }

  void _onMove(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    _vt?.addPosition(e.timeStamp, e.localPosition);
    if (_downWhileCollapsed) return;

    if (!_dragging && (e.localPosition.dx - _downLocal.dx).abs() > 7) {
      _dragging = true;
      _scrubbing = false;
      // Following a finger: stiffer than the glide, still a little elastic.
      _pos.configure(response: 0.15, damping: 0.88);
    }
    if (_dragging) {
      _pos.target = _fingerIndex(e.localPosition.dx);
      _wake();
    }
  }

  void _onUp(PointerUpEvent e) {
    if (e.pointer != _pointer) return;
    final wasDrag = _dragging;
    final wasCollapsed = _downWhileCollapsed;
    final up = e.localPosition;
    _pointer = null;
    _dragging = false;
    _downWhileCollapsed = false;
    _press.target = 0;

    if (wasCollapsed) {
      widget.controller?.expand();
      _wake();
      return;
    }

    if (wasDrag) {
      // Momentum-aware snap: where would the droplet land if it kept going?
      final vIdx = (_vt?.getVelocity().pixelsPerSecond.dx ?? 0) / _geoCell;
      final projected = _pos.x + vIdx * 0.10;
      _commit(projected.round().clamp(0, _n - 1));
    } else {
      final idx = _indexAt(up.dx);
      if (idx == widget.selectedIndex) {
        _retap(idx);
      } else {
        _commit(idx);
      }
    }
    _vt = null;
  }

  void _onCancel(PointerCancelEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    _dragging = false;
    _downWhileCollapsed = false;
    _vt = null;
    _press.target = 0;
    _pos.configure(response: _c.glideResponse, damping: _c.glideDamping);
    _pos.target = widget.selectedIndex.toDouble();
    _wake();
  }

  void _commit(int idx) {
    _pos.configure(response: _c.glideResponse, damping: _c.glideDamping);
    _pos.target = idx.toDouble();
    _awaitLand = true;
    if (idx != widget.selectedIndex) {
      if (_c.haptics) HapticFeedback.selectionClick();
      widget.onSelected(idx);
    }
    _wake();
  }

  void _retap(int idx) {
    _pulse.v += 2.2;
    if (_c.haptics) HapticFeedback.lightImpact();
    widget.onReselect?.call(idx);
    _wake();
  }

  // ===========================================================================
  // Build
  // ===========================================================================

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final avail =
            constraints.maxWidth.isFinite ? constraints.maxWidth : _c.maxWidth;
        final fullW = math.min(avail, _c.maxWidth);
        return ListenableBuilder(
          listenable: Listenable.merge([_frame, GlassQuality.instance]),
          builder: (context, _) => _buildBar(fullW),
        );
      },
    );
  }

  Widget _buildBar(double fullW) {
    final c = _c;
    final n = _n;
    final tier = GlassQuality.instance.tier;

    // ---- layout -----------------------------------------------------------------
    final collapse = _collapse.x.clamp(0.0, 1.0).toDouble();
    final cellW = (fullW - 2 * c.padding) / n;
    final h = _lerp(c.height, c.height * 0.84, collapse);
    final w = _lerp(fullW, c.height * 1.12, collapse);
    final mid = (n - 1) / 2;
    double xOf(double idx) => w / 2 + (idx - mid) * cellW * (1 - collapse);

    _geoW = w;
    _geoCell = cellW;

    // ---- droplet (selection indicator) geometry -------------------------------
    final vel = _pos.v; // tab indices per second
    final stretch = (vel.abs() * 0.055).clamp(0.0, 0.62).toDouble();
    final stretchN = stretch / 0.62;
    final press = _press.x;
    final pulse = _pulse.x;

    final iw = (cellW - 2 * c.indicatorInset + stretch * cellW) *
        (1 + 0.07 * press + 0.8 * pulse);
    final ih = (h - 2 * c.indicatorInset) *
        (1 - 0.16 * stretchN) *
        (1 + 0.08 * press - 0.45 * pulse);
    // Leading edge runs ahead, trailing edge lags: shift centre against motion.
    final icx = xOf(_pos.x) - vel.sign * stretch * cellW * 0.16 * (1 - collapse);
    final indRect = Rect.fromCenter(
      center: Offset(icx, h / 2),
      width: math.max(iw, 1),
      height: math.max(ih, 1),
    );
    final indAlpha = (1 - collapse * 1.6).clamp(0.0, 1.0).toDouble();

    final energy = _energy();
    final fakeLens = tier == GlassTier.standard ? energy : 0.0;
    final shaderOn = tier == GlassTier.full &&
        GlassLensShader.isReady &&
        energy > 0.03 &&
        indAlpha > 0.5;

    // ---- icons ----------------------------------------------------------------------
    final hw = math.max(iw / 2, 1.0);
    final icons = <Widget>[];
    for (var i = 0; i < n; i++) {
      final item = widget.items[i];
      final fill = Curves.easeOut
          .transform((1 - (_pos.x - i).abs()).clamp(0.0, 1.0).toDouble());
      final vis =
          (fill + (1 - collapse * 1.6).clamp(0.0, 1.0)).clamp(0.0, 1.0).toDouble();

      final ix = xOf(i.toDouble());
      final d = (ix - icx) / hw;
      final ad = d.abs();
      final core = 1 - _smooth(0.0, 1.2, ad);
      final rim = _smooth(0.35, 1.0, ad) * (1 - _smooth(1.0, 1.5, ad));

      final scale = 1 +
          c.activeScale * fill +
          0.9 * _land.x * fill +
          0.35 * pulse * fill +
          0.22 * fakeLens * core;
      final sx = scale * (1 - 0.16 * fakeLens * rim);
      final sy = scale * (1 + 0.05 * fakeLens * rim);
      final dx = d.sign * rim * fakeLens * cellW * 0.08;

      final tint = Color.lerp(c.inactiveColor, c.activeColor, fill)!;
      final outlineColor = tint.withValues(alpha: tint.a * (1 - fill) * vis);
      final filledColor = tint.withValues(alpha: tint.a * fill * vis);

      final glyph = Stack(
        alignment: Alignment.center,
        children: [
          if (fill < 0.995) _tinted(item.icon, outlineColor),
          if (fill > 0.005) _tinted(item.activeIcon, filledColor),
        ],
      );

      icons.add(
        Positioned(
          left: ix - cellW / 2,
          top: 0,
          width: cellW,
          height: h,
          child: Semantics(
            button: true,
            selected: i == widget.selectedIndex,
            label: item.label,
            onTap: () => _commit(i),
            child: ExcludeSemantics(
              child: Transform(
                alignment: Alignment.center,
                transform: Matrix4.translationValues(dx, 0.0, 0.0)
                  ..scale(sx, sy, 1.0),
                child: glyph,
              ),
            ),
          ),
        ),
      );
    }

    // ---- real refraction (full tier only, only while alive) -----------------
    Widget? lens;
    if (shaderOn) {
      final sh = _shader ??= GlassLensShader.create();
      if (sh != null) {
        try {
          // Float indices 0 and 1 (size) are set by the engine.
          sh.setFloat(2, energy);
          sh.setFloat(3, (vel / 6).clamp(-1.0, 1.0).toDouble());
          sh.setFloat(4, press.clamp(0.0, 1.0).toDouble());
          sh.setFloat(5, 0.5);
          final filter = ui.ImageFilter.shader(sh);
          lens = Positioned.fromRect(
            rect: indRect,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(indRect.height / 2),
              child: BackdropFilter(
                filter: filter,
                child: const SizedBox.expand(),
              ),
            ),
          );
        } catch (e) {
          // Never let a shader problem break navigation: fall back for good.
          debugPrint('[StudliGlassNavBar] shader disabled: $e');
          GlassQuality.instance.forceAtMost(GlassTier.standard);
        }
      }
    }

    // ---- assemble -----------------------------------------------------------------------
    final capsule = SizedBox(
      width: w,
      height: h,
      child: GlassSurface(
        color: c.capsuleColor,
        glassAlpha: c.glassAlpha,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _DropletPainter(
                    layer: _DropletLayer.fill,
                    rect: indRect,
                    energy: energy,
                    alpha: indAlpha,
                    tint: c.indicatorTint,
                  ),
                ),
              ),
            ),
            ...icons,
            if (lens != null) lens,
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _DropletPainter(
                    layer: _DropletLayer.rim,
                    rect: indRect,
                    energy: energy,
                    alpha: indAlpha,
                    tint: c.indicatorTint,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );

    return SizedBox(
      width: fullW,
      height: c.height + 2 * c.overflow,
      child: Align(
        alignment:
            Alignment.lerp(Alignment.center, c.collapsedAlignment, collapse)!,
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _onDown,
          onPointerMove: _onMove,
          onPointerUp: _onUp,
          onPointerCancel: _onCancel,
          child: capsule,
        ),
      ),
    );
  }

  Widget _tinted(Widget icon, Color color) {
    return IconTheme(
      data: IconThemeData(color: color, size: _c.iconSize),
      child: icon,
    );
  }
}

// =============================================================================
// Helpers
// =============================================================================

double _lerp(double a, double b, double t) => a + (b - a) * t;

double _smooth(double a, double b, double x) {
  final t = ((x - a) / (b - a)).clamp(0.0, 1.0).toDouble();
  return t * t * (3 - 2 * t);
}

enum _DropletLayer { fill, rim }

/// Cheap, shader-free droplet: a soft vertical gradient fill + a lit rim.
/// Drawn on every tier; the shader / fake lens only adds bending on top.
class _DropletPainter extends CustomPainter {
  const _DropletPainter({
    required this.layer,
    required this.rect,
    required this.energy,
    required this.alpha,
    required this.tint,
  });

  final _DropletLayer layer;
  final Rect rect;
  final double energy;
  final double alpha;
  final Color tint;

  @override
  void paint(Canvas canvas, Size size) {
    if (alpha <= 0.01) return;
    final rr = RRect.fromRectAndRadius(rect, Radius.circular(rect.height / 2));

    if (layer == _DropletLayer.fill) {
      final a = alpha * (0.11 + 0.12 * energy);
      final paint = Paint()
        ..shader = ui.Gradient.linear(
          rect.topCenter,
          rect.bottomCenter,
          [
            tint.withValues(alpha: a * 1.45),
            tint.withValues(alpha: a * 0.55),
          ],
        );
      canvas.drawRRect(rr, paint);
    } else {
      final a = alpha * (0.30 + 0.40 * energy);
      final stroke = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..shader = ui.Gradient.linear(
          rect.topLeft,
          rect.bottomRight,
          [
            tint.withValues(alpha: a),
            tint.withValues(alpha: a * 0.12),
            tint.withValues(alpha: a * 0.5),
          ],
          const [0.0, 0.55, 1.0],
        );
      canvas.drawRRect(rr.deflate(0.6), stroke);
    }
  }

  @override
  bool shouldRepaint(_DropletPainter old) =>
      old.layer != layer ||
      old.rect != rect ||
      old.energy != energy ||
      old.alpha != alpha ||
      old.tint != tint;
}
