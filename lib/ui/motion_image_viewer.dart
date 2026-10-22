import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../core/models.dart';
import '../core/library_store.dart';
import 'design.dart';

class ImageViewerPage extends StatefulWidget {
  final LibraryStore store;
  final MaterialItem item;
  final List<MaterialItem>? peers;
  const ImageViewerPage({
    super.key,
    required this.store,
    required this.item,
    this.peers,
  });
  @override
  State<ImageViewerPage> createState() => _ImageViewerPageState();
}

class _ImageViewerPageState extends State<ImageViewerPage> {
  final transform = TransformationController();
  @override
  void dispose() {
    transform.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.item.title)),
    body: MotionImageViewer(
      store: widget.store,
      item: widget.item,
      peers: widget.peers,
      controller: transform,
      onDismiss: () => Navigator.pop(context),
    ),
    bottomNavigationBar: SafeArea(
      child: PressScale(
        child: TextButton(
          onPressed: () => transform.value = Matrix4.identity(),
          child: const Text('Fit'),
        ),
      ),
    ),
  );
}

/// One scale recognizer owns pinch, pan, Fit-only paging and dismissal.
/// This avoids installing competing horizontal/vertical drags over a viewer.
class MotionImageViewer extends StatefulWidget {
  final LibraryStore store;
  final MaterialItem item;
  final TransformationController controller;
  final ValueChanged<MaterialItem>? onChanged;
  final VoidCallback onDismiss;
  final VoidCallback? onToggleChrome, onInteraction;
  final List<MaterialItem>? peers;
  const MotionImageViewer({
    super.key,
    required this.store,
    required this.item,
    required this.controller,
    required this.onDismiss,
    this.onChanged,
    this.peers,
    this.onToggleChrome,
    this.onInteraction,
  });
  @override
  State<MotionImageViewer> createState() => _MotionImageViewerState();
}

class _MotionImageViewerState extends State<MotionImageViewer>
    with TickerProviderStateMixin {
  late MaterialItem current = widget.item;
  List<MaterialItem> images = [];
  late final settle = AnimationController.unbounded(vsync: this);
  late final zoom = AnimationController.unbounded(vsync: this, value: 1);
  late final paging = AnimationController.unbounded(vsync: this);
  int pageEpoch = 0;
  Offset dragOrigin = Offset.zero;
  Matrix4 start = Matrix4.identity();
  Matrix4? zoomFrom, zoomTo;
  final displacementNotifier = ValueNotifier<Offset>(Offset.zero);
  Offset get displacement => displacementNotifier.value;
  set displacement(Offset value) => displacementNotifier.value = value;
  Offset startFocal = Offset.zero;

  bool fitStart = true, edgeStart = false, pinching = false;
  int intent = 0; // 1 pan, 2 image page, 3 dismiss
  double width = 1;
  @override
  void initState() {
    super.initState();
    zoom.addListener(zoomTick);
    load();
  }

  Future<void> load() async {
    final peers =
        widget.peers ??
        await widget.store.materials(
          subjectId: current.subjectId,
          type: 'image',
          limit: 1000,
          verifyFiles: false,
        );
    if (mounted) setState(() => images = peers);
  }

  void zoomTick() {
    if (zoomFrom != null && zoomTo != null) {
      widget.controller.value = Matrix4Tween(
        begin: zoomFrom,
        end: zoomTo,
      ).lerp(zoom.value);
    }
  }

  void zoomToMatrix(Matrix4 target) {
    if (Motion.reduced(context)) {
      widget.controller.value = target;
      return;
    }
    zoomFrom = widget.controller.value.clone();
    zoomTo = target;
    zoom.value = 0;
    zoom.animateWith(Motion.simulation(0, 1, 0, Motion.smooth));
  }

  Future<void> change(int delta, [double velocity = 0]) async {
    final i = images.indexWhere((e) => e.id == current.id), next = i + delta;
    if (next < 0 || next >= images.length) {
      settlePage(0, velocity);
      return;
    }
    final token = ++pageEpoch;
    intent = 2;
    final target = -delta * width;
    await settlePage(target, velocity);
    if (!mounted || token != pageEpoch) return;
    setState(() {
      current = images[next];
      displacement = Offset.zero;
      paging.value = 0;
      settle.value = 0;
      widget.controller.value = Matrix4.identity();
    });
    widget.onChanged?.call(current);
  }

  Future<void> settlePage(double target, double velocity) =>
      Motion.reduced(context)
      ? paging.animateTo(target, duration: Motion.fast, curve: Motion.easeOut)
      : paging.animateWith(
          Motion.simulation(paging.value, target, velocity, Motion.smooth),
        );

  void bounce([double v = 0]) {
    settle.value = 1;
    settle.animateWith(Motion.simulation(1, 0, v, Motion.imageDismissSpring));
  }

  @override
  void dispose() {
    displacementNotifier.dispose();
    settle.dispose();
    zoom.dispose();
    paging.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      width = c.maxWidth;
      final index = images.indexWhere((e) => e.id == current.id);
      Widget image(MaterialItem item, {bool hero = false}) {
        final content = Image(
          image: boundedImage(widget.store.fileFor(item.fileId!)),
          semanticLabel: item.title,
          errorBuilder: (context, error, stack) =>
              const Text('This image could not open.'),
        );
        return Center(
          child: hero
              ? SharedElement(tag: 'image:${item.id}', child: content)
              : content,
        );
      }

      return Stack(
        fit: StackFit.expand,
        children: [
          AnimatedBuilder(
            animation: Listenable.merge([settle, displacementNotifier]),
            builder: (context, _) {
              final curProgress = intent == 3
                  ? (displacement.dy / c.maxHeight).clamp(0.0, 1.0)
                  : 0.0;
              return IgnorePointer(
                child: ColoredBox(
                  color: Theme.of(context).colorScheme.surface.withValues(
                    alpha: (1 - curProgress * settle.value).clamp(0.0, 1.0),
                  ),
                ),
              );
            },
          ),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onToggleChrome,
            onDoubleTap: () {
              final target = widget.controller.value.getMaxScaleOnAxis() > 1.01
                  ? Matrix4.identity()
                  : (Matrix4.identity()
                      ..translateByDouble(
                        -c.maxWidth * .5,
                        -c.maxHeight * .5,
                        0,
                        1,
                      )
                      ..scaleByDouble(2, 2, 1, 1));
              zoomToMatrix(target);
            },
            onScaleStart: (d) {
              widget.onInteraction?.call();
              zoom.stop();
              settle.stop();
              paging.stop();
              pageEpoch++;
              dragOrigin = Offset(paging.value, displacement.dy);
              start = widget.controller.value.clone();
              startFocal = d.localFocalPoint;
              fitStart = start.getMaxScaleOnAxis() <= 1.01;
              pinching = false;
              intent = 0;
              edgeStart =
                  d.focalPoint.dx < Motion.edge ||
                  d.focalPoint.dx >
                      MediaQuery.sizeOf(context).width - Motion.edge;
              displacement = Offset(paging.value, displacement.dy);
              settle.value = 1;
            },
            onScaleUpdate: (d) {
              if (d.pointerCount > 1 || pinching || !fitStart) {
                pinching = pinching || d.pointerCount > 1;
                intent = 1;
                final original = start.getMaxScaleOnAxis();
                final raw = original * d.scale;
                final bounded = raw.clamp(1.0, 6.0);
                final scale = bounded + Motion.rubberBand(raw - bounded, 2);
                final movement = d.localFocalPoint - startFocal;
                widget.controller.value = Matrix4.identity()
                  ..translateByDouble(
                    d.localFocalPoint.dx,
                    d.localFocalPoint.dy,
                    0,
                    1,
                  )
                  ..scaleByDouble(scale / original, scale / original, 1, 1)
                  ..translateByDouble(-startFocal.dx, -startFocal.dy, 0, 1)
                  ..multiply(start);
                if (!pinching && movement.distance > 0) {
                  /* focal transform already carries 1:1 pan */
                }
              } else if (!edgeStart) {
                final distance = d.localFocalPoint - startFocal + dragOrigin;
                if (intent == 0 && distance.distance >= Motion.intent) {
                  intent = distance.dy.abs() > distance.dx.abs() * Motion.angle
                      ? 3
                      : 2;
                }
                if (intent == 2) {
                  final i = images.indexWhere((e) => e.id == current.id);
                  final boundary =
                      (distance.dx > 0 && i <= 0) ||
                      (distance.dx < 0 && i >= images.length - 1);
                  displacement = Offset(
                    boundary
                        ? Motion.rubberBand(distance.dx, width)
                        : distance.dx,
                    0,
                  );
                  paging.value = displacement.dx;
                } else if (intent == 3) {
                  displacement = Offset(
                    distance.dx * .15,
                    math.max(0, distance.dy),
                  );
                }
              }
            },
            onScaleEnd: (d) {
              if (intent == 1) {
                final scale = widget.controller.value.getMaxScaleOnAxis();
                if (scale < 1 || scale > 6) {
                  zoomToMatrix(
                    Matrix4.diagonal3Values(
                      scale.clamp(1, 6),
                      scale.clamp(1, 6),
                      1,
                    ),
                  );
                }
              } else if (intent == 2) {
                final v = d.velocity.pixelsPerSecond.dx;
                if (v.abs() > Motion.flick ||
                    displacement.dx.abs() > width * Motion.pageCommit) {
                  change(
                    (paging.value + v * Motion.projection) > 0 ? -1 : 1,
                    v,
                  );
                } else {
                  settlePage(0, v);
                }
              } else if (intent == 3) {
                if (displacement.dy > c.maxHeight * .2 ||
                    d.velocity.pixelsPerSecond.dy > Motion.flick) {
                  widget.onDismiss();
                } else {
                  bounce(-d.velocity.pixelsPerSecond.dy / c.maxHeight);
                }
              }
            },
            child: AnimatedBuilder(
              animation: Listenable.merge([
                widget.controller,
                paging,
                settle,
                displacementNotifier,
              ]),
              builder: (context, _) {
                final curDisplacement = displacement;
                final curProgress = intent == 3
                    ? (curDisplacement.dy / c.maxHeight).clamp(0.0, 1.0)
                    : 0.0;
                final drag = curDisplacement * settle.value;
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    if (fitStart && index >= 0)
                      for (final delta in [-1, 1])
                        if (index + delta >= 0 && index + delta < images.length)
                          Transform.translate(
                            offset: Offset(delta * width + paging.value, 0),
                            child: image(images[index + delta]),
                          ),
                    Transform.translate(
                      offset: intent == 2 ? Offset(paging.value, 0) : drag,
                      child: Transform.scale(
                        scale: Motion.reduced(context)
                            ? 1
                            : 1 - curProgress * .15 * settle.value,
                        child: Transform(
                          transform: widget.controller.value,
                          child: image(current, hero: true),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          if (images.length > 1)
            Positioned(
              left: 24,
              right: 24,
              bottom: 8,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AppIconButton(
                    icon: AppIcons.chevronLeft,
                    mirrorInRtl: true,
                    semanticLabel: 'Previous screenshot',
                    onPressed: index > 0 ? () => change(-1) : null,
                  ),
                  Text('${index + 1} / ${images.length}'),
                  AppIconButton(
                    icon: AppIcons.chevronRight,
                    mirrorInRtl: true,
                    semanticLabel: 'Next screenshot',
                    onPressed: index < images.length - 1
                        ? () => change(1)
                        : null,
                  ),
                ],
              ),
            ),
        ],
      );
    },
  );
}
