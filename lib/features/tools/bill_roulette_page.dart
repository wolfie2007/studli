import 'dart:math';
import 'package:flutter/material.dart';
import '../../ui/design.dart';
import '../../ui/interaction_sounds.dart';
import 'roulette_logic.dart';
import 'roulette_wheel.dart';
import 'tool_surfaces.dart';

class BillRoulettePage extends StatefulWidget {
  const BillRoulettePage({super.key, this.random});
  final Random? random;
  @override
  State<BillRoulettePage> createState() => _BillRoulettePageState();
}

class _BillRoulettePageState extends State<BillRoulettePage>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final Random _random = widget.random ?? Random.secure();
  late final _spin =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 3600),
      )..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted && _draw != null) {
          setState(() {
            _rotation = _end % (2 * pi);
            _spinning = false;
          });
          if (_foreground) {
            Haptics.drop(context);
            InteractionSounds.play('result');
          }
        }
      });
  List<String> _players = ['Player 1', 'Player 2', 'Player 3'];
  RouletteDraw<String>? _draw;
  bool _spinning = false;
  bool _editing = false;
  bool _foreground = true;
  int? _lastSegment;
  double _rotation = 0, _begin = 0, _end = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    InteractionSounds.prepare();
    _spin.addListener(_tickSound);
  }

  void _tickSound() {
    if (!_spinning || !_foreground || _draw == null) return;
    final angle =
        _begin + (_end - _begin) * Curves.easeOutCubic.transform(_spin.value);
    final segment = (angle / (2 * pi / _draw!.participants.length)).floor();
    if (_lastSegment != null && segment != _lastSegment) {
      InteractionSounds.play('tick');
    }
    _lastSegment = segment;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _spin.removeListener(_tickSound);
    _spin.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (!_foreground && _spinning) _spin.value = 1;
  }

  Future<void> _editPlayers() async {
    if (_spinning || _editing) return;
    _editing = true;
    final controller = TextEditingController(text: _players.join('\n'));
    String? error;
    try {
      final names = await sheet<List<String>>(
        context,
        StatefulBuilder(
          builder: (context, update) {
            void save() {
              try {
                Navigator.pop(context, rouletteNames(controller.text));
              } on FormatException catch (failure) {
                update(() => error = failure.message);
              }
            }

            return Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  sheetHeader(context, 'Players'),
                  TextField(
                    key: const ValueKey('roulette-names'),
                    controller: controller,
                    minLines: 3,
                    maxLines: 8,
                    maxLength: 1600,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      labelText: 'Names',
                      counterText: '',
                      errorText: error,
                      errorMaxLines: 3,
                    ),
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: save,
                    child: const Text('Save players'),
                  ),
                ],
              ),
            );
          },
        ),
      );
      if (mounted && names != null) {
        setState(() {
          _players = names;
          _draw = null;
          _rotation = 0;
        });
      }
    } finally {
      controller.dispose();
      _editing = false;
    }
  }

  void _startSpin() {
    if (_spinning || _editing) return;
    final draw = RouletteDraw.choose(_players, _random);
    setState(() {
      _draw = draw;
      _begin = _rotation;
      _end = rouletteLanding(
        _begin,
        draw.participants.length,
        draw.winnerIndex,
      );
      _spinning = true;
    });
    _lastSegment = null;
    Haptics.pickUp(context);
    if (Motion.reduced(context)) {
      _spin.value = 0;
      _spin.value = 1;
    } else {
      _spin.forward(from: 0);
    }
  }

  String get _winner {
    final draw = _draw!;
    return draw.participants.where((name) => name == draw.winner).length > 1
        ? '${draw.winner} (${draw.winnerIndex + 1})'
        : draw.winner;
  }

  Widget _playersButton() => Align(
    alignment: Alignment.center,
    child: TextButton(
      key: const ValueKey('roulette-edit-players'),
      onPressed: _spinning ? null : _editPlayers,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              '${_players.length} players',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          const SizedBox(width: 12),
          const AppIcon(AppIcons.edit, size: 20),
        ],
      ),
    ),
  );
  Widget _result() => Semantics(
    liveRegion: true,
    child: Text(
      _spinning
          ? 'Spinning…'
          : _draw == null
          ? ''
          : '$_winner pays',
      key: const ValueKey('roulette-result'),
      textAlign: TextAlign.center,
      style: Theme.of(context).textTheme.titleLarge,
    ),
  );
  Widget _button() => PressScale(
    child: FilledButton(
      onPressed: _spinning ? null : _startSpin,
      child: Text(_draw == null ? 'Spin wheel' : 'Spin again'),
    ),
  );
  Widget _board(double dimension) => SizedBox.square(
    dimension: dimension,
    child: AnimatedBuilder(
      animation: _spin,
      child: RouletteWheel(
        key: const ValueKey('roulette-wheel'),
        players: _players,
        textDirection: Directionality.of(context),
      ),
      builder: (context, wheel) {
        final angle = _spinning
            ? _begin +
                  (_end - _begin) * Curves.easeOutCubic.transform(_spin.value)
            : _rotation;
        return Stack(
          alignment: Alignment.center,
          children: [
            Positioned.fill(
              child: Transform.rotate(angle: angle, child: wheel),
            ),
            const Positioned(top: 0, child: _WheelPointer()),
            IgnorePointer(
              child: Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Theme.of(context).colorScheme.onSurface,
                    width: 3,
                  ),
                ),
                child: const Center(
                  child: SizedBox(
                    width: 8,
                    height: 8,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: accent,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Bill Roulette')),
    body: ToolStage(
      center: true,
      child: LayoutBuilder(
        builder: (context, bounds) {
          final size = MediaQuery.sizeOf(context);
          if (size.width > size.height) {
            final diameter = min(
              bounds.maxWidth * .50,
              size.height - 120,
            ).clamp(160.0, 430.0);
            return Row(
              children: [
                _board(diameter),
                const SizedBox(width: 20),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _playersButton(),
                      if (_draw != null) ...[
                        const SizedBox(height: 16),
                        _result(),
                      ],
                      const SizedBox(height: 20),
                      _button(),
                    ],
                  ),
                ),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _playersButton(),
              const SizedBox(height: 16),
              Center(child: _board(bounds.maxWidth.clamp(208.0, 430.0))),
              if (_draw != null) ...[const SizedBox(height: 28), _result()],
              const SizedBox(height: 20),
              _button(),
            ],
          );
        },
      ),
    ),
  );
}

class _WheelPointer extends StatelessWidget {
  const _WheelPointer();
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: const Size(28, 34),
      painter: _PointerPainter(Theme.of(context).colorScheme.onSurface),
    ),
  );
}

class _PointerPainter extends CustomPainter {
  const _PointerPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
      Path()
        ..moveTo(0, 0)
        ..lineTo(size.width, 0)
        ..lineTo(size.width / 2, size.height)
        ..close(),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_PointerPainter old) => old.color != color;
}
