import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';

import 'app_icon.dart';
import 'design.dart' show Sketch, SketchIcon;
import 'motion.dart';

/// ─────────────────────────────────────────────────────────────────────────────
/// Studli's floating chrome, rendered entirely in-app: no shader, no engine
/// package. One frost recipe for the tab bar, the selection bar, and every
/// other floating surface built on [StudliFrost].
/// ─────────────────────────────────────────────────────────────────────────────

const double _barHeight = 64;
const double _barRadius = 32;
const double _sideMargin = 20;
const double _maxBarWidth = 460;
const double _bottomGap = 8;
const double _blurSigma = 20;

/// Per-cell horizontal breathing room for the sliding lens. Icons and the
/// lens share this exact inset so the lens centre lands pixel-perfect under
/// the selected icon (see [StudliNav] geometry note).
const double _indicatorInset = 4;

/// Vertical breathing room of the lens inside the 64-high bar.
const double _indicatorInsetY = 6;
const double _indicatorMinWidth = 54;
const double _indicatorMaxWidth = 76;

/// Horizontal travel before a press turns into a fly (was `kTouchSlop`, 18).
/// 6 keeps the lens glued to the finger without turning micro-jitter into a
/// drag; a vertical-angle guard prevents accidental page scrubs.
const double _dragSlop = 6;

/// True mathematical capsule & rounded rectangle path:
/// When [radius] >= rect.height / 2, creates a 100% pristine stadium/capsule
/// with exact circular half-ends. When [radius] < rect.height / 2, creates
/// smooth, continuous corners without cubic-bezier bulging or pinching.
Path _capsulePath(Rect rect, double radius) {
  final r = math.min(radius, rect.height / 2);
  return Path()..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(r)));
}

/// The sliding lens: a *continuous* rounded superellipse — Flutter's engine
/// primitive that matches SwiftUI's `.continuous` corner style. Straight edges
/// bleed into the ends with the soft Apple shoulder instead of the abrupt
/// circle-to-line tangent of a pure stadium, so the shape reads as one piece
/// of glass at every width.
///
/// [tailShrink] (0..1) tightens only the trailing end while the lens glides,
/// producing the leading-heavy "drop" of iOS 26 without a custom path. [dir]
/// is the smoothed travel direction: +1 right, -1 left, 0 at rest.
Path _indicatorPath(
  Rect rect,
  double radius, {
  double tailShrink = 0,
  double dir = 0,
}) {
  final r = math.min(radius, rect.height / 2);
  final tail = r * (1 - .26 * tailShrink.clamp(0, 1));
  final shrink = tailShrink > .01 && dir.abs() > .01;
  if (!shrink) {
    return Path()..addRSuperellipse(
      ui.RSuperellipse.fromRectAndRadius(rect, Radius.circular(r)),
    );
  }
  final leading = Radius.circular(r);
  final trailing = Radius.circular(tail);
  final rightHeavy = dir > 0;
  return Path()..addRSuperellipse(
    ui.RSuperellipse.fromRectAndCorners(
      rect,
      topLeft: rightHeavy ? trailing : leading,
      bottomLeft: rightHeavy ? trailing : leading,
      topRight: rightHeavy ? leading : trailing,
      bottomRight: rightHeavy ? leading : trailing,
    ),
  );
}

class _CapsuleClipper extends CustomClipper<Path> {
  const _CapsuleClipper(this.radius);
  final double radius;
  @override
  Path getClip(Size size) => _capsulePath(Offset.zero & size, radius);
  @override
  bool shouldReclip(_CapsuleClipper old) => old.radius != radius;
}

/// Outside-only soft atmospheric shadow.
///
/// Clips out the capsule's interior using [PathFillType.evenOdd] before painting.
/// This guarantees the dark shadow never paints behind the translucent frosted
/// glass, preventing [BackdropFilter] from sampling dark shadow pixels and
/// keeping the porcelain surface pure `#fffefc` without muddy halos.
class _FrostShadowPainter extends CustomPainter {
  _FrostShadowPainter({
    required this.radius,
    required this.color,
    required this.sigma,
    required this.dy,
  });

  final double radius;
  final Color color;
  final double sigma, dy;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final r = math.min(radius, rect.height / 2);
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(r));

    // Outer-only clip: paints exclusively outside the capsule perimeter.
    final outer = rect.inflate(sigma * 3 + dy.abs() + 24);
    final clip = Path()
      ..addRect(outer)
      ..addRRect(rrect)
      ..fillType = PathFillType.evenOdd;

    canvas.save();
    canvas.clipPath(clip);

    // 1. Soft close ambient shadow:
    canvas.save();
    canvas.translate(0, dy * 0.35);
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = color.withValues(alpha: color.a * 0.55)
        ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, sigma * 0.45),
    );
    canvas.restore();

    // 2. Diffuse floating elevation shadow:
    canvas.save();
    canvas.translate(0, dy);
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = color
        ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, sigma),
    );
    canvas.restore();

    canvas.restore();
  }

  @override
  bool shouldRepaint(_FrostShadowPainter old) =>
      old.color != color ||
      old.sigma != sigma ||
      old.dy != dy ||
      old.radius != radius;
}

class _RimPainter extends CustomPainter {
  _RimPainter({required this.radius, required this.color});
  final double radius;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(.5);
    final r = math.min(radius, rect.height / 2);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(r)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, size.height),
          [
            color,
            color.withValues(alpha: color.a * .14),
          ],
        ),
    );
  }

  @override
  bool shouldRepaint(_RimPainter old) =>
      old.color != color || old.radius != radius;
}

/// The one frosted-glass recipe shared by every floating bar.
///
/// Layers, back to front: outside-only soft shadow → blurred backdrop with a
/// paper-tinted fill → content → hairline "lit rim". Lite mode drops the blur
/// and the shadow; the fill stays near-opaque so bars never turn into washed
/// stains on low-end GPUs.
class StudliFrost extends StatelessWidget {
  const StudliFrost({super.key, this.radius = _barRadius, this.child});

  final double radius;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final lite = MotionScope.liteOf(context);
    final fill = scheme.surface.withValues(
      alpha: lite ? .96 : (dark ? .82 : .75),
    );
    final rim = dark
        ? Colors.white.withValues(alpha: .18)
        : Colors.white.withValues(alpha: .65);

    return CustomPaint(
      painter: lite
          ? null
          : _FrostShadowPainter(
              radius: radius,
              color: Colors.black.withValues(alpha: dark ? .40 : .09),
              sigma: dark ? 16 : 14,
              dy: 8,
            ),
      child: ClipPath(
        clipper: _CapsuleClipper(radius),
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            Positioned.fill(
              child: lite
                  ? ColoredBox(color: fill)
                  : BackdropFilter(
                      filter: ui.ImageFilter.blur(
                        sigmaX: _blurSigma,
                        sigmaY: _blurSigma,
                      ),
                      child: ColoredBox(color: fill),
                    ),
            ),
            child ?? const SizedBox.shrink(),
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _RimPainter(radius: radius - .5, color: rim),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Page-owned actions the tab bar morphs into while a multi-selection is
/// active. [count] drives the live count chip; the callbacks run the bulk
/// operations owned by the subject page.
class StudliSelectionActions {
  const StudliSelectionActions({
    required this.count,
    required this.onMove,
    required this.onStar,
    required this.onDelete,
  });

  final ValueListenable<int> count;
  final VoidCallback onMove, onStar, onDelete;
}

const _tabs = [
  (icon: AppIcons.library, active: AppIcons.libraryActive, label: 'Library'),
  (icon: AppIcons.search, active: AppIcons.searchActive, label: 'Search'),
  (icon: AppIcons.star, active: AppIcons.starFilled, label: 'Favorites'),
  (icon: AppIcons.settings, active: AppIcons.settingsActive, label: 'Settings'),
];

/// A minimal damped spring integrated with the analytic solution — exact for
/// any frame delta, no substepping, settles deterministically.
class _NavSpring {
  _NavSpring(this.value);

  double value;
  double velocity = 0;

  bool step(double dt, double target, SpringDescription spring) {
    if ((value - target).abs() < .0004 && velocity.abs() < .02) {
      value = target;
      velocity = 0;
      return false;
    }
    final sim = SpringSimulation(
      spring,
      value,
      target,
      velocity,
      tolerance: Motion.tolerance,
      snapToEnd: true,
    );
    value = sim.x(dt);
    velocity = sim.dx(dt);
    return true;
  }
}

/// The custom lightweight tab bar.
///
/// - Position is a damped spring that follows [progress] (the shell pager) or
///   [selected] when no pager is driving.
/// - Horizontal drag scrubs the pager live through [onDragStart] /
///   [onDragUpdate] / [onDragEnd]; release hands a projected target and the
///   index velocity back so the pager settles with the same momentum.
/// - When [selection] is non-null the bar content morphs in place into the
///   selection actions — no second bar, no overlap.
/// - Lite mode drops blur; reduced motion drops decorative springwork while
///   keeping direct manipulation.
class StudliNav extends StatefulWidget {
  const StudliNav({
    super.key,
    required this.selected,
    required this.onTap,
    this.searchBadge = false,
    this.visible = true,
    this.progress,
    this.selection,
    this.onDragStart,
    this.onDragUpdate,
    this.onDragEnd,
  });

  final int selected;

  /// A person tapped a destination.
  ///
  /// The shell owns what a tap means, and the rule is the same everywhere: the
  /// tab you are already on goes up, another tab switches (C2).
  final ValueChanged<int> onTap;
  final bool searchBadge;
  final bool visible;

  /// The shell pager. When provided it is the single source of truth for the
  /// indicator position: tab taps, page swipes and post-drag settles all move
  /// the indicator through the same value.
  final Animation<double>? progress;

  /// Non-null while a multi-selection is active; the bar morphs into actions.
  final StudliSelectionActions? selection;

  final VoidCallback? onDragStart;
  final ValueChanged<double>? onDragUpdate;
  final void Function(int target, double velocity)? onDragEnd;

  @override
  State<StudliNav> createState() => _StudliNavState();
}

class _StudliNavState extends State<StudliNav>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  final _frame = ValueNotifier<int>(0);

  late final _pos = _NavSpring(widget.selected.toDouble());
  final _press = _NavSpring(0);
  final _swell = _NavSpring(0);
  final _pulse = _NavSpring(0);

  /// Chases travel speed on its own livelier spring, so the lens keeps
  /// elongating a beat after arrival and settles with a soft wobble.
  final _stretch = _NavSpring(0);

  double _pressTarget = 0;
  double _swellTarget = 0;
  double _stretchTarget = 0;
  double _targetPos = 0;
  double _lastTick = 0;
  double _vIndex = 0;
  double _cellW = 90;

  int? _pointer;
  bool _drag = false;
  double _downX = 0;
  double _downY = 0;
  int? _pressedCell;
  Duration _lastMove = Duration.zero;
  VelocityTracker? _tracker;

  /// Smoothed travel direction in [-1, 1]; saturates gently near rest.
  double get _dir {
    final x = _vIndex / 4.0;
    return x / (1 + x.abs());
  }

  int _indexAt(double x) =>
      ((((x - _indicatorInset) / _cellW).floor())).clamp(0, 3);

  @override
  void initState() {
    super.initState();
    _targetPos = _pos.value;
    widget.progress?.addListener(_onProgress);
  }

  @override
  void didUpdateWidget(StudliNav old) {
    super.didUpdateWidget(old);
    if (old.progress != widget.progress) {
      old.progress?.removeListener(_onProgress);
      widget.progress?.addListener(_onProgress);
    }
    if (widget.progress == null && old.selected != widget.selected) {
      _targetPos = widget.selected.toDouble();
      _aim();
    }
  }

  @override
  void dispose() {
    widget.progress?.removeListener(_onProgress);
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  bool get _reduced => Motion.reduced(context);

  double get _rest => widget.progress?.value ?? _targetPos;

  void _aim() {
    if (_reduced) {
      _pos
        ..value = _rest
        ..velocity = 0;
      _stretch
        ..value = 0
        ..velocity = 0;
      _frame.value++;
    } else {
      _wake();
    }
  }

  void _onProgress() {
    if (_drag) return;
    _aim();
  }

  void _wake() {
    if (_reduced) return;
    if (!_ticker.isActive) {
      _lastTick = 0;
      _ticker.start();
    }
  }

  void _tick(Duration elapsed) {
    final t = elapsed.inMicroseconds / 1e6;
    final dt = (t - _lastTick).clamp(0.0, 1 / 20);
    _lastTick = t;
    var alive = false;
    if (!_drag) {
      alive = _pos.step(dt, _rest, Motion.smooth) || alive;
      _vIndex = _pos.velocity;
    }
    _stretchTarget = (_vIndex.abs() * Motion.navStretchGain).clamp(0.0, 1.0);
    alive = _stretch.step(dt, _stretchTarget, Motion.navStretch) || alive;
    alive = _press.step(dt, _pressTarget, Motion.pressSpring) || alive;
    alive = _swell.step(dt, _swellTarget, Motion.gentle) || alive;
    alive = _pulse.step(dt, 0, Motion.gentle) || alive;
    _frame.value++;
    if (!alive && !_drag) _ticker.stop();
  }

  void _onDown(PointerDownEvent e) {
    _pointer = e.pointer;
    _downX = e.localPosition.dx;
    _downY = e.localPosition.dy;
    _lastMove = e.timeStamp;
    _drag = false;
    _tracker = VelocityTracker.withKind(e.kind)
      ..addPosition(e.timeStamp, e.localPosition);
    _pressTarget = 1;
    _swellTarget = 1;
    // The lens stays where it is on press; only the icon sinks and the lens
    // swells. It glides to the new tab on release.
    _pressedCell = _indexAt(_downX);
    _wake();
  }

  void _onMove(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    _tracker?.addPosition(e.timeStamp, e.localPosition);
    if (!_drag) {
      final dx = (e.localPosition.dx - _downX).abs();
      final dy = (e.localPosition.dy - _downY).abs();
      // Wait for a clear horizontal intent; a mostly-vertical press must not
      // hijack the pager.
      if (dx < _dragSlop || dy > dx) return;
      _drag = true;
      _pressTarget = 0;
      _swellTarget = 1;
      _pressedCell = null;
      widget.onDragStart?.call();
    }
    final raw = (e.localPosition.dx - _indicatorInset) / _cellW;
    final target = raw < 0
        ? -Motion.rubberBand(-raw, .45)
        : raw > 3
        ? 3 + Motion.rubberBand(raw - 3, .45)
        : raw;
    final dt = (e.timeStamp - _lastMove).inMicroseconds / 1e6;
    if (dt > .0005) _vIndex = (target - _pos.value) / dt;
    _lastMove = e.timeStamp;
    _pos.value = target;
    // The lens tracks the finger silently: a tick per crossed tab is noise
    // (M4) and the motion itself is the feedback.
    _frame.value++;
    widget.onDragUpdate?.call(target);
  }

  void _onUp(PointerUpEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    _pressTarget = 0;
    _swellTarget = 0;
    if (!_drag) {
      // Bins of [i, i+1): a tap anywhere inside a cell selects that cell
      // (round() would flip cell centers like 1.5 to the next tab).
      final index = _indexAt(_downX);
      if (!_reduced && index == widget.selected) {
        _pulse.velocity = 2.4;
      }
      // The shell owns what a tab press means: a new tab switches, the current
      // tab pops its stack to the root and scrolls back to the top (M1).
      widget.onTap(index);
      _pressedCell = null;
      _wake();
      return;
    }
    _release();
  }

  void _onCancel(PointerCancelEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    _pressTarget = 0;
    _swellTarget = 0;
    _pressedCell = null;
    if (_drag) {
      _vIndex = 0;
      _release();
    }
  }

  void _release() {
    _drag = false;
    _swellTarget = 0;
    _pressedCell = null;
    final vPx = _tracker?.getVelocity().pixelsPerSecond.dx ?? 0;
    if (vPx != 0) _vIndex = vPx / _cellW;
    final projected = (_pos.value + _vIndex * Motion.projection).round().clamp(
      0,
      3,
    );
    widget.onDragEnd?.call(projected, _vIndex);
    _aim();
    _wake();
  }

  @override
  Widget build(BuildContext context) {
    final selection = widget.selection;
    return IgnorePointer(
      ignoring: !widget.visible,
      child: ExcludeSemantics(
        excluding: !widget.visible,
        child: AnimatedSlide(
          offset: widget.visible ? Offset.zero : const Offset(0, 2),
          duration: Motion.time(
            context,
            widget.visible ? Motion.navIn : Motion.navOut,
          ),
          curve: widget.visible ? Curves.easeOutQuart : Curves.easeInCubic,
          child: SafeArea(
            top: false,
            minimum: const EdgeInsets.only(bottom: _bottomGap),
            child: AnimatedBuilder(
              animation: _frame,
              builder: (context, child) => Transform.scale(
                scaleX: 1 - Motion.navSurfacePressX * _press.value,
                scaleY: 1 - Motion.navSurfacePressY * _press.value,
                child: child,
              ),
              child: Center(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: _maxBarWidth),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: _sideMargin,
                    ),
                    child: SizedBox(
                      height: _barHeight,
                      child: StudliFrost(
                        child: AnimatedSwitcher(
                          duration: Motion.time(context, Motion.base),
                          switchInCurve: Motion.easeOut,
                          switchOutCurve: Motion.easeOut,
                          transitionBuilder: (child, animation) =>
                              FadeTransition(
                                opacity: animation,
                                child: SlideTransition(
                                  position: Tween(
                                    begin: const Offset(0, .16),
                                    end: Offset.zero,
                                  ).animate(animation),
                                  child: child,
                                ),
                              ),
                          child: selection == null
                              ? KeyedSubtree(
                                  key: const ValueKey('tabs'),
                                  child: _tabsView(),
                                )
                              : KeyedSubtree(
                                  key: const ValueKey('selection'),
                                  child: _selectionView(selection),
                                ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _tabsView() {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    return SizedBox(
      width: double.infinity,
      height: _barHeight,
      child: LayoutBuilder(
        builder: (context, constraints) {
          _cellW = ((constraints.maxWidth - _indicatorInset * 2) / 4).clamp(
            1.0,
            double.infinity,
          );
          return Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _onDown,
            onPointerMove: _onMove,
            onPointerUp: _onUp,
            onPointerCancel: _onCancel,
            child: Stack(
              fit: StackFit.expand,
              children: [
                CustomPaint(
                  painter: _IndicatorPainter(
                    pos: _pos,
                    stretch: () => _stretch.value,
                    dir: () => _dir,
                    swell: () => _swell.value,
                    dark: dark,
                    top: _indicatorInsetY,
                    start: scheme.onSurface.withValues(
                      alpha: dark ? .10 : .105,
                    ),
                    end: scheme.onSurface.withValues(alpha: dark ? .13 : .125),
                    repaint: _frame,
                  ),
                ),
                AnimatedBuilder(
                  animation: _frame,
                  builder: (context, _) => _icons(),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _icons() {
    final pos = _pos.value;
    final pulse = _pulse.value.clamp(0.0, .2);
    final reduced = _reduced;
    final sink = _press.value.clamp(0.0, 1.0);
    return Padding(
      // Same inset as the lens cell grid, so each icon sits dead-centre in its
      // cell and the lens always lands squarely beneath the active icon.
      padding: const EdgeInsets.symmetric(horizontal: _indicatorInset),
      child: Row(
        children: [
          for (var i = 0; i < _tabs.length; i++)
            Expanded(
              child: Semantics(
                button: true,
                selected: i == widget.selected,
                label: _tabs[i].label,
                onTap: () => widget.onTap(i),
                child: ExcludeSemantics(
                  child: Center(
                    // A stable key per destination. Tests, and the deep-link
                    // router, need to point at one tab without guessing at
                    // the semantics tree (NB2).
                    key: ValueKey('nav-$i'),
                    child: _tabIcon(
                      i,
                      pos,
                      pulse,
                      reduced,
                      i == _pressedCell ? sink : 0,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _tabIcon(
    int i,
    double pos,
    double pulse,
    bool reduced, [
    double sink = 0,
  ]) {
    final f = (1 - (pos - i).abs()).clamp(0.0, 1.0);
    return Transform.scale(
      scale: reduced ? 1.0 : 1 + .06 * f + pulse - .07 * sink,
      child: _NavBadge(
        badge: i == 1 && widget.searchBadge,
        active: f > .6,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Opacity(
              opacity: (1 - f / .55).clamp(0.0, 1.0),
              child: AppIcon(_tabs[i].icon),
            ),
            Opacity(
              opacity: ((f - .3) / .6).clamp(0.0, 1.0),
              child: AppIcon(_tabs[i].active),
            ),
          ],
        ),
      ),
    );
  }

  Widget _selectionView(StudliSelectionActions actions) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: double.infinity,
      height: _barHeight,
      child: ValueListenableBuilder<int>(
        valueListenable: actions.count,
        builder: (context, count, _) => Row(
          children: [
            const SizedBox(width: 18),
            Text(
              '$count',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                fontFeatures: const [ui.FontFeature.tabularFigures()],
                color: scheme.onSurfaceVariant,
              ),
            ),
            Expanded(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _SelectionAction(
                    icon: Sketch.move,
                    label: 'Move',
                    onPressed: actions.onMove,
                  ),
                  _SelectionAction(
                    icon: Sketch.heart,
                    label: 'Star',
                    onPressed: actions.onStar,
                  ),
                  _SelectionAction(
                    icon: Sketch.trash,
                    label: 'Delete',
                    onPressed: actions.onDelete,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
          ],
        ),
      ),
    );
  }
}

class _SelectionAction extends StatelessWidget {
  const _SelectionAction({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final Sketch icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return PressScale(
      child: TextButton.icon(
        onPressed: onPressed,
        icon: SketchIcon(icon),
        label: Text(label),
      ),
    );
  }
}

class _IndicatorPainter extends CustomPainter {
  _IndicatorPainter({
    required this.pos,
    required this.stretch,
    required this.dir,
    required this.swell,
    required this.dark,
    required this.top,
    required this.start,
    required this.end,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final _NavSpring pos;
  final double Function() stretch;
  final double Function() dir;
  final double Function() swell;
  final bool dark;
  final double top;
  final Color start, end;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = (size.width - _indicatorInset * 2) / 4;
    final p = pos.value.clamp(-.6, 3.6);
    final tabCenter = _indicatorInset + (p + .5) * cell;

    // Resting proportions: one balanced capsule per cell.
    final baseWidth = (cell - 14).clamp(_indicatorMinWidth, _indicatorMaxWidth);
    final baseHeight = (size.height - top * 2).clamp(36.0, 54.0);

    final sVal = swell().clamp(0.0, 1.0);
    final st = stretch().clamp(0.0, 1.0);
    final d = dir().clamp(-1.0, 1.0);

    // Liquid morph: elongate along travel, shed height to keep volume, and
    // push the centre ahead of travel so the lens leads like a falling drop.
    final extra = math.min(st * cell * .24 + sVal * 6.0, cell * .24 + 6.0);
    final width = baseWidth + extra;
    final height = math.min(
      baseHeight * (1 - .12 * st) + sVal * 3.0,
      size.height - 2,
    );
    final shift = d * extra * .42;

    // Never bleed past the frosted capsule's clipped edge (this is what made
    // the old lens look cut off on the end tabs).
    final halfW = width / 2;
    final cx = (tabCenter + shift).clamp(halfW + 2, size.width - halfW - 2);
    final rect = Rect.fromCenter(
      center: Offset(cx, size.height / 2),
      width: width,
      height: height,
    );

    final r = height / 2;
    final path = _indicatorPath(rect, r, tailShrink: st, dir: d);
    final rim = _indicatorPath(
      rect.deflate(.4),
      math.max(r - .4, 0),
      tailShrink: st,
      dir: d,
    );

    // 1. Soft ink gradient fill:
    canvas.drawPath(
      path,
      Paint()
        ..shader = ui.Gradient.linear(rect.topCenter, rect.bottomCenter, [
          start,
          end,
        ]),
    );

    // 2. Hairline tactile lit rim (physical paper craft):
    canvas.drawPath(
      rim,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..shader = ui.Gradient.linear(rect.topCenter, rect.bottomCenter, [
          dark
              ? Colors.white.withValues(alpha: .12)
              : Colors.white.withValues(alpha: .48),
          dark
              ? Colors.white.withValues(alpha: .02)
              : Colors.white.withValues(alpha: .12),
        ]),
    );
  }

  @override
  bool shouldRepaint(_IndicatorPainter old) =>
      old.start != start ||
      old.end != end ||
      old.top != top ||
      old.dark != dark;
}

/// Search-tab icon with an optional notification dot (AnimatedScale +
/// AnimatedOpacity for a spring-quality entrance/exit).
class _NavBadge extends StatelessWidget {
  const _NavBadge({
    required this.badge,
    required this.active,
    required this.child,
  });

  final bool badge;
  final bool active;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        PositionedDirectional(
          top: -4,
          end: -4,
          child: AnimatedScale(
            scale: badge ? 1.0 : 0.9,
            duration: badge ? Motion.badgeIn : Motion.badgeOut,
            curve: Curves.easeOut,
            child: AnimatedOpacity(
              opacity: badge ? 1.0 : 0.0,
              duration: badge ? Motion.badgeIn : Motion.badgeOut,
              child: Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: active
                      ? const Color(0xFFFFFFFF)
                      : Theme.of(context).colorScheme.error,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// A soft paper fade that sits under the floating bars so scrolling content
/// dissolves into the chrome instead of smearing against it. Full width;
/// placed behind the bar in the shell stack, synced with the bar's visibility.
class StudliBottomFade extends StatelessWidget {
  const StudliBottomFade({super.key, this.height = 128});

  final double height;

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;
    return SizedBox(
      height: height,
      width: double.infinity,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              surface.withValues(alpha: 0),
              surface.withValues(alpha: .55),
              surface.withValues(alpha: .96),
            ],
            stops: const [0, .45, 1],
          ),
        ),
      ),
    );
  }
}
