import 'dart:io';
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import '../core/library_store.dart';
import '../core/models.dart';
import '../core/backup_service.dart';
import '../core/platform_bridge.dart';
import 'design.dart';
import 'import_page.dart';

class CreateBackupPage extends StatefulWidget {
  final LibraryStore store;
  const CreateBackupPage({super.key, required this.store});
  @override
  State<CreateBackupPage> createState() => _CreateBackupPageState();
}

class _CreateBackupPageState extends State<CreateBackupPage> {
  bool busy = false, saved = false;
  int packagingItem = 0, packagingTotal = 0;
  Timer? packagingClock;
  File? backup;
  String? error;
  Map<String, dynamic> receipt = {};
  Future<void> discardBackup() async {
    final file = backup;
    backup = null;
    if (file != null) await BackupService(widget.store).discardExport(file);
  }

  @override
  void dispose() {
    // An in-flight native save/share still needs its source. Its finally owns
    // cleanup if this route is removed while the operation is pending.
    if (!busy) unawaited(discardBackup());
    packagingClock?.cancel();
    super.dispose();
  }

  Future<void> create() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      packagingTotal = await widget.store.count();
      packagingItem = packagingTotal == 0 ? 0 : 1;
      packagingClock?.cancel();
      packagingClock = Timer.periodic(const Duration(milliseconds: 180), (_) {
        if (mounted && packagingItem < math.max(0, packagingTotal - 1)) {
          setState(() => packagingItem++);
        }
      });
      backup ??= await BackupService(widget.store).export(full: false);
      if (!mounted) return;
      final ok = await PlatformBridge.save(
        backup!.path,
        p.basename(backup!.path),
      );
      if (ok) {
        receipt = await PlatformBridge.saveReceipt();
        await widget.store.setSetting(
          'lastBackupLocation',
          receipt['location'],
        );
        await widget.store.setSetting(
          'lastBackupAt',
          DateTime.now().toIso8601String().substring(0, 10),
        );
        try {
          await PlatformBridge.reminder(
            widget.store.settings['reminder'] as String? ?? 'off',
          );
        } catch (_) {}
      }
      if (mounted) {
        packagingClock?.cancel();
        if (ok) Motion.haptic(context, kind: HapticKind.heavy);
        setState(() {
          packagingItem = packagingTotal;
          saved = ok;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = readableError(e));
    } finally {
      packagingClock?.cancel();
      if (!mounted || !saved) await discardBackup();
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> share() async {
    if (busy || backup == null) return;
    setState(() => busy = true);
    try {
      await PlatformBridge.share(
        backup!.path,
        p.basename(backup!.path),
        'application/zip',
      );
    } catch (e) {
      if (mounted) feedback(context, readableError(e));
    } finally {
      if (!mounted) await discardBackup();
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Local backup'),
        leading: SketchButton(
          Sketch.back,
          label: 'Back',
          onPressed: busy ? null : () => Navigator.pop(context),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text(
                saved
                    ? 'A spare copy.\nSafely saved.'
                    : error == null
                    ? 'Keep a spare copy.'
                    : 'Backup could not finish.',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 24),
              if (saved)
                const Align(
                  alignment: Alignment.centerLeft,
                  child: ThemedStudliArt('studli-backup-art', width: 150),
                )
              else
                const Center(child: StoryArt('screen-16c-1', height: 180)),
              const SizedBox(height: 24),
              if (saved) ...[
                const Align(alignment: Alignment.centerLeft, child: _WaxSeal()),
                const SizedBox(height: 12),
                Text(
                  receipt['name'] as String? ?? p.basename(backup!.path),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  'Saved and verified · ${receipt['location'] ?? 'Your chosen location'}',
                ),
                FutureBuilder<int>(
                  future: backup!.length(),
                  builder: (context, s) => PressScale(
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Backup size'),
                      trailing: Text(formatBytes(s.data ?? 0)),
                    ),
                  ),
                ),
                const Text(
                  'Keep a copy outside this phone if you want protection against losing the device.',
                ),
                const SizedBox(height: 24),
                PressScale(
                  child: FilledButton(
                    onPressed: busy ? null : () => Navigator.pop(context),
                    child: const Text('Done'),
                  ),
                ),
                PressScale(
                  child: TextButton(
                    onPressed: busy ? null : share,
                    child: const Text('Share a backup copy'),
                  ),
                ),
              ] else ...[
                const Text(
                  'One file containing your subjects, PDFs, screenshots, notes and favorites.',
                ),
                const SizedBox(height: 20),
                FutureBuilder<int>(
                  future: widget.store.count(),
                  builder: (context, s) => PressScale(
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Items to include'),
                      trailing: Text('${s.data ?? 0}'),
                    ),
                  ),
                ),
                PressScale(
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Last successful backup'),
                    subtitle: Text(
                      widget.store.settings['lastBackupAt'] as String? ??
                          'No backup saved yet',
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Choose where to save the backup. It is not cloud sync.',
                ),
                const SizedBox(height: 24),
                if (error != null) ...[
                  Text(error!),
                  const SizedBox(height: 16),
                  const Text(
                    'Your library and last good backup are still available.',
                  ),
                  const SizedBox(height: 16),
                ],
                PressScale(
                  child: FilledButton(
                    onPressed: busy ? null : create,
                    child: Text(
                      busy
                          ? 'Packaging item $packagingItem of $packagingTotal…'
                          : error != null
                          ? 'Choose another location'
                          : 'Choose location & back up',
                    ),
                  ),
                ),
                if (busy) ...[
                  const SizedBox(height: 20),
                  TweenAnimationBuilder<double>(
                    tween: Tween(
                      end: packagingTotal == 0
                          ? 0
                          : packagingItem / packagingTotal,
                    ),
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    builder: (context, value, _) =>
                        LinearProgressIndicator(value: value),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

class _WaxSeal extends StatelessWidget {
  const _WaxSeal();

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0.0, end: 1.0),
    duration: Motion.time(context, const Duration(milliseconds: 460)),
    curve: Curves.easeOutBack,
    builder: (context, t, _) {
      final scale = 0.85 + 0.15 * t;
      return Transform.scale(
        scale: scale,
        alignment: Alignment.centerLeft,
        child: CustomPaint(
          size: const Size(64, 64),
          painter: _WaxSealPainter(t),
        ),
      );
    },
  );
}

class _WaxSealPainter extends CustomPainter {
  final double progress;
  _WaxSealPainter(this.progress);

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final baseRadius = size.width * 0.44;

    final waxPath = Path();
    const steps = 48;
    for (var i = 0; i <= steps; i++) {
      final theta = (i / steps) * 2 * math.pi;
      final r =
          baseRadius +
          2.4 * math.sin(7 * theta) +
          1.5 * math.cos(11 * theta + 0.4);
      final x = center.dx + r * math.cos(theta);
      final y = center.dy + r * math.sin(theta);
      if (i == 0) {
        waxPath.moveTo(x, y);
      } else {
        waxPath.lineTo(x, y);
      }
    }
    waxPath.close();

    canvas.drawShadow(
      waxPath,
      const Color(0xff4a0f0f).withValues(alpha: 0.45),
      6,
      true,
    );

    final waxShader = const RadialGradient(
      center: Alignment(-0.25, -0.3),
      radius: 0.85,
      colors: [Color(0xffbf3333), Color(0xff991e1e), Color(0xff6e1010)],
      stops: [0.0, 0.65, 1.0],
    ).createShader(Rect.fromCircle(center: center, radius: baseRadius + 4));

    canvas.drawPath(waxPath, Paint()..shader = waxShader);

    final innerBevel = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..color = const Color(0xffd45555).withValues(alpha: 0.7);
    canvas.drawCircle(center, baseRadius * 0.76, innerBevel);

    final innerShadow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = const Color(0xff4d0a0a).withValues(alpha: 0.8);
    canvas.drawCircle(center, baseRadius * 0.72, innerShadow);

    final sealPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 2.4
      ..color = const Color(0xfff5e6cc);

    final sPath = Path()
      ..moveTo(center.dx + 6, center.dy - 12)
      ..cubicTo(
        center.dx + 2,
        center.dy - 15,
        center.dx - 7,
        center.dy - 13,
        center.dx - 6,
        center.dy - 6,
      )
      ..cubicTo(
        center.dx - 5,
        center.dy,
        center.dx + 7,
        center.dy + 2,
        center.dx + 7,
        center.dy + 8,
      )
      ..cubicTo(
        center.dx + 7,
        center.dy + 15,
        center.dx - 2,
        center.dy + 16,
        center.dx - 8,
        center.dy + 11,
      );
    canvas.drawPath(sPath, sealPaint);

    canvas.drawCircle(
      Offset(center.dx, center.dy - 18),
      1.6,
      Paint()..color = const Color(0xfff5e6cc),
    );
    canvas.drawCircle(
      Offset(center.dx, center.dy + 18),
      1.6,
      Paint()..color = const Color(0xfff5e6cc),
    );
  }

  @override
  bool shouldRepaint(_WaxSealPainter old) => old.progress != progress;
}

Future<void> chooseRestore(BuildContext context, LibraryStore store) async {
  try {
    final files = await PlatformBridge.pick(backup: true);
    if (files.isEmpty || !context.mounted) return;
    if (files.first.path.isEmpty) {
      throw const FormatException(
        'This backup could not be copied. Select it again from an available provider.',
      );
    }
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            RestoreBackupPage(store: store, source: File(files.first.path)),
      ),
    );
  } catch (e) {
    if (context.mounted) feedback(context, readableError(e));
  }
}

class RestoreBackupPage extends StatefulWidget {
  final LibraryStore store;
  final File source;
  const RestoreBackupPage({
    super.key,
    required this.store,
    required this.source,
  });
  @override
  State<RestoreBackupPage> createState() => _RestoreBackupPageState();
}

class _RestoreBackupPageState extends State<RestoreBackupPage> {
  BackupPreview? preview;
  bool busy = true,
      replace = false,
      useProfile = false,
      importConflicts = false,
      keepDuplicates = false;
  String? error;
  Map<String, int>? result;
  int existing = 0, progress = 0;
  bool cancel = false;
  @override
  void initState() {
    super.initState();
    inspect();
  }

  Future<void> inspect() async {
    try {
      final found = await BackupService(widget.store).inspect(widget.source);
      final count = await widget.store.count();
      if (mounted) {
        setState(() {
          preview = found;
          existing = count;
        });
      } else {
        await found.dispose();
      }
    } catch (e) {
      if (mounted) setState(() => error = readableError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    preview?.dispose();
    PlatformBridge.clearIncoming([widget.source.path]).catchError((_) {});
    super.dispose();
  }

  Future<void> restore() async {
    if (replace && existing > 0) {
      final confirmed = await studliDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Replace this library?'),
          content: Text(
            'All $existing current materials will be replaced by this backup. Your local details stay unless you explicitly selected the backup details.',
          ),
          actions: [
            PressScale(
              child: TextButton(
                onPressed: () async {
                  Navigator.pop(context, false);
                  await Navigator.push(
                    this.context,
                    MaterialPageRoute(
                      builder: (_) => CreateBackupPage(store: widget.store),
                    ),
                  );
                },
                child: const Text('Back up current library'),
              ),
            ),
            PressScale(
              child: TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
            ),
            PressScale(
              child: TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Replace library'),
              ),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }
    setState(() {
      busy = true;
      cancel = false;
      progress = 0;
      error = null;
    });
    try {
      final restored = await BackupService(widget.store).restore(
        preview!,
        replace: replace,
        useProfile: useProfile,
        importConflicts: importConflicts,
        keepDuplicates: keepDuplicates,
        isCanceled: () => cancel,
        onProgress: (done, total) {
          if (mounted) setState(() => progress = done);
        },
      );
      if (mounted) setState(() => result = restored);
    } catch (e) {
      if (mounted) setState(() => error = readableError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: Scaffold(
      appBar: AppBar(
        leading: SketchButton(
          Sketch.back,
          label: 'Back',
          onPressed: busy ? null : () => Navigator.pop(context),
        ),
        title: const Text('Restore backup'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(22),
        children: [
          Text(
            result != null
                ? 'Your shelf is back.'
                : error != null && preview == null
                ? 'This backup can’t be opened.'
                : preview == null
                ? 'Checking your backup.'
                : 'Your saved library.',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 20),
          if (result != null) ...[
            const SuccessCheck(),
            const SizedBox(height: 20),
            Text(
              '${result!['created']} added · ${result!['skipped']} skipped · ${result!['conflicts']} conflicts reviewed by your chosen rule.',
            ),
            Text(
              '${countLabel(result!['subjects']!, 'subject')} in backup · ${countLabel(result!['favorites']!, 'favorite')}',
            ),
            const SizedBox(height: 14),
            const Text(
              'Files are available offline. Content search is rebuilding. Your existing profile was kept unless you chose the backup details.',
            ),
            const SizedBox(height: 26),
            PressScale(
              child: FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Open library'),
              ),
            ),
          ] else if (preview != null) ...[
            Text(
              '${countLabel(preview!.subjects, 'subject')} · ${countLabel(preview!.materials, 'material')} · ${countLabel(preview!.favorites, 'favorite')}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(
              'Created ${DateTime.parse(preview!.manifest['createdAt'] as String).toLocal().toString().split('.').first}',
            ),
            const SizedBox(height: 8),
            Text(
              preview!.full
                  ? 'Includes local profile and app settings.'
                  : 'Library-only backup. Your details stay here.',
            ),
            const SizedBox(height: 24),
            RadioGroup<bool>(
              groupValue: replace,
              onChanged: busy
                  ? (_) {}
                  : (value) => setState(() => replace = value!),
              child: Column(
                children: [
                  PressScale(
                    child: RadioListTile(
                      value: false,
                      title: const Text('Merge with this library'),
                      subtitle: const Text(
                        'Keep current materials. Repeated records are skipped.',
                      ),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                  PressScale(
                    child: RadioListTile(
                      value: true,
                      title: const Text('Replace this library'),
                      subtitle: Text(
                        'Replace $existing current materials after verification.',
                      ),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ],
              ),
            ),
            if (preview!.full)
              PressScale(
                child: CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Use backup details and app settings'),
                  subtitle: const Text(
                    'Only choose this if you want this phone to use the name and preferences in the backup.',
                  ),
                  value: useProfile,
                  onChanged: busy
                      ? null
                      : (v) => setState(() => useProfile = v!),
                ),
              ),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('Duplicates & conflicts'),
              children: [
                PressScale(
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Import conflicting versions separately'),
                    subtitle: const Text(
                      'Off: keep the current version of an already known record.',
                    ),
                    value: importConflicts,
                    onChanged: busy
                        ? null
                        : (v) => setState(() => importConflicts = v),
                  ),
                ),
                PressScale(
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Keep exact duplicate files'),
                    subtitle: const Text(
                      'Distinct notes are kept. Matching subject names stay separate unless they share an origin.',
                    ),
                    value: keepDuplicates,
                    onChanged: busy
                        ? null
                        : (v) => setState(() => keepDuplicates = v),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            PressScale(
              child: FilledButton(
                onPressed: busy ? null : restore,
                child: Text(
                  busy
                      ? 'Restoring & verifying…'
                      : replace
                      ? 'Replace with backup'
                      : 'Restore and merge',
                ),
              ),
            ),
          ],
          if (busy) ...[
            const SizedBox(height: 24),
            LinearProgressIndicator(
              value: preview == null || preview!.materials == 0
                  ? null
                  : progress / preview!.materials,
            ),
            const SizedBox(height: 12),
            const Text('Keep this app open until verification finishes.'),
            PressScale(
              child: TextButton(
                onPressed: () => setState(() => cancel = true),
                child: Text(cancel ? 'Canceling safely…' : 'Cancel restore'),
              ),
            ),
          ],
          if (error != null) ...[
            const SizedBox(height: 24),
            Text(error!),
            if (preview == null)
              PressScale(
                child: TextButton(
                  onPressed: () {
                    final navigator = Navigator.of(context);
                    navigator.pop();
                    chooseRestore(navigator.context, widget.store);
                  },
                  child: const Text('Choose another backup'),
                ),
              ),
          ],
        ],
      ),
    ),
  );
}
