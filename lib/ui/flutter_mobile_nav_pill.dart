import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/semantics.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'app_icon.dart';
import 'motion.dart';

class NavPillItem {
  final String id, label;
  final AppIcons icon;
  final AppIcons activeIcon;
  final double size;
  final bool enabled, badge;
  const NavPillItem({
    required this.id,
    required this.label,
    required this.icon,
    required this.activeIcon,
    this.size = 24,
    this.enabled = true,
    this.badge = false,
  }) : assert(size == 24 || size == 28);
}

/// Change this single constant to slide the entire dock away on downward scroll.
const navPillHideOnScroll = false;

/// Progress is borrowed; its owner also controls page gestures and persistence.
class MobileNavPill extends StatefulWidget {
  final List<NavPillItem> items;
  final String activeId;
  final ValueChanged<String> onTabSelected;
  final ScrollController? scrollController;
  final Animation<double>? progress;
  final VoidCallback? onDragStart;
  final ValueChanged<double>? onDragUpdate;
  final void Function(int, double)? onDragEnd;
  final bool visible;
  const MobileNavPill({
    super.key,
    required this.items,
    required this.activeId,
    required this.onTabSelected,
    this.scrollController,
    this.progress,
    this.onDragStart,
    this.onDragUpdate,
    this.onDragEnd,
    this.visible = true,
  });
  @override
  State<MobileNavPill> createState() => _MobileNavPillState();
}

class _MobileNavPillState extends State<MobileNavPill>
    with TickerProviderStateMixin {
  late final selection = AnimationController.unbounded(
    vsync: this,
    value: math.max(0, active).toDouble(),
  );
  late final collapse = AnimationController.unbounded(vsync: this);
  late final keyboard = AnimationController.unbounded(vsync: this);
  late final lens = AnimationController.unbounded(vsync: this);
  final changes = ValueNotifier(0);
  double width = 1, slot = 48, travel = 0;
  double? previousScroll;
  double? drag;
  double dragOrigin = 0;
  int? pressed;
  bool pressDown = false;
  Size? viewportSize;
  TextDirection? viewportDirection;
  bool hidden = false;
  bool minimized = false,
      keyboardOpen = false,
      modalCovered = false,
      dragAllowed = false;
  final clock = Stopwatch()..start();
  int lastTime = 0;
  double lastPosition = 0, speed = 0;
  int get active => widget.items.indexWhere((e) => e.id == widget.activeId);
  int get count => widget.items.length;
  bool get rtl => Directionality.of(context) == TextDirection.rtl;
  bool get quiet =>
      Motion.reduced(context) || MediaQuery.highContrastOf(context);
  double get position => drag ?? widget.progress?.value ?? selection.value;
  int visualSlot(int i) => i;
  double physical(double logical) {
    if (count == 0) return 0;
    if (logical < 0) return rtl ? slots - 1 - logical : logical;
    if (logical > count - 1) {
      final value = slots - 1 + logical - count + 1;
      return rtl ? slots - 1 - value : value;
    }
    final lo = logical.floor().clamp(0, count - 1);
    final hi = logical.ceil().clamp(0, count - 1);
    final fraction = logical - lo;
    final value = visualSlot(lo) + (visualSlot(hi) - visualSlot(lo)) * fraction;
    return rtl ? slots - 1 - value : value;
  }

  int get slots => count;
  double center(double logical) => 6 + (physical(logical) + .5) * slot;

  @override
  void initState() {
    super.initState();
    lastPosition = position;
    widget.progress?.addListener(track);
    selection.addListener(track);
    lens.addListener(releasePress);
    widget.scrollController?.addListener(scroll);
  }

  void releasePress() {
    if (!pressDown && lens.value.abs() < Motion.tolerance.distance) {
      pressed = null;
      changes.value++;
    }
  }

  void spring(
    AnimationController controller,
    double target, {
    double? velocity,
  }) {
    if (Motion.reduced(context)) {
      controller.value = target;
    } else {
      controller.animateWith(
        Motion.simulation(
          controller.value,
          target,
          velocity ?? controller.velocity,
          Motion.smooth,
        ),
      );
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final size = MediaQuery.sizeOf(context);
    final direction = Directionality.of(context);
    if (drag != null &&
        (viewportSize != size || viewportDirection != direction)) {
      finishDrag(0, defer: true);
    }
    viewportSize = size;
    viewportDirection = direction;
    final open = MediaQuery.viewInsetsOf(context).bottom > 0;
    if (open != keyboardOpen) {
      keyboardOpen = open;
    }
    modalCovered = !(ModalRoute.isCurrentOf(context) ?? true);
    updateVisibility();
    if (quiet || MediaQuery.accessibleNavigationOf(context)) expand();
  }

  void updateVisibility() {
    final next = keyboardOpen || modalCovered || !widget.visible;
    if (next == hidden) return;
    hidden = next;
    if (drag != null) finishDrag(0, defer: true);
    if (quiet) {
      keyboard.value = hidden ? 1 : 0;
    } else {
      keyboard.animateTo(
        hidden ? 1 : 0,
        duration: hidden
            ? const Duration(milliseconds: 200)
            : const Duration(milliseconds: 280),
        curve: hidden ? Curves.easeInCubic : Curves.easeOutCubic,
      );
    }
  }

  @override
  void didUpdateWidget(MobileNavPill old) {
    super.didUpdateWidget(old);
    if (old.visible != widget.visible) updateVisibility();
    if (old.progress != widget.progress) {
      old.progress?.removeListener(track);
      widget.progress?.addListener(track);
      speed = 0;
      lastPosition = position;
      lastTime = clock.elapsedMicroseconds;
    }
    if (old.scrollController != widget.scrollController) {
      old.scrollController?.removeListener(scroll);
      widget.scrollController?.addListener(scroll);
      previousScroll = null;
      travel = 0;
      expand();
    }
    if (old.activeId != widget.activeId) {
      expand();
      if (widget.progress == null && active >= 0) {
        spring(selection, active.toDouble());
      }
    }
    if (old.items.length != count) {
      if (drag != null) finishDrag(0, defer: true);
      if (count > 0 && widget.progress == null) {
        selection.value = math.max(0, active).toDouble();
      }
    }
  }

  void track() {
    final now = clock.elapsedMicroseconds;
    final dt = (now - lastTime) / 1000000;
    if (dt > .001 && dt < .1) {
      speed = speed * .4 + (position - lastPosition) / dt * .6;
    } else if (dt >= .1) {
      speed = 0;
    }
    lastTime = now;
    lastPosition = position;
    final source = widget.progress ?? selection;
    if (drag == null && source is AnimationController) {
      speed = source.velocity;
    }
    changes.value++;
  }

  void expand() {
    travel = 0;
    if (!minimized) return;
    minimized = false;
    spring(collapse, 0);
    changes.value++;
  }

  void scroll() {
    final positions = widget.scrollController?.positions.toList();
    if (positions == null || positions.length != 1) return;
    final p = positions.single;
    if (!p.hasContentDimensions) return;
    final prior = previousScroll;
    previousScroll = p.pixels;
    if (p.maxScrollExtent - p.minScrollExtent < Motion.navMinExtent ||
        p.pixels <= p.minScrollExtent + 1) {
      expand();
      return;
    }
    if (prior == null ||
        drag != null ||
        keyboardOpen ||
        quiet ||
        MediaQuery.accessibleNavigationOf(context) ||
        p.outOfRange ||
        p.userScrollDirection == ScrollDirection.idle) {
      return;
    }
    final delta = p.pixels - prior;
    if (delta.abs() > p.viewportDimension * .5) {
      travel = 0;
      return;
    }
    travel = travel.sign == delta.sign ? travel + delta : delta;
    if (minimized) expand();
  }

  int nearest(double value) {
    var best = -1;
    var distance = double.infinity;
    for (var i = 0; i < count; i++) {
      if (!widget.items[i].enabled) continue;
      final d = (value - i).abs();
      if (d < distance) {
        best = i;
        distance = d;
      }
    }
    return best;
  }

  void select(int i) {
    if (i < 0 || i >= count || !widget.items[i].enabled) return;
    if (drag != null) {
      drag = null;
      press(null);
      widget.onDragEnd?.call(i, 0);
      if (widget.onDragEnd != null) return;
    }
    expand();
    FocusManager.instance.primaryFocus?.unfocus();
    if (widget.progress == null) spring(selection, i.toDouble());
    widget.onTabSelected(widget.items[i].id);
  }

  void press(int? i) {
    pressDown = i != null;
    if (i != null) {
      pressed = i;
      if (quiet) {
        lens.value = 0;
      } else {
        lens.animateTo(
          1,
          duration: const Duration(milliseconds: 90),
          curve: Curves.easeOut,
        );
      }
    } else {
      if (quiet) {
        lens.value = 0;
      } else {
        lens.animateTo(
          0,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutBack,
        );
      }
    }
    changes.value++;
  }

  double logicalAt(double x) {
    var physicalSlot = (x - 6) / slot - .5;
    if (rtl) physicalSlot = slots - 1 - physicalSlot;
    final bound = physicalSlot.clamp(0.0, (count - 1).toDouble());
    return bound + Motion.rubberBand(physicalSlot - bound, .6);
  }

  void startDrag(DragStartDetails details) {
    if (!dragAllowed || minimized || count < 2 || nearest(position) < 0) return;
    widget.onDragStart?.call();
    selection.stop();
    drag = position;
    dragOrigin = details.localPosition.dx - center(drag!);
    press(math.max(0, active));
  }

  void updateDrag(DragUpdateDetails details) {
    if (drag == null) return;
    final next = logicalAt(details.localPosition.dx - dragOrigin);
    final before = nearest(drag!);
    final after = nearest(next);
    drag = next;
    if (after >= 0) pressed = after;
    if (after != before) Motion.haptic(context);
    widget.onDragUpdate?.call(next);
    selection.value = next;
    track();
  }

  void finishDrag(double velocity, {bool defer = false}) {
    if (drag == null) return;
    final current = drag!;
    final target = nearest(current + velocity * Motion.projection);
    drag = null;
    press(null);
    final callback = widget.onDragEnd;
    if (callback != null) {
      if (defer) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) callback(math.max(0, target), velocity);
        });
      } else {
        callback(math.max(0, target), velocity);
      }
    } else {
      if (target >= 0) {
        widget.onTabSelected(widget.items[target].id);
        spring(selection, target.toDouble(), velocity: velocity);
      }
    }
    track();
  }

  @override
  void dispose() {
    widget.progress?.removeListener(track);
    widget.scrollController?.removeListener(scroll);
    selection.removeListener(track);
    lens.removeListener(releasePress);
    selection.dispose();
    collapse.dispose();
    keyboard.dispose();
    lens.dispose();
    changes.dispose();
    clock.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (count == 0 || active < 0) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final animation = Listenable.merge([changes, collapse, keyboard, lens]);
    return LayoutBuilder(
      builder: (context, constraints) {
        width = math.min(440, constraints.maxWidth);
        slot = (width - 12) / slots;
        return Center(
          heightFactor: 1,
          child: SizedBox(
            width: width,
            height: 70,
            child: RepaintBoundary(
              child: AnimatedBuilder(
                animation: Listenable.merge([keyboard, collapse, lens]),
                builder: (context, child) => IgnorePointer(
                  ignoring: hidden || (navPillHideOnScroll && minimized),
                  child: ExcludeSemantics(
                    excluding: hidden || (navPillHideOnScroll && minimized),
                    child: Transform.translate(
                      offset: Offset(
                        0,
                        (keyboard.value +
                                (navPillHideOnScroll ? collapse.value : 0)) *
                            120,
                      ),
                      child: Transform.scale(
                        scaleX: quiet
                            ? 1
                            : 1 + Motion.navSurfacePressX * lens.value,
                        scaleY: quiet
                            ? 1
                            : 1 + Motion.navSurfacePressY * lens.value,
                        child: child,
                      ),
                    ),
                  ),
                ),
                child: FocusTraversalGroup(
                  policy: OrderedTraversalPolicy(),
                  child: GestureDetector(
                    excludeFromSemantics: true,
                    behavior: HitTestBehavior.opaque,
                    onHorizontalDragDown: (d) {
                      final global = d.globalPosition.dx;
                      dragAllowed =
                          global >= Motion.edge &&
                          global <=
                              MediaQuery.sizeOf(context).width - Motion.edge &&
                          (d.localPosition.dx - center(position)).abs() <=
                              slot / 2;
                    },
                    onHorizontalDragStart: startDrag,
                    onHorizontalDragUpdate: updateDrag,
                    onHorizontalDragEnd: (d) => finishDrag(
                      (rtl ? -1 : 1) * d.velocity.pixelsPerSecond.dx / slot,
                    ),
                    onHorizontalDragCancel: () => finishDrag(0),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        // LAYER 1: The Outer Dock Track (Height: 54, centered at top 8)
                        Positioned(
                          left: 0,
                          right: 0,
                          top: 8,
                          height: 54,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(27),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(
                                    alpha: dark ? .18 : .08,
                                  ),
                                  blurRadius: 20,
                                  offset: const Offset(0, 6),
                                  spreadRadius: -2,
                                ),
                              ],
                            ),
                            child: AdaptiveGlass(
                              useOwnLayer: true,
                              shape: const LiquidRoundedSuperellipse(
                                borderRadius: 27,
                              ),
                              settings: LiquidGlassSettings(
                                thickness: 20,
                                blur: 4,
                                refractiveIndex: 1.15,
                                chromaticAberration: 0.15,
                                glassColor:
                                    (dark
                                            ? const Color(0xff1c1b1a)
                                            : Colors.white)
                                        .withValues(alpha: dark ? .80 : .88),
                              ),
                              child: CustomPaint(
                                painter: _TrackBorderPaint(scheme),
                              ),
                            ),
                          ),
                        ),

                        // LAYER 2: The Overhang Sliding Glass Droplet Lens (Height: 64, top: 3 -> Overhangs 5px top & bottom)
                        AnimatedBuilder(
                          animation: animation,
                          builder: (context, _) {
                            final p = position;
                            final x = center(p);
                            final lensWidth = math.min(slot + 10, 68.0);
                            const lensHeight = 64.0;
                            final stretch = quiet
                                ? 0.0
                                : (speed.abs() * Motion.navVelocityStretch)
                                      .clamp(0.0, Motion.navMaxStretch);
                            final pinch = quiet ? 0.0 : stretch * 3.8;
                            final press = pressed != null
                                ? lens.value.clamp(0.0, 1.0)
                                : 0.0;
                            final expansion = quiet
                                ? 1.0
                                : 1 + Motion.navPressExpansion * press;
                            final t = navPillHideOnScroll
                                ? 0.0
                                : collapse.value.clamp(0.0, 1.0);
                            final leftPos =
                                x - lensWidth / 2 + (width / 2 - x) * t;

                            return Positioned(
                              left: leftPos,
                              top: 3,
                              width: lensWidth,
                              height: lensHeight,
                              child: Transform.scale(
                                scaleX:
                                    (1 + stretch * 0.35) * expansion * (1 - t),
                                scaleY:
                                    (1 - stretch * 0.15) * expansion * (1 - t),
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(32),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(
                                          alpha: dark ? .35 : .14,
                                        ),
                                        blurRadius: 14,
                                        offset: const Offset(0, 4),
                                        spreadRadius: -2,
                                      ),
                                    ],
                                  ),
                                  child: AdaptiveGlass(
                                    useOwnLayer: true,
                                    shape: const LiquidRoundedSuperellipse(
                                      borderRadius: 32,
                                    ),
                                    settings: LiquidGlassSettings(
                                      thickness: 28,
                                      blur: 5,
                                      refractiveIndex: 1.28,
                                      chromaticAberration: 0.35,
                                      glassColor:
                                          (dark
                                                  ? const Color(0xff2d2b27)
                                                  : const Color(0xfff7f6f4))
                                              .withValues(
                                                alpha: dark ? .55 : .78,
                                              ),
                                    ),
                                    child: CustomPaint(
                                      painter: _LensPrismPainter(
                                        dark: dark,
                                        pinch: pinch,
                                        press: press,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),

                        // LAYER 3: The Interactive Two-Tier Tab Controls
                        for (var i = 0; i < slots; i++)
                          Positioned(
                            left: 6 + i * slot,
                            top: 3,
                            width: slot,
                            height: 64,
                            child: control(i, scheme, animation),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget control(int physicalSlot, ColorScheme scheme, Listenable animation) {
    final logicalSlot = rtl ? slots - 1 - physicalSlot : physicalSlot;
    final index = logicalSlot;
    final item = widget.items[index];
    final key = index;
    final dark = scheme.brightness == Brightness.dark;
    void activate() {
      if (minimized) {
        expand();
        return;
      }
      select(index);
    }

    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final t = navPillHideOnScroll ? 0.0 : collapse.value.clamp(0.0, 1.0);
        final selected = index == active;
        final shown = !minimized || selected;
        final scale =
            (selected ? 1.0 : 1 - t) *
            (quiet || pressed != key
                ? 1
                : 1 - .14 * lens.value.clamp(0.0, 1.0));
        final navInk = dark ? const Color(0xfff1efe9) : const Color(0xff191817);
        final color = item.enabled ? navInk : navInk.withValues(alpha: .38);

        final actions = <CustomSemanticsAction, VoidCallback>{
          for (var j = 0; j < count; j++)
            if (widget.items[j].enabled)
              CustomSemanticsAction(
                label: 'Switch to ${widget.items[j].label}',
              ): () =>
                  select(j),
          if (minimized)
            const CustomSemanticsAction(label: 'Expand navigation'): expand,
        };

        return ExcludeFocus(
          excluding: !shown,
          child: ExcludeSemantics(
            excluding: !shown,
            child: IgnorePointer(
              ignoring: !shown,
              child: Transform.translate(
                offset: Offset(
                  (width / 2 - (6 + (physicalSlot + .5) * slot)) * t,
                  0,
                ),
                child: Semantics(
                  button: true,
                  selected: selected,
                  enabled: item.enabled,
                  label: item.label,
                  sortKey: OrdinalSortKey(logicalSlot.toDouble()),
                  onTap: activate,
                  customSemanticsActions: actions,
                  child: FocusTraversalOrder(
                    order: NumericFocusOrder(logicalSlot.toDouble()),
                    child: Listener(
                      onPointerDown: (_) {
                        if (item.enabled) press(key);
                      },
                      onPointerUp: (_) => press(null),
                      onPointerCancel: (_) => press(null),
                      child: ExcludeSemantics(
                        child: TextButton(
                          key: ValueKey('nav-$index'),
                          style: TextButton.styleFrom(
                            padding: EdgeInsets.zero,
                            minimumSize: const Size(48, 54),
                            overlayColor: Colors.transparent,
                            splashFactory: NoSplash.splashFactory,
                          ),
                          onPressed: item.enabled ? activate : null,
                          child: Transform.scale(
                            scale: scale,
                            child: Stack(
                              clipBehavior: Clip.none,
                              alignment: Alignment.center,
                              children: [
                                AnimatedSwitcher(
                                  duration: quiet
                                      ? Duration.zero
                                      : const Duration(milliseconds: 140),
                                  transitionBuilder: (child, animation) =>
                                      FadeTransition(
                                        opacity: animation,
                                        child: child,
                                      ),
                                  child: AppIcon(
                                    selected || pressed == key
                                        ? item.activeIcon
                                        : item.icon,
                                    key: ValueKey(
                                      '${item.id}-${selected || pressed == key}',
                                    ),
                                    size: item.size,
                                    color: color,
                                  ),
                                ),
                                if (item.badge && t == 0)
                                  Positioned(
                                    top: -5,
                                    right: -5,
                                    child: Container(
                                      width: 7,
                                      height: 7,
                                      decoration: BoxDecoration(
                                        color: scheme.error,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                  ),
                              ],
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
      },
    );
  }
}

/// Border and upper rim highlight for the outer dock track.
class _TrackBorderPaint extends CustomPainter {
  final ColorScheme scheme;
  _TrackBorderPaint(this.scheme);

  @override
  void paint(Canvas canvas, Size size) {
    final dark = scheme.brightness == Brightness.dark;
    final rect = Offset.zero & size;
    final shape = RRect.fromRectAndRadius(
      rect.deflate(.5),
      const Radius.circular(27),
    );
    canvas.drawRRect(
      shape,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: dark ? .18 : .24),
            Colors.black.withValues(alpha: .06),
          ],
        ).createShader(rect),
    );
    canvas.drawLine(
      Offset(rect.left + 24, rect.top + 1),
      Offset(rect.right - 24, rect.top + 1),
      Paint()
        ..strokeWidth = 1
        ..color = Colors.white.withValues(alpha: dark ? .18 : .24),
    );
  }

  @override
  bool shouldRepaint(_TrackBorderPaint old) => old.scheme != scheme;
}

/// Prismatic caustics, chromatic aberration rim, and 3D specular highlights for the sliding glass droplet.
class _LensPrismPainter extends CustomPainter {
  final bool dark;
  final double pinch;
  final double press;

  _LensPrismPainter({
    required this.dark,
    required this.pinch,
    required this.press,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width / 2;
    final h = size.height / 2;
    final r = math.min(w, h);
    final rect = Offset.zero & size;

    final Path lensPath = Path();
    if (pinch < 0.4) {
      lensPath.addRRect(RRect.fromRectAndRadius(rect, Radius.circular(r)));
    } else {
      lensPath.moveTo(r, 0);
      lensPath.quadraticBezierTo(w, pinch, size.width - r, 0);
      lensPath.arcToPoint(Offset(size.width, h), radius: Radius.circular(r));
      lensPath.arcToPoint(
        Offset(size.width - r, size.height),
        radius: Radius.circular(r),
      );
      lensPath.quadraticBezierTo(w, size.height - pinch, r, size.height);
      lensPath.arcToPoint(Offset(0, h), radius: Radius.circular(r));
      lensPath.arcToPoint(Offset(r, 0), radius: Radius.circular(r));
      lensPath.close();
    }

    // 1. Soft porcelain glass fill
    canvas.drawPath(
      lensPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: dark ? .22 : .92),
            (dark ? const Color(0xff2d2b27) : const Color(0xfff7f6f4))
                .withValues(alpha: dark ? .55 : .78),
          ],
        ).createShader(rect),
    );

    // 2. Upper Meniscus Chromatic Spectral Rim (Cyan / Pure Specular White / Sky Blue)
    final topArc = Path()
      ..moveTo(size.width * 0.15, 1.5)
      ..quadraticBezierTo(
        size.width * 0.5,
        1.5 + pinch,
        size.width * 0.85,
        1.5,
      );
    canvas.drawPath(
      topArc,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..shader = const LinearGradient(
          colors: [
            Color(0x0000E5FF),
            Color(0xBB00E5FF), // Cyan chromatic aberration
            Colors.white, // Pure specular light peak
            Color(0xBB64D2FF), // Sky blue
            Color(0x0064D2FF),
          ],
          stops: [0.0, 0.25, 0.5, 0.75, 1.0],
        ).createShader(rect),
    );

    // 3. Lower Meniscus Caustic Rim (Magenta / Warm Amber)
    final bottomArc = Path()
      ..moveTo(size.width * 0.18, size.height - 1.5)
      ..quadraticBezierTo(
        size.width * 0.5,
        size.height - 1.5 - pinch,
        size.width * 0.82,
        size.height - 1.5,
      );
    canvas.drawPath(
      bottomArc,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..shader = const LinearGradient(
          colors: [
            Color(0x00FF2A6D),
            Color(0x99FF2A6D), // Magenta chromatic halo
            Color(0x99FF9E00), // Luminous amber caustic
            Color(0x00FF9E00),
          ],
          stops: [0.0, 0.3, 0.7, 1.0],
        ).createShader(rect),
    );

    // 4. Subtle 3D Glass Boundary Stroke
    canvas.drawPath(
      lensPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = (dark ? Colors.white : Colors.black).withValues(
          alpha: dark ? .16 : .08,
        ),
    );

    // 5. Dynamic Press Reaction Bloom
    if (press > 0) {
      canvas.drawPath(
        lensPath,
        Paint()
          ..color = Colors.white.withValues(alpha: press * (dark ? .10 : .25)),
      );
    }
  }

  @override
  bool shouldRepaint(_LensPrismPainter old) =>
      old.dark != dark || old.pinch != pinch || old.press != press;
}
