import 'package:flutter/material.dart';
import '../core/indexer.dart';
import '../core/library_store.dart';
import 'design.dart';
import 'library_shell.dart';
import 'opening.dart';

/// Cold-launch host. Presents the intact Studli mark and wordmark over an
/// opaque paper sheet while the store and indexer initialise, then carries the
/// mark into the real Library header and dissolves the sheet. The shell is
/// mounted and fully visible underneath the whole time, so the interface is
/// never wrapped in an animating opacity layer that would force it to
/// re-composite every frame.
class ColdLaunch extends StatefulWidget {
  final LibraryStore? store;
  final LibraryIndexer? indexer;
  const ColdLaunch({super.key, this.store, this.indexer});
  @override
  State<ColdLaunch> createState() => _ColdLaunchState();
}

enum _Phase { brand, handoff, fading, done }

class _ColdLaunchState extends State<ColdLaunch> with TickerProviderStateMixin {
  final _brandKey = GlobalKey();
  _Phase _phase = _Phase.brand;
  bool _ready = false;
  bool _reduced = false;
  bool _entranceStarted = false;
  bool _handoffBegun = false;
  Rect? _brandRect;
  Rect? _headerRect;
  late final AnimationController _entrance;
  late final AnimationController _handoff;
  late final AnimationController _veil;

  @override
  void initState() {
    super.initState();
    _entrance = AnimationController(vsync: this, duration: Motion.launchBrand);
    _handoff = AnimationController(vsync: this, duration: Motion.launchHandoff);
    _veil = AnimationController(vsync: this, duration: Motion.handoff);
    _entrance.addStatusListener((status) {
      if (status == AnimationStatus.completed) _maybeStartHandoff();
    });
    _handoff.addStatusListener((status) {
      if (status == AnimationStatus.completed) _afterHandoff();
    });
    _veil.addStatusListener((status) {
      if (status == AnimationStatus.completed) _finish();
    });
    _ready = widget.store != null && widget.indexer != null;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = Motion.reduced(context);
    if (_ready) {
      if (_handoffBegun) return;
      _handoffBegun = true;
      if (_reduced) {
        _finish();
      } else {
        // Already initialised (or a host test): skip the brand beat and go
        // straight to the handoff once the header has been measured.
        _entrance.value = 1;
        HeaderMonogram.reveal.value = 0;
        WidgetsBinding.instance.addPostFrameCallback((_) => _beginHandoff());
      }
    } else if (!_entranceStarted && !_reduced) {
      _entranceStarted = true;
      _entrance.forward();
    }
  }

  @override
  void didUpdateWidget(ColdLaunch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_ready && widget.store != null && widget.indexer != null) {
      _ready = true;
      _maybeStartHandoff();
    }
  }

  void _maybeStartHandoff() {
    if (!_ready || _phase != _Phase.brand) return;
    if (!_reduced && _entrance.status != AnimationStatus.completed) return;
    _beginHandoff();
  }

  void _beginHandoff() {
    if (!mounted || _phase != _Phase.brand) return;
    if (_reduced) {
      _finish();
      return;
    }
    HeaderMonogram.reveal.value = 0;
    setState(() => _phase = _Phase.handoff);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _phase != _Phase.handoff) return;
      _measure();
      _handoff.forward(from: 0);
    });
  }

  void _measure() {
    final brand = _brandKey.currentContext?.findRenderObject();
    final header = HeaderMonogram.headerKey.currentContext?.findRenderObject();
    if (brand is RenderBox && brand.hasSize) {
      _brandRect = brand.localToGlobal(Offset.zero) & brand.size;
    }
    if (header is RenderBox && header.hasSize) {
      _headerRect = header.localToGlobal(Offset.zero) & header.size;
    }
  }

  /// The mark has landed in the header slot. Reveal the real header mark and
  /// dissolve the paper sheet, so the handoff ends with the live header instead
  /// of a copy of it.
  void _afterHandoff() {
    if (!mounted || _phase != _Phase.handoff) return;
    HeaderMonogram.reveal.value = 1;
    if (_reduced) {
      _finish();
      return;
    }
    setState(() => _phase = _Phase.fading);
    _veil.forward(from: 0);
  }

  void _finish() {
    if (!mounted || _phase == _Phase.done) return;
    HeaderMonogram.reveal.value = 1;
    setState(() => _phase = _Phase.done);
  }

  @override
  void dispose() {
    _entrance.dispose();
    _handoff.dispose();
    _veil.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Theme.of(context).colorScheme.surface,
    // The shell owns keyboard avoidance: it hides its floating chrome on a
    // real inset and reserves that room in list padding. Letting this outer
    // Scaffold consume the inset made the shell see zero and guess from focus.
    resizeToAvoidBottomInset: false,
    body: Stack(
      children: [
        if (_ready)
          LibraryShell(store: widget.store!, indexer: widget.indexer!),
        if (_phase != _Phase.done) Positioned.fill(child: _brandLayer()),
      ],
    ),
  );

  Widget _brandLayer() => AnimatedBuilder(
    animation: _veil,
    builder: (context, child) =>
        Opacity(opacity: 1 - _veil.value.clamp(0.0, 1.0), child: child),
    child: ColoredBox(
      color: Theme.of(context).colorScheme.surface,
      child: IgnorePointer(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedBuilder(
                animation: Listenable.merge([_entrance, _handoff]),
                child: KeyedSubtree(
                  key: _brandKey,
                  child: const StudliMark(size: 160),
                ),
                builder: (context, child) {
                  final e = _reduced
                      ? 1.0
                      : Motion.easeOut.transform(
                          _entrance.value.clamp(0.0, 1.0),
                        );
                  var offset = Offset(0, 6 * (1 - e));
                  var scale = 1.0;
                  var opacity = e;
                  if (_phase != _Phase.brand) {
                    final t = Motion.easeOut.transform(
                      _handoff.value.clamp(0.0, 1.0),
                    );
                    if (_brandRect != null && _headerRect != null) {
                      offset += (_headerRect!.center - _brandRect!.center) * t;
                      scale =
                          1 + (_headerRect!.width / _brandRect!.width - 1) * t;
                    } else {
                      // No header slot (first-run onboarding): dissolve in place.
                      opacity *= 1 - t;
                    }
                  }
                  return Opacity(
                    opacity: opacity,
                    child: Transform.translate(
                      offset: offset,
                      child: Transform.scale(
                        scale: scale,
                        alignment: Alignment.center,
                        child: child,
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 18),
              AnimatedBuilder(
                animation: _handoff,
                builder: (context, child) {
                  final t = const Interval(
                    0.0,
                    0.6,
                    curve: Curves.easeIn,
                  ).transform(_handoff.value.clamp(0.0, 1.0));
                  return Opacity(
                    opacity: 1 - t,
                    child: Transform.translate(
                      offset: Offset(0, -4 * t),
                      child: child,
                    ),
                  );
                },
                child: Text(
                  'studli',
                  style: TextStyle(
                    fontFamily: 'Cabinet Grotesk',
                    fontSize: 44,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1.2,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
