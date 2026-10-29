import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../../core/library_store.dart';
import '../../core/platform_bridge.dart';
import '../../ui/design.dart';
import 'imposter_logic.dart';
import 'tool_surfaces.dart';

class ImposterGamePage extends StatefulWidget {
  const ImposterGamePage({super.key, required this.store, this.random});
  final LibraryStore store;
  final Random? random;

  @override
  State<ImposterGamePage> createState() => _ImposterGamePageState();
}

enum _Stage { setup, handoff, discussion, accusation, result }

class _ImposterGamePageState extends State<ImposterGamePage>
    with WidgetsBindingObserver {
  late final Random _random = widget.random ?? Random.secure();
  final List<String> _names = List.filled(12, '');
  int _count = 4;
  String? _category;
  String? _previousWord;
  final List<String> _recentWords = [];
  int? _accused;
  int _roundNumber = 0;
  ImposterRound? _round;
  _Stage _stage = _Stage.setup;
  int _player = 0;
  bool _revealed = false;
  bool _confirming = false;
  bool _privacyReady = false;
  bool _privacyFailed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final count = widget.store.settings['tools:imposter:count'];
    if (count is int) _count = count.clamp(3, 12);
    final category = widget.store.settings['tools:imposter:category'];
    if (category is String && imposterWords.containsKey(category)) {
      _category = category;
    }
    final savedNames = widget.store.settings['tools:imposter:names'];
    if (savedNames is List) {
      for (var i = 0; i < min(savedNames.length, _names.length); i++) {
        if (savedNames[i] is String) _names[i] = savedNames[i] as String;
      }
    }
    // Secure Android previews before a role can be displayed. Lifecycle hiding
    // is additional protection against timing of Android's task snapshot.
    unawaited(_protect());
  }

  Future<void> _protect() async {
    setState(() {
      _privacyFailed = false;
      _privacyReady = false;
    });
    try {
      await PlatformBridge.setToolPrivacy(true);
      if (mounted) setState(() => _privacyReady = true);
    } catch (_) {
      if (mounted) setState(() => _privacyFailed = true);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(
      PlatformBridge.setToolPrivacy(false).catchError((Object error) {
        // A failed clear leaves the window protected, which is the safe state.
      }),
    );
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed || !mounted) return;
    // No exit animation: outgoing secrets must leave pixels and semantics now.
    setState(() {
      _revealed = false;
      if (_stage == _Stage.result) _stage = _Stage.accusation;
    });
  }

  String _label(int index) => _names[index].trim().isEmpty
      ? 'Player ${index + 1}'
      : _names[index].trim();

  Future<void> _editNames([int? focusIndex]) async {
    final controllers = List.generate(
      _count,
      (i) => TextEditingController(text: _names[i]),
    );
    try {
      final names = await sheet<List<String>>(
        context,
        Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              sheetHeader(context, 'Player names'),
              for (var i = 0; i < controllers.length; i++) ...[
                TextField(
                  controller: controllers[i],
                  autofocus: focusIndex == i,
                  maxLength: 24,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    labelText: 'Player ${i + 1}',
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 12),
              ],
              PressScale(
                child: FilledButton(
                  onPressed: () => Navigator.pop(
                    context,
                    controllers.map((e) => e.text.trim()).toList(),
                  ),
                  child: const Text('Save names'),
                ),
              ),
            ],
          ),
        ),
      );
      if (names == null || !mounted) return;
      setState(() {
        for (var i = 0; i < names.length; i++) {
          _names[i] = names[i];
        }
      });
      await _saveSetup();
    } finally {
      for (final controller in controllers) {
        controller.dispose();
      }
    }
  }

  Future<void> _saveSetup() async {
    try {
      await widget.store.setSettings({
        'tools:imposter:count': _count,
        'tools:imposter:names': List<String>.of(_names),
        'tools:imposter:category': _category,
      }, notify: false);
    } catch (error) {
      if (mounted) {
        feedback(context, 'Names could not be saved; this round still works.');
      }
    }
  }

  void _start() {
    if (!_privacyReady) return;
    final round = ImposterRound.create(
      players: List.generate(_count, _label),
      random: _random,
      category: _category,
      previousWord: _previousWord,
      excludedWords: _recentWords,
    );
    setState(() {
      _round = round;
      _previousWord = round.word;
      _recentWords.add(round.word);
      if (_recentWords.length > 8) _recentWords.removeAt(0);
      _accused = null;
      _roundNumber++;
      _player = 0;
      _revealed = false;
      _stage = _Stage.handoff;
    });
    Haptics.pickUp(context);
    unawaited(_saveSetup());
  }

  void _hideAndPass() {
    Haptics.drop(context);
    setState(() {
      _revealed = false;
      if (_player + 1 < _round!.players.length) {
        _player++;
      } else {
        _stage = _Stage.discussion;
      }
    });
  }

  Future<void> _exit() async {
    if (_confirming) return;
    _confirming = true;
    // A confirmation is never drawn on top of a still-readable role.
    setState(() => _revealed = false);
    final leave = await studliDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('End this round?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep playing'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('End round'),
          ),
        ],
      ),
    );
    _confirming = false;
    if (!mounted || leave != true) return;
    setState(() {
      _stage = _Stage.setup;
      _round = null;
    });
    // Wait for PopScope to rebuild before intentionally exiting.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).pop();
    });
  }

  String _seatLabel(int index) {
    final players = _round?.players ?? List.generate(_count, _label);
    final name = players[index];
    return players.where((value) => value == name).length > 1
        ? '$name · ${index + 1}'
        : name;
  }

  Widget _action(String label, VoidCallback? action) => PressScale(
    child: FilledButton(onPressed: action, child: Text(label)),
  );

  Widget _setup() {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ToolPanel(
          child: Column(
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Text('Players', style: text.titleLarge),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AppIconButton(
                    icon: AppIcons.minus,
                    semanticLabel: 'Remove player',
                    onPressed: _count > 3
                        ? () {
                            setState(() => _count--);
                            Haptics.select(context);
                          }
                        : null,
                  ),
                  Semantics(
                    liveRegion: true,
                    label: '$_count players',
                    child: ExcludeSemantics(
                      child: Text('$_count', style: text.headlineLarge),
                    ),
                  ),
                  AppIconButton(
                    icon: AppIcons.add,
                    semanticLabel: 'Add player',
                    onPressed: _count < 12
                        ? () {
                            setState(() => _count++);
                            Haptics.select(context);
                          }
                        : null,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              for (var i = 0; i < _count; i++)
                ListTile(
                  key: ValueKey('edit-player-$i'),
                  contentPadding: EdgeInsets.zero,
                  leading: SeatBadge(i + 1),
                  title: Text(_label(i)),
                  onTap: () => _editNames(i),
                  trailing: const AppIcon(AppIcons.edit, size: 20),
                ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        Text('Words', style: text.titleMedium),
        const SizedBox(height: 12),
        ToolModes(
          labels: ['All', ...imposterWords.keys],
          selected: _category == null
              ? 0
              : imposterWords.keys.toList().indexOf(_category!) + 1,
          onChanged: (i) => setState(
            () =>
                _category = i == 0 ? null : imposterWords.keys.elementAt(i - 1),
          ),
        ),
        const SizedBox(height: 24),
        if (!_privacyReady) ...[
          if (_privacyFailed) ...[
            Text(
              'Privacy protection failed. Try again.',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            TextButton(
              onPressed: _protect,
              child: const Text('Retry protection'),
            ),
          ] else
            const Text('Securing roles…'),
          const SizedBox(height: 12),
        ],
      ],
    );
  }

  Widget _handoff() {
    final round = _round!;
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          label: 'Player ${_player + 1} of ${round.players.length}',
          child: ExcludeSemantics(
            child: Row(
              children: [
                for (var i = 0; i < round.players.length; i++)
                  Expanded(
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      height: 3,
                      color: i <= _player ? colors.primary : colors.outline,
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 28),
        Text(
          _seatLabel(_player),
          textAlign: TextAlign.center,
          style: text.headlineLarge,
        ),
        const SizedBox(height: 24),
        ToolPanel(
          key: const ValueKey('imposter-role-card'),
          selected: _revealed,
          padding: 28,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 210),
            child: Center(
              // Secrets are removed immediately. Never cross-fade an outgoing role.
              child: _revealed
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const AppIcon(AppIcons.eye, size: 28),
                        const SizedBox(height: 24),
                        Text(
                          round.roleFor(_player),
                          key: const ValueKey('imposter-secret'),
                          textAlign: TextAlign.center,
                          style: text.headlineLarge,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          _player == round.imposterIndex
                              ? 'You do not know the word.'
                              : round.category,
                          textAlign: TextAlign.center,
                        ),
                      ],
                    )
                  : _GameSeal(color: colors.onSurface),
            ),
          ),
        ),
        const SizedBox(height: 24),
        _action(
          _revealed ? 'Hide & pass' : 'Reveal role',
          _revealed
              ? _hideAndPass
              : () {
                  if (!_privacyReady) return;
                  setState(() => _revealed = true);
                  Haptics.pickUp(context);
                },
        ),
        if (!_revealed) ...[
          const SizedBox(height: 12),
          const Text(
            'Only this player should look.',
            textAlign: TextAlign.center,
          ),
        ],
      ],
    );
  }

  Widget _discussion() {
    final text = Theme.of(context).textTheme;
    final starter = (_roundNumber - 1) % _round!.players.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Discuss', textAlign: TextAlign.center, style: text.headlineLarge),
        const SizedBox(height: 28),
        ToolPanel(
          child: Column(
            children: [
              SeatBadge(starter + 1),
              const SizedBox(height: 16),
              Text(
                '${_seatLabel(starter)} starts',
                textAlign: TextAlign.center,
                style: text.titleLarge,
              ),
              const SizedBox(height: 12),
              const Text(
                'Give clues without saying the word.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
        const SizedBox(height: 28),
        _action(
          'Choose suspect',
          () => setState(() => _stage = _Stage.accusation),
        ),
      ],
    );
  }

  Widget _accusation() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Choose suspect', style: Theme.of(context).textTheme.headlineLarge),
      const SizedBox(height: 24),
      for (var i = 0; i < _round!.players.length; i++) ...[
        ToolPanel(
          selected: _accused == i,
          padding: 4,
          child: Semantics(
            selected: _accused == i,
            child: ListTile(
              key: ValueKey('suspect-$i'),
              leading: SeatBadge(i + 1, selected: _accused == i),
              title: Text(_seatLabel(i)),
              trailing: _accused == i ? const AppIcon(AppIcons.done) : null,
              onTap: () {
                setState(() => _accused = i);
                Haptics.select(context);
              },
            ),
          ),
        ),
        const SizedBox(height: 8),
      ],
      const SizedBox(height: 16),
      _action(
        'Reveal result',
        _accused == null
            ? null
            : () {
                setState(() => _stage = _Stage.result);
                Haptics.drop(context);
              },
      ),
      TextButton(
        onPressed: () => setState(() => _stage = _Stage.discussion),
        child: const Text('Keep discussing'),
      ),
    ],
  );

  Widget _result() {
    final round = _round!;
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          _accused == round.imposterIndex
              ? 'Imposter caught'
              : 'Imposter escaped',
          textAlign: TextAlign.center,
          style: text.headlineLarge,
        ),
        const SizedBox(height: 28),
        ToolPanel(
          child: Column(
            children: [
              SeatBadge(round.imposterIndex + 1, selected: true),
              const SizedBox(height: 16),
              Text(
                _seatLabel(round.imposterIndex),
                textAlign: TextAlign.center,
                style: text.headlineMedium,
              ),
              const SizedBox(height: 24),
              const Divider(),
              const SizedBox(height: 24),
              Text(
                round.word,
                textAlign: TextAlign.center,
                style: text.titleLarge,
              ),
            ],
          ),
        ),
        const SizedBox(height: 28),
        _action('Next round', _start),
        TextButton(
          onPressed: () => setState(() {
            _round = null;
            _stage = _Stage.setup;
          }),
          child: const Text('Change players'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _stage == _Stage.setup || _stage == _Stage.result,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) unawaited(_exit());
    },
    child: Scaffold(
      appBar: AppBar(title: const Text('Imposter Game')),
      bottomNavigationBar: _stage == _Stage.setup
          ? SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
                child: _action('Start round', _privacyReady ? _start : null),
              ),
            )
          : null,
      body: ToolStage(
        key: ValueKey('$_stage-$_player-$_revealed'),
        center:
            _stage == _Stage.handoff ||
            _stage == _Stage.discussion ||
            _stage == _Stage.result,
        child: switch (_stage) {
          _Stage.setup => _setup(),
          _Stage.handoff => _handoff(),
          _Stage.discussion => _discussion(),
          _Stage.accusation => _accusation(),
          _Stage.result => _result(),
        },
      ),
    ),
  );
}

class _GameSeal extends StatelessWidget {
  const _GameSeal({required this.color});
  final Color color;
  @override
  Widget build(BuildContext context) => Center(
    child: SizedBox(
      width: 120,
      height: 120,
      child: CustomPaint(painter: _SealPainter(color)),
    ),
  );
}

class _SealPainter extends CustomPainter {
  const _SealPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(19, 12, 70, 92),
        const Radius.circular(16),
      ),
      pen,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(32, 23, 70, 92),
        const Radius.circular(16),
      ),
      pen..color = color.withValues(alpha: .4),
    );
    canvas.drawCircle(const Offset(51, 50), 6, pen..color = color);
    canvas.drawCircle(const Offset(72, 50), 6, pen);
    canvas.drawLine(const Offset(47, 78), const Offset(77, 78), pen);
  }

  @override
  bool shouldRepaint(_SealPainter oldDelegate) => color != oldDelegate.color;
}
