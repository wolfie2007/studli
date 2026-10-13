import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderSliver;
import 'package:flutter/services.dart';

/// One native power subscription. Unknown power state fails closed for loops.
abstract final class AmbientMotion {
  static const channel = MethodChannel('studli/motion');
  static final allowed = ValueNotifier(false);
  static final _lifecycle = _MotionLifecycle();
  static bool _powerSaving = true, _initialized = false;
  static Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;
    WidgetsBinding.instance.addObserver(_lifecycle);
    channel.setMethodCallHandler((call) async {
      if (call.method == 'power') {
        _powerSaving = call.arguments != false;
        _update();
      }
    });
    await refresh();
  }

  static Future<void> refresh() async {
    try {
      _powerSaving = await channel.invokeMethod<bool>('powerSaving') ?? true;
    } catch (_) {
      _powerSaving = true;
    }
    _update();
  }

  static void _update() => allowed.value =
      !_powerSaving &&
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
}

class _MotionLifecycle extends WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    AmbientMotion._update();
    if (state == AppLifecycleState.resumed) AmbientMotion.refresh();
  }
}

/// A stepped clock only for visible ink. No offscreen polling timer survives.
/// Scroll position, route TickerMode, lifecycle and power changes wake it.
class LivingInk extends StatefulWidget {
  final Widget Function(BuildContext, double) builder;
  final bool enabled;
  final int framesPerSecond;
  const LivingInk({
    super.key,
    required this.builder,
    this.enabled = true,
    this.framesPerSecond = 3,
  });
  @override
  State<LivingInk> createState() => _LivingInkState();
}

class _LivingInkState extends State<LivingInk>
    with SingleTickerProviderStateMixin {
  late final AnimationController clock = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 3),
  )..addListener(tick);
  final phase = ValueNotifier(0.0);
  ScrollPosition? scroll;
  bool quiet = true, ticker = false, checking = false;
  int lastStep = -1;
  @override
  void initState() {
    super.initState();
    AmbientMotion.allowed.addListener(check);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    quiet = MediaQuery.disableAnimationsOf(context);
    ticker =
        TickerMode.valuesOf(context).enabled &&
        (ModalRoute.isCurrentOf(context) ?? true);
    final position = Scrollable.maybeOf(context)?.position;
    if (scroll != position) {
      scroll?.removeListener(check);
      scroll = position;
      scroll?.addListener(check);
    }
    check();
  }

  @override
  void didUpdateWidget(LivingInk oldWidget) {
    super.didUpdateWidget(oldWidget);
    check();
  }

  void check() {
    if (checking || !mounted) return;
    checking = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      checking = false;
      if (!mounted) return;
      final box = context.findRenderObject();
      final screen = Offset.zero & MediaQuery.sizeOf(context);
      var visible =
          box is RenderBox &&
          box.hasSize &&
          (box.localToGlobal(Offset.zero) & box.size).overlaps(screen);
      // A fully scrolled-away sliver can retain its last paint transform.
      // Its geometry is authoritative even if localToGlobal looks visible.
      RenderObject? ancestor = box;
      while (ancestor != null) {
        if (ancestor is RenderSliver &&
            !(ancestor.geometry?.visible ?? false)) {
          visible = false;
          break;
        }
        ancestor = ancestor.parent;
      }
      final run =
          widget.enabled &&
          !quiet &&
          ticker &&
          visible &&
          AmbientMotion.allowed.value;
      if (!run) {
        clock.stop();
        lastStep = -1;
        if (phase.value != 0) phase.value = 0;
      } else if (!clock.isAnimating) {
        clock.repeat();
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void tick() {
    final frames = widget.framesPerSecond.clamp(1, 60);
    final step = (clock.value * frames * 3).floor();
    if (step == lastStep) return;
    lastStep = step;
    phase.value = step / frames;
  }

  @override
  void dispose() {
    clock.dispose();
    phase.dispose();
    scroll?.removeListener(check);
    AmbientMotion.allowed.removeListener(check);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final art = RepaintBoundary(
      child: ValueListenableBuilder<double>(
        valueListenable: phase,
        builder: (context, value, _) => widget.builder(context, value),
      ),
    );
    if (scroll == null || quiet || !ticker || !AmbientMotion.allowed.value) {
      return art;
    }
    return ListenableBuilder(
      listenable: scroll!,
      child: art,
      builder: (context, child) => Transform.translate(
        offset: Offset(0, (-scroll!.pixels * .12).clamp(-32.0, 32.0)),
        child: child,
      ),
    );
  }
}
