import 'dart:io';
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import '../core/library_store.dart';
import '../core/models.dart';
import '../core/app_failure.dart';
import '../core/backup_service.dart';
import '../core/backup_crypto.dart';
import '../core/platform_bridge.dart';
import 'design.dart';
import 'import_page.dart';
import '../services/widget_sync.dart';

class CreateBackupPage extends StatefulWidget {
  final LibraryStore store;
  const CreateBackupPage({super.key, required this.store});
  @override
  State<CreateBackupPage> createState() => _CreateBackupPageState();
}

class _CreateBackupPageState extends State<CreateBackupPage> {
  bool busy = false, saved = false;
  bool encrypt = false;
  final passphrase = TextEditingController();
  final confirmation = TextEditingController();
  String? passphraseError;
  int packagingItem = 0, packagingTotal = 0;
  Timer? packagingClock;
  File? backup;
  AppFailure? error;
  Map<String, dynamic> receipt = {};
  Future<void> discardBackup() async {
    final file = backup;
    backup = null;
    if (file != null) await BackupService(widget.store).discardExport(file);
  }

  @override
  void dispose() {
    passphrase.dispose();
    confirmation.dispose();
    // An in-flight native save/share still needs its source. Its finally owns
    // cleanup if this route is removed while the operation is pending.
    if (!busy) unawaited(discardBackup());
    packagingClock?.cancel();
    super.dispose();
  }

  /// The passphrase, when the two fields agree and it is long enough.
  String? get usablePassphrase {
    if (!encrypt) return null;
    final value = passphrase.text;
    if (value.length < backupMinPassphraseLength) return null;
    if (value != confirmation.text) return null;
    return value;
  }

  Future<void> create() async {
    if (busy) return;
    if (encrypt && usablePassphrase == null) {
      setState(() {
        passphraseError = passphrase.text != confirmation.text
            ? 'The two passphrases do not match.'
            : 'Use at least eight characters.';
      });
      return;
    }
    setState(() {
      busy = true;
      error = null;
      passphraseError = null;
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
      backup ??= await BackupService(widget.store).export(
        full: false,
        passphrase: usablePassphrase,
      );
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
        setState(() {
          packagingItem = packagingTotal;
          saved = ok;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = AppFailure.from(e));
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
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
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
              const Align(
                alignment: Alignment.centerLeft,
                child: ThemedStudliArt('studli-backup-art', width: 150),
              ),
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
                  'One file with your subjects, PDFs, screenshots, notes and favorites.',
                ),
                const SizedBox(height: 20),
                FutureBuilder<int>(
                  future: widget.store.count(),
                  builder: (context, s) => PressScale(
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Materials to include'),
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
                  'The file goes exactly where you put it. Studli never uploads it.',
                ),
                const SizedBox(height: 20),
                // The risks of this one safety net, said plainly (V5/L7/BK1).
                _BackupNotice(
                  icon: Sketch.private,
                  title: encrypt
                      ? 'The backup file is encrypted.'
                      : 'The backup file is not encrypted.',
                  body: encrypt
                      ? 'Only your passphrase opens it. Studli cannot recover it for you, so a forgotten passphrase means the file stays closed.'
                      : 'Anyone who opens the file can read your notes and PDFs. Keep it somewhere only you can reach.',
                ),
                const SizedBox(height: 12),
                _BackupNotice(
                  icon: Sketch.info,
                  title: 'Android backup and device transfer are off.',
                  body:
                      'Studli is never copied by the system, so a lost or replaced phone loses the library unless you make a backup here.',
                ),
                const SizedBox(height: 20),
                _PassphraseSwitch(
                  value: encrypt,
                  busy: busy,
                  onChanged: (value) => setState(() {
                    encrypt = value;
                    passphraseError = null;
                  }),
                ),
                if (encrypt) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: passphrase,
                    obscureText: true,
                    enabled: !busy,
                    autocorrect: false,
                    decoration: InputDecoration(
                      labelText: 'Passphrase',
                      helperText: 'At least eight characters.',
                      errorText: passphraseError,
                    ),
                    onChanged: (_) => setState(() => passphraseError = null),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: confirmation,
                    obscureText: true,
                    enabled: !busy,
                    autocorrect: false,
                    decoration: const InputDecoration(
                      labelText: 'Repeat the passphrase',
                    ),
                    onChanged: (_) => setState(() => passphraseError = null),
                  ),
                ],
                if (error != null) ...[
                  const SizedBox(height: 20),
                  FailureNotice(
                    failure: error!,
                    action: const Text(
                      'Your library and last good backup are still available.',
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
      // The primary action stays at the bottom of the screen instead of
      // floating in the middle of a long page (V5).
      bottomNavigationBar: saved
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (busy) ...[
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
                      const SizedBox(height: 14),
                    ],
                    PressScale(
                      child: FilledButton(
                        onPressed: busy ? null : create,
                        child: Text(
                          busy
                              ? 'Packaging material $packagingItem of $packagingTotal…'
                              : error != null
                              ? 'Choose another location'
                              : 'Choose location & back up',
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

/// The switch that turns passphrase encryption on.
///
/// Plain stays the default: a backup nobody can open is worse than one that
/// is only readable by the people who should read it. The switch is here so
/// the choice is deliberate (L7).
class _PassphraseSwitch extends StatelessWidget {
  final bool value;
  final bool busy;
  final ValueChanged<bool> onChanged;
  const _PassphraseSwitch({
    required this.value,
    required this.busy,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) => PressScale(
    child: InkWell(
      onTap: busy ? null : () => onChanged(!value),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Theme.of(context).colorScheme.outline),
        ),
        child: Row(
          children: [
            const SketchIcon(Sketch.private, size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Protect with a passphrase',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'The file is encrypted before it is saved. You will need the passphrase to restore it.',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ],
              ),
            ),
            Switch(
              value: value,
              onChanged: busy ? null : onChanged,
            ),
          ],
        ),
      ),
    ),
  );
}

/// One risk, stated plainly. The backup page is where a person decides
/// whether to trust the file with their notes, so the warnings read like
/// warnings rather than footnotes (V5/L7/BK1).
class _BackupNotice extends StatelessWidget {
  final Sketch icon;
  final String title, body;
  const _BackupNotice({
    required this.icon,
    required this.title,
    required this.body,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outline),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SketchIcon(icon, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 6),
                Text(
                  body,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _WaxSeal extends StatelessWidget {
  const _WaxSeal();

  @override
  Widget build(BuildContext context) {
    final reduce = Motion.reduced(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: reduce ? Duration.zero : const Duration(milliseconds: 460),
      curve: Curves.easeOutBack,
      builder: (context, value, child) {
        final settle = value.clamp(0.0, 1.0);
        return Opacity(
          opacity: settle,
          child: Transform.rotate(
            angle: (1 - settle) * -.07,
            child: Transform.scale(scale: .8 + .2 * value, child: child),
          ),
        );
      },
      child: const ThemedStudliArt(
        'screen-21-stamp',
        width: 64,
        height: 64,
      ),
    );
  }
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
      keepDuplicates = false,
      encrypted = false;
  final passphrase = TextEditingController();
  AppFailure? error;
  Map<String, int>? result;
  int existing = 0, progress = 0;
  bool cancel = false;
  @override
  void initState() {
    super.initState();
    inspect();
  }

  @override
  void dispose() {
    passphrase.dispose();
    preview?.dispose();
    PlatformBridge.clearIncoming([widget.source.path]).catchError((_) {});
    super.dispose();
  }

  /// Looks at the file first: an encrypted backup needs its passphrase before
  /// anything can be read (L7).
  Future<void> inspect() async {
    try {
      final sealed = await BackupService.isEncrypted(widget.source);
      if (sealed) {
        if (mounted) {
          setState(() {
            encrypted = true;
            busy = false;
          });
        }
        return;
      }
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
      if (mounted) setState(() => error = AppFailure.from(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  /// Opens an encrypted backup with the passphrase that was typed.
  Future<void> unlock() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final found = await BackupService(
        widget.store,
      ).inspect(widget.source, passphrase: passphrase.text);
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
      if (mounted) setState(() => error = AppFailure.from(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> restore() async {
    if (replace && existing > 0) {
      final confirmed = await studliDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
            title: const Text('Replace your whole library?'),
            content: Text(
              'This deletes all $existing current ${existing == 1 ? 'material' : 'materials'} and puts the backup in their place. Your name and settings stay unless you choose the backup details.',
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
                  child: const Text('Replace everything'),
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
      unawaited(WidgetSync.flush());
    } catch (e) {
      if (mounted) setState(() => error = AppFailure.from(e));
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
                : encrypted && preview == null
                ? 'This backup is locked.'
                : error != null && preview == null
                ? 'This backup can’t be opened.'
                : preview == null
                ? 'Checking your backup.'
                : 'Your saved library.',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 20),
          if (encrypted && preview == null) ...[
            const Text(
              'This backup was encrypted with a passphrase. Enter it to open the file.',
            ),
            const SizedBox(height: 16),
            TextField(
              controller: passphrase,
              obscureText: true,
              enabled: !busy,
              autocorrect: false,
              autofocus: true,
              textInputAction: TextInputAction.go,
              decoration: const InputDecoration(labelText: 'Passphrase'),
              onSubmitted: (_) => unlock(),
            ),
            const SizedBox(height: 16),
            PressScale(
              child: FilledButton(
                onPressed: busy ? null : unlock,
                child: Text(busy ? 'Opening…' : 'Open backup'),
              ),
            ),
            if (error != null) ...[
              const SizedBox(height: 20),
              FailureNotice(failure: error!),
            ],
          ] else if (result != null) ...[
            const SuccessCheck(),
            const SizedBox(height: 20),
            Text(
              '${result!['created']} added · ${result!['skipped']} skipped · ${result!['conflicts']} already here.',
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
                      title: const Text('Add to this library'),
                      subtitle: const Text(
                        'Your current library is kept. Only what is missing is added.',
                      ),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                  PressScale(
                    child: RadioListTile(
                      value: true,
                      title: const Text('Use the backup instead'),
                      subtitle: Text(
                        'Your $existing current ${existing == 1 ? 'material is' : 'materials are'} replaced by the backup.',
                      ),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ],
              ),
            ),
            if (replace && existing > 0)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SketchIcon(
                      Sketch.info,
                      size: 18,
                      color: Theme.of(context).colorScheme.error,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'This deletes $existing current ${existing == 1 ? 'material' : 'materials'}. Back up first if you want to keep ${existing == 1 ? 'it' : 'them'}.',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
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
              title: const Text('When something is already here'),
              children: [
                PressScale(
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Keep both versions when they differ'),
                    subtitle: const Text(
                      'On: a changed file is added next to the one you already have. Off: your current copy is kept.',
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
                    title: const Text('Keep a second copy of files you already have'),
                    subtitle: const Text(
                      'On: the same file is added again. Off: it is skipped and nothing changes.',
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
            FailureNotice(
              failure: error!,
              action: preview == null
                  ? PressScale(
                      child: TextButton(
                        onPressed: () {
                          final navigator = Navigator.of(context);
                          navigator.pop();
                          chooseRestore(navigator.context, widget.store);
                        },
                        child: const Text('Choose another backup'),
                      ),
                    )
                  : null,
            ),
          ],
        ],
      ),
    ),
  );
}
