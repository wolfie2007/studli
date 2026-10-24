import 'dart:io';
import 'package:flutter/services.dart';
import 'package:crypto/crypto.dart';
import 'package:uuid/uuid.dart';
import 'package:path/path.dart' as p;
import 'package:flutter/material.dart';
import '../core/platform_bridge.dart';

import '../core/library_store.dart';
import '../core/models.dart';
import '../core/indexer.dart';
import 'design.dart';
import 'reader_page.dart';
import 'subject_forms.dart';

class ImportPage extends StatefulWidget {
  final LibraryStore store;
  final List<IncomingFile> files;
  final String? subjectId;
  final VoidCallback onSaved;
  final LibraryIndexer? indexer;

  /// Opens the subject the import landed in. Adds from the Library pass this
  /// so the finished action keeps its promise; share and classroom flows have
  /// no subject to return to and show "Done" instead.
  final void Function(String subjectId)? onOpenSubject;
  const ImportPage({
    super.key,
    required this.store,
    required this.files,
    this.subjectId,
    required this.onSaved,
    this.indexer,
    this.onOpenSubject,
  });
  @override
  State<ImportPage> createState() => _ImportPageState();
}

class _ImportPageState extends State<ImportPage> {
  late final entries = widget.files.map(_Entry.new).toList();
  late String? subject =
      widget.subjectId ?? widget.store.settings['lastSubject'] as String?;
  final prefix = TextEditingController();
  bool busy = false, cancel = false, keepDuplicates = false, allowPop = false;
  int expanded = -1, processed = 0, saveTotal = 0;
  int checked = 0, inspectTotal = 0;
  bool reviewing = true, stopInspect = false;
  Future<void>? inspecting, submission;
  void refresh() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    widget.store.addListener(refresh);
    // The post-import "making text searchable" progress is driven by the
    // indexer's scoped notifier, not the global store broadcast.
    widget.indexer?.progressNotifier.addListener(refresh);
    inspecting = inspect();
  }

  Future<void> inspect() async {
    inspectTotal = entries
        .where((e) => e.file.error == null && e.file.path.isNotEmpty)
        .length;
    for (final e in entries) {
      if (!mounted || stopInspect) break;
      if (e.file.error != null || e.file.path.isEmpty) continue;
      try {
        final hash = (await sha256.bind(File(e.file.path).openRead()).first)
            .toString();
        // Reused later so the import pass does not hash the same file twice.
        e.hash = hash;
        e.duplicate = await widget.store.materialWithHash(hash);
      } catch (_) {
        e.error = "This selection is unavailable. Choose it again.";
        e.selected = false;
      }
      checked++;
      if (mounted) setState(() {});
    }
    if (mounted) setState(() => reviewing = false);
  }

  void cancelInspect() {
    stopInspect = true;
    if (mounted) setState(() => reviewing = false);
  }

  String? error;
  @override
  void dispose() {
    widget.store.removeListener(refresh);
    widget.indexer?.progressNotifier.removeListener(refresh);
    cancel = true;
    stopInspect = true;
    Future.wait([?inspecting, ?submission])
        .then<void>((_) {})
        .whenComplete(
          () => PlatformBridge.clearIncoming(
            widget.files.map((f) => f.path).where((p) => p.isNotEmpty).toList(),
          ),
        )
        .catchError((_) {});
    prefix.dispose();
    for (final e in entries) {
      e.title.dispose();
      e.details.dispose();
    }
    super.dispose();
  }

  Future<void> save() {
    if (busy || !mounted) return Future.value();
    // Own the submission before preflight can yield to a second tap.
    setState(() {
      busy = true;
      cancel = false;
      error = null;
      processed = 0;
    });
    final selected = entries
        .where((e) => e.selected && !e.done && !e.skipped)
        .map(
          (e) => (
            entry: e,
            file: e.file,
            subject: e.subject ?? subject,
            title: e.title.text,
            details: e.details.text,
            keep: e.choice == 'keep' || keepDuplicates,
            replace: e.choice == 'replace',
            hash: e.hash,
            operationId: e.operationId,
          ),
        )
        .toList();
    final lastSubject = subject;
    return submission = (() async {
      try {
        if (selected.isEmpty) {
          throw const FormatException('Choose at least one material.');
        }
        final bytes = selected.fold<int>(0, (n, e) => n + e.file.size);
        if (selected.length > 100 || bytes > 1024 * 1024 * 1024) {
          throw const FormatException(
            'Import up to 100 files or 1 GB at a time.',
          );
        }
        for (final e in selected) {
          if (e.subject == null) {
            throw const FormatException('Choose a subject.');
          }
          if (e.file.type == 'image') requiredText(e.title, 'Image title', 80);
          if (e.file.size > 250 * 1024 * 1024) {
            throw const FormatException('This file is larger than 250 MB.');
          }
        }
        saveTotal = selected.length;
        try {
          if (await PlatformBridge.freeSpace(widget.store.root.path) <
              bytes + 20 * 1024 * 1024) {
            throw const FormatException(
              'This import needs more space. Choose smaller files or free some space first.',
            );
          }
        } on MissingPluginException {
          // Native storage checks run on Android.
        }
        if (!mounted || cancel) return;
        for (final e in selected) {
          if (!mounted || cancel) break;
          setState(() => e.entry.error = null);
          try {
            final id = await widget.store.importFile(
              e.file,
              subjectId: e.subject!,
              title: e.title,
              details: e.details,
              keepDuplicate: e.keep,
              replaceDuplicate: e.replace,
              digest: e.hash,
              operationId: e.operationId,
            );
            // Record committed work even if navigation removed this route.
            e.entry.done = id != null;
            e.entry.id = id;
            e.entry.skipped = id == null;
          } catch (ex) {
            e.entry.error = readableError(ex);
          }
          processed++;
          if (mounted) setState(() {});
        }
        if (lastSubject != null) {
          await widget.store.setSetting('lastSubject', lastSubject);
        }
        if (mounted) widget.onSaved();
        if (mounted) {
          final saved = entries.where((e) => e.done).length;
          final skipped = entries.where((e) => e.skipped).length;
          final failed = entries.where((e) => e.error != null).length;
          feedback(
            context,
            '$saved saved offline · $skipped duplicates skipped · $failed failed${cancel ? ' · Canceled remaining' : ''}.',
          );
        }
      } catch (ex) {
        if (mounted) setState(() => error = readableError(ex));
      } finally {
        if (mounted) setState(() => busy = false);
      }
    })();
  }

  Future<void> back() async {
    if (busy) {
      setState(() => cancel = true);
      return;
    }
    if (entries.every((e) => e.done || e.skipped)) {
      setState(() => allowPop = true);
      Navigator.pop(context);
      return;
    }
    final discard = await studliDialog<bool>(
      context: context,
      builder: (context) => const _DiscardImportDialog(),
    );
    if (mounted && discard == true) {
      setState(() => allowPop = true);
      Navigator.pop(context);
    }
  }

  void applyPrefix() {
    if (prefix.text.trim().isEmpty) return;
    var i = 0;
    setState(() {
      for (final e in entries.where(
        (e) => e.file.type == 'image' && !e.done && !e.skipped,
      )) {
        e.title.text = limited(
          '${prefix.text.trim()} ${(++i).toString().padLeft(2, '0')}',
          80,
        );
        e.error = null;
      }
    });
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: allowPop,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) back();
    },
    child: Scaffold(
      appBar: AppBar(
        leading: SketchButton(Sketch.back, label: 'Back', onPressed: back),
        title: Text(
          'Import ${entries.length} ${entries.length == 1 ? 'file' : 'files'}',
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 700),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(22, 16, 22, 24),
            children: [
              Text(
                entries.any((e) => e.done)
                    ? 'Your materials are in.'
                    : entries.every((e) => e.file.type == 'image')
                    ? 'Save to your shelf.'
                    : 'Check your import.',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 10),
              Text(
                entries.any((e) => e.done)
                    ? 'You can open saved materials now. Their contents join search as each one finishes.'
                    : '${countLabel(entries.where((e) => e.duplicate == null && e.selected).length, 'new material')} · ${countLabel(entries.where((e) => e.duplicate != null).length, 'duplicate')}',
                style: Theme.of(context).textTheme.bodyLarge,
              ),
              const SizedBox(height: 24),
              if (reviewing)
                Padding(
                  padding: const EdgeInsets.only(bottom: 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        inspectTotal == 0
                            ? 'Checking duplicates…'
                            : 'Checking duplicates · $checked of $inspectTotal',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 10),
                      LinearProgressIndicator(
                        value: inspectTotal == 0
                            ? null
                            : (checked / inspectTotal).clamp(0.0, 1.0),
                        minHeight: 4,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: PressScale(
                          child: TextButton(
                            onPressed: cancelInspect,
                            child: const Text('Continue without checking'),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              AnimatedSize(
                duration: Motion.time(context, Motion.base),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: !reviewing && entries.any((e) => e.duplicate != null)
                    ? Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 18),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Theme.of(
                            context,
                          ).colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: Theme.of(context).colorScheme.outline,
                          ),
                        ),
                        child: Text(
                          '${countLabel(entries.where((e) => e.duplicate != null).length, 'duplicate')} found. Tap one to skip it, keep both copies, or replace the existing copy.',
                        ),
                      )
                    : const SizedBox(width: double.infinity),
              ),
              if (entries.every((e) => e.file.type == 'image') &&
                  !entries.any((e) => e.done))
                SizedBox(
                  height: 160,
                  child: Row(
                    children: [
                      for (final e in entries.take(3))
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.all(6),
                            child: Transform.rotate(
                              angle: entries.indexOf(e).isOdd ? .04 : -.04,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: Image(
                                  image: boundedImage(
                                    File(e.file.path),
                                    maxEdge: 600,
                                  ),
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) =>
                                      const SketchIcon(Sketch.image, size: 28),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              if (entries.any((e) => e.done))
                FutureBuilder<List<MaterialItem>>(
                  future: widget.store.materials(
                    limit: 100000,
                    verifyFiles: false,
                  ),
                  builder: (context, s) {
                    final saved = (s.data ?? [])
                        .where((m) => entries.any((e) => e.id == m.id))
                        .toList();
                    final done = saved
                        .where(
                          (m) => [
                            'complete',
                            'partial',
                            'unreadable',
                            'failed',
                          ].contains(m.state),
                        )
                        .length;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Making text searchable · $done of ${saved.length}',
                          ),
                          const SizedBox(height: 10),
                          LinearProgressIndicator(
                            value: saved.isEmpty ? 0 : done / saved.length,
                          ),
                          for (final m in saved)
                            PressScale(
                              child: ListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Text(m.title),
                                subtitle: Text(m.coverage),
                                leading: SketchIcon(
                                  m.type == 'pdf' ? Sketch.pdf : Sketch.image,
                                ),
                                onTap: widget.indexer == null
                                    ? null
                                    : () => Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => ReaderPage(
                                            store: widget.store,
                                            indexer: widget.indexer!,
                                            item: m,
                                          ),
                                        ),
                                      ),
                                trailing:
                                    m.state == 'failed' &&
                                        widget.indexer != null
                                    ? PressScale(
                                        child: TextButton(
                                          onPressed: () =>
                                              widget.indexer!.retry(m.id),
                                          child: const Text('Retry'),
                                        ),
                                      )
                                    : const SketchIcon(Sketch.arrow, size: 20),
                              ),
                            ),
                          const Text('Processing happens on this phone.'),
                        ],
                      ),
                    );
                  },
                ),
              SubjectSelector(
                store: widget.store,
                value: subject,
                onChanged: busy ? (_) {} : (v) => setState(() => subject = v),
              ),
              if (entries.where((e) => e.file.type == 'image').length > 1)
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: const Text('Name images as a batch'),
                  children: [
                    TextField(
                      controller: prefix,
                      maxLength: 65,
                      decoration: const InputDecoration(
                        labelText: 'Image title prefix',
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: PressScale(
                        child: TextButton(
                          onPressed: busy ? null : applyPrefix,
                          child: const Text('Use these titles'),
                        ),
                      ),
                    ),
                  ],
                ),
              PressScale(
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Keep exact duplicate materials'),
                  subtitle: const Text(
                    'Off: skip bytes already saved in this library.',
                  ),
                  value: keepDuplicates,
                  onChanged: busy
                      ? null
                      : (v) => setState(() => keepDuplicates = v),
                ),
              ),
              const Divider(),
              for (var i = 0; i < entries.length; i++) entry(context, i),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(error!),
                ),
              const SizedBox(height: 24),
              if (busy) ...[
                FilledButton(
                  onPressed: null,
                  child: AnimatedSwitcher(
                    duration: Motion.base,
                    child: SizedBox(
                      key: const ValueKey('save-progress'),
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        value: saveTotal == 0 ? 0 : processed / saveTotal,
                        semanticsLabel:
                            '$processed of $saveTotal materials imported',
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TweenAnimationBuilder<double>(
                  tween: Tween(end: saveTotal == 0 ? 0 : processed / saveTotal),
                  duration: Motion.fast,
                  curve: Curves.easeOutCubic,
                  builder: (context, value, _) =>
                      LinearProgressIndicator(value: value),
                ),
                const SizedBox(height: 12),
                Text(
                  'Saving ${processed + 1} of ${entries.where((e) => e.selected).length}. Verified materials become available immediately.',
                ),
                PressScale(
                  child: TextButton(
                    onPressed: () => setState(() => cancel = true),
                    child: Text(
                      cancel ? 'Stopping after this file…' : 'Cancel remaining',
                    ),
                  ),
                ),
              ] else if (entries.every((e) => e.done || e.skipped))
                PressScale(
                  child: FilledButton(
                    // The button promised a subject it never opened. It opens
                    // it now, and says "Done" when there is no subject to
                    // return to (X1).
                    onPressed: () {
                      setState(() => allowPop = true);
                      final open = widget.onOpenSubject;
                      final target = subject;
                      Navigator.pop(context);
                      if (open != null && target != null) {
                        WidgetsBinding.instance.addPostFrameCallback(
                          (_) => open(target),
                        );
                      }
                    },
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SuccessCheck(),
                        const SizedBox(width: 12),
                        Text(
                          widget.onOpenSubject == null || subject == null
                              ? 'Done'
                              : 'Go to my subject',
                        ),
                      ],
                    ),
                  ),
                )
              else
                PressScale(
                  child: FilledButton(
                    onPressed: reviewing ? null : save,
                    child: Text(
                      entries.any((e) => e.done)
                          ? 'Retry unsaved materials'
                          : entries.any(
                              (e) =>
                                  e.selected &&
                                  (e.duplicate == null || e.choice != 'skip'),
                            )
                          ? 'Save ${countLabel(entries.where((e) => e.selected && (e.duplicate == null || e.choice != 'skip')).length, 'material')}'
                          : 'Finish import',
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
  Widget entry(BuildContext context, int i) {
    final e = entries[i];
    return Column(
      children: [
        PressScale(
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: PressScale(
              child: Checkbox(
                value: e.selected,
                onChanged: busy || e.done || e.skipped
                    ? null
                    : (v) => setState(() => e.selected = v!),
              ),
            ),
            title: Text(
              e.file.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              e.done
                  ? 'Saved offline. Text indexing.'
                  : e.skipped
                  ? 'Exact duplicate skipped'
                  : e.duplicate != null
                  ? 'Already in your library · ${e.choice}'
                  : e.error ??
                        '${e.file.type == 'pdf' ? 'PDF' : 'Image'} · ${formatBytes(e.file.size)}${e.subject != null ? ' · Own subject' : ''}',
            ),
            trailing: SketchIcon(
              e.done || e.skipped ? Sketch.check : Sketch.edit,
              size: 20,
            ),
            onTap: busy || e.done || e.skipped
                ? null
                : () async {
                    if (e.duplicate != null) {
                      final value = await sheet<String>(
                        context,
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            sheetHeader(context, 'Already on your shelf.'),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 24,
                              ),
                              child: Text(e.file.name),
                            ),
                            for (final option in [
                              (
                                'skip',
                                'Skip this file',
                                'Keep your existing copy',
                              ),
                              (
                                'keep',
                                'Keep both',
                                'Add the new copy separately',
                              ),
                              (
                                'replace',
                                'Replace the existing copy',
                                'Keep its subject and favorite state',
                              ),
                            ])
                              PressScale(
                                child: ListTile(
                                  title: Text(option.$2),
                                  subtitle: Text(option.$3),
                                  trailing: e.choice == option.$1
                                      ? const SketchIcon(Sketch.check)
                                      : null,
                                  onTap: () =>
                                      Navigator.pop(context, option.$1),
                                ),
                              ),
                            const SizedBox(height: 24),
                          ],
                        ),
                      );
                      if (mounted && value != null) {
                        setState(() => e.choice = value);
                      }
                    } else {
                      setState(() => expanded = expanded == i ? -1 : i);
                    }
                  },
          ),
        ),
        AnimatedSize(
          duration: Motion.time(context, Motion.base),
          alignment: Alignment.topCenter,
          child: expanded == i && !e.done && !e.skipped
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(4, 8, 4, 20),
                  child: Column(
                    children: [
                      if (e.file.error != null ||
                          e.file.type == 'unsupported') ...[
                        const Text(
                          'This file has not been copied. Other selected files can still be imported.',
                        ),
                        PressScale(
                          child: TextButton(
                            onPressed: () => setState(() {
                              e.selected = false;
                              e.skipped = true;
                              expanded = -1;
                            }),
                            child: const Text('Remove from import list'),
                          ),
                        ),
                      ],
                      TextField(
                        controller: e.title,
                        enabled: !busy,
                        maxLength: 80,
                        decoration: InputDecoration(
                          labelText: e.file.type == 'image'
                              ? 'Image title'
                              : 'PDF title',
                          hintText: e.file.type == 'image' ? null : e.file.name,
                          errorText: e.error,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: e.details,
                        enabled: !busy,
                        maxLength: 2000,
                        maxLines: 2,
                        decoration: const InputDecoration(labelText: 'Details'),
                      ),
                      if (entries.length > 1)
                        ExpansionTile(
                          tilePadding: EdgeInsets.zero,
                          title: const Text('Use a different subject'),
                          children: [
                            SubjectSelector(
                              store: widget.store,
                              value: e.subject ?? subject,
                              onChanged: (v) => setState(() => e.subject = v),
                            ),
                            PressScale(
                              child: TextButton(
                                onPressed: () =>
                                    setState(() => e.subject = null),
                                child: const Text('Use batch subject'),
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                )
              : const SizedBox.shrink(),
        ),
        const Divider(),
      ],
    );
  }
}

class _DiscardImportDialog extends StatelessWidget {
  const _DiscardImportDialog();

  @override
  Widget build(BuildContext context) => Dialog(
    child: Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Theme.of(context).colorScheme.outline),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .14),
            blurRadius: 28,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Leave this import?',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 14),
          const Text(
            'Already saved materials stay in your library. Unsaved selections and edits will be discarded.',
          ),
          const SizedBox(height: 22),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            children: [
              PressScale(
                child: TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Continue editing'),
                ),
              ),
              PressScale(
                child: FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Discard unsaved'),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

class _Entry {
  final String operationId = const Uuid().v4();
  final IncomingFile file;
  final title = TextEditingController(), details = TextEditingController();
  String? subject, error;
  String? id;
  String? hash;
  MaterialItem? duplicate;
  String choice = 'skip';
  bool selected = true, done = false, skipped = false;
  _Entry(this.file) {
    title.text = limited(p.basenameWithoutExtension(file.name), 80);
    error = file.error;
    selected = file.error == null && file.type != 'unsupported';
  }
}

String formatBytes(int size) => size < 1024
    ? '$size B'
    : size < 1024 * 1024
    ? '${(size / 1024).toStringAsFixed(0)} KB'
    : '${(size / (1024 * 1024)).toStringAsFixed(1)} MB';
