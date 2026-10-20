import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import '../core/library_store.dart';
import '../core/models.dart';
import '../core/platform_bridge.dart';
import 'design.dart';
import 'motion_image_viewer.dart';
import 'subject_forms.dart';

class NoteTextController extends TextEditingController {
  List<Map<String, dynamic>> spans = [];
  String previous = '';
  NoteTextController() {
    addListener(adjust);
  }
  void adjust() {
    final next = text;
    if (next == previous) return;
    var start = 0;
    while (start < next.length &&
        start < previous.length &&
        next[start] == previous[start]) {
      start++;
    }
    var oldEnd = previous.length, newEnd = next.length;
    while (oldEnd > start &&
        newEnd > start &&
        previous[oldEnd - 1] == next[newEnd - 1]) {
      oldEnd--;
      newEnd--;
    }
    final delta = newEnd - oldEnd;
    spans = spans
        .map((s) {
          final a = s['start'] as int, b = s['end'] as int;
          return {
            ...s,
            'start': a >= oldEnd ? a + delta : a.clamp(0, next.length),
            'end': b >= oldEnd
                ? b + delta
                : b > start
                ? newEnd
                : b,
          };
        })
        .where((s) => (s['end'] as int) > (s['start'] as int))
        .toList();
    previous = next;
  }

  void refreshStyles() => notifyListeners();
  void styleSelection(String kind) {
    final a = selection.start, b = selection.end;
    if (a < 0 || b <= a) return;
    if (spans.length >= 128) spans.removeAt(0);
    final existing = spans.indexWhere(
      (s) => s['start'] == a && s['end'] == b && s['kind'] == kind,
    );
    if (existing >= 0) {
      spans.removeAt(existing);
    } else {
      spans.add({'start': a, 'end': b, 'kind': kind});
    }
    notifyListeners();
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) => rangeSpan(0, text.length, style: style);

  TextSpan rangeSpan(int start, int end, {TextStyle? style}) {
    final boundaries = <int>{start, end};
    for (final s in spans) {
      boundaries.add((s['start'] as int).clamp(start, end));
      boundaries.add((s['end'] as int).clamp(start, end));
    }
    final sorted = boundaries.toList()..sort();
    return TextSpan(
      style: style,
      children: [
        for (var i = 0; i < sorted.length - 1; i++)
          TextSpan(
            text: text.substring(sorted[i], sorted[i + 1]),
            style: spanStyle(sorted[i], sorted[i + 1]),
          ),
      ],
    );
  }

  TextStyle spanStyle(int a, int b) {
    final kinds = spans
        .where((s) => (s['start'] as int) <= a && (s['end'] as int) >= b)
        .map((s) => s['kind'])
        .toSet();
    return TextStyle(
      fontWeight: kinds.contains('bold') || kinds.contains('heading')
          ? FontWeight.w700
          : null,
      fontSize: kinds.contains('heading') ? 22 : null,
      decoration: kinds.contains('underline') ? TextDecoration.underline : null,
      backgroundColor: kinds.contains('highlight')
          ? const Color(0xfffbe3b2)
          : null,
      color: kinds.contains('highlight') ? ink : null,
    );
  }
}

class NoteEditorPage extends StatefulWidget {
  final LibraryStore store;
  final String? subjectId;
  final MaterialItem? item;
  const NoteEditorPage({
    super.key,
    required this.store,
    this.subjectId,
    this.item,
  });
  @override
  State<NoteEditorPage> createState() => _NoteEditorPageState();
}

class _NoteEditorPageState extends State<NoteEditorPage>
    with WidgetsBindingObserver {
  final title = TextEditingController();
  final body = NoteTextController();
  final bodyFocus = FocusNode();
  bool editingChecklist = false;
  final attachments = <Map<String, dynamic>>[];
  final attachmentPager = PageController();
  int attachmentPage = 0;
  bool _showTypographyBar = false;
  String? subject, error;
  Timer? debounce;
  bool busy = false, dirty = false, allowPop = false, loaded = false;

  /// A draft was open when the editor loaded, so the body says so.
  bool draftRestored = false;
  String get draftKey => 'draft:${widget.item?.id ?? 'new'}';
  String get document =>
      jsonEncode({'spans': body.spans, 'attachments': attachments});
  late Future<List<Subject>> subjectsFuture = widget.store.subjects();
  final Map<String, MaterialItem?> _attachmentItemCache = {};
  final ValueNotifier<int> _wordCountNotifier = ValueNotifier<int>(0);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.store.subjectsNotifier.addListener(subjectsChanged);
    if (widget.item != null) {
      widget.store.itemNotifier(widget.item!.id).addListener(itemChanged);
    }
    bodyFocus.addListener(focusChanged);
    load();
  }

  void subjectsChanged() {
    if (mounted) {
      setState(() {
        subjectsFuture = widget.store.subjects();
      });
    }
  }

  void itemChanged() async {
    final current = await widget.store.item(widget.item!.id);
    if (mounted && current != null) {
      setState(() {});
    }
  }

  void focusChanged() {
    if (!bodyFocus.hasFocus && mounted) {
      setState(() => editingChecklist = false);
    }
  }

  void editChecklist() {
    setState(() => editingChecklist = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) bodyFocus.requestFocus();
    });
  }

  void editChecklistAt(int offset) {
    setState(() => editingChecklist = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        bodyFocus.requestFocus();
        body.selection = TextSelection.collapsed(
          offset: offset.clamp(0, body.text.length),
        );
      }
    });
  }

  Widget checklistBody() {
    var offset = 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final line in body.text.split('\n'))
          (() {
            final start = offset;
            offset += line.length + 1;
            final check = line.startsWith('☐ ') || line.startsWith('☑ ');
            final isChecked = line.startsWith('☑ ');
            final text = Text.rich(
              body.rangeSpan(
                start + (check ? 2 : 0),
                start + line.length,
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  height: 1.35,
                  letterSpacing: -0.1,
                ),
              ),
            );
            void toggle() {
              if (busy) return;
              Haptics.checkbox(context);
              body.value = body.value.copyWith(
                text: body.text.replaceRange(
                  start,
                  start + 1,
                  isChecked ? '☐' : '☑',
                ),
              );
            }

            return check
                ? PressScale(
                    child: Stack(
                      alignment: Alignment.centerLeft,
                      children: [
                        CheckboxTheme(
                          data: CheckboxTheme.of(context).copyWith(
                            fillColor: const WidgetStatePropertyAll(
                              Colors.transparent,
                            ),
                            checkColor: const WidgetStatePropertyAll(
                              Colors.transparent,
                            ),
                            side: const BorderSide(color: Colors.transparent),
                            overlayColor: const WidgetStatePropertyAll(
                              Colors.transparent,
                            ),
                            splashRadius: 0,
                          ),
                          child: CheckboxListTile(
                            value: isChecked,
                            onChanged: busy
                                ? null
                                : (checked) {
                                    toggle();
                                  },
                            controlAffinity: ListTileControlAffinity.leading,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 2,
                            ),
                            dense: true,
                            visualDensity: VisualDensity.compact,
                            title: CheckStrike(checked: isChecked, child: text),
                          ),
                        ),
                        Positioned(
                          left: 2,
                          top: 0,
                          bottom: 0,
                          child: Center(
                            child: ExcludeSemantics(
                              child: IgnorePointer(
                                child: LivingInkCheckbox(
                                  checked: isChecked,
                                  onChanged: null,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                : Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: text,
                  );
          })(),
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: PressScale(
            child: TextButton.icon(
              onPressed: busy ? null : editChecklist,
              icon: const SketchIcon(Sketch.text, size: 20),
              label: const Text('Edit note text'),
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant,
                backgroundColor: Theme.of(
                  context,
                ).colorScheme.surfaceContainerHighest.withValues(alpha: .5),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(
                    color: Theme.of(
                      context,
                    ).colorScheme.outline.withValues(alpha: .5),
                    width: 0.8,
                  ),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> load() async {
    final draft = await widget.store.value(draftKey) as Map?;
    if (!mounted) return;
    title.text = draft?['title'] as String? ?? widget.item?.title ?? '';
    body.text = draft?['body'] as String? ?? widget.item?.body ?? '';
    subject =
        draft?['subjectId'] as String? ??
        widget.item?.subjectId ??
        widget.subjectId;
    try {
      final doc =
          jsonDecode(
                draft?['document'] as String? ?? widget.item?.document ?? '{}',
              )
              as Map;
      body.spans = (doc['spans'] as List? ?? [])
          .map((s) => Map<String, dynamic>.from(s as Map))
          .toList();
      attachments.addAll(
        (doc['attachments'] as List? ?? []).map(
          (s) => Map<String, dynamic>.from(s as Map),
        ),
      );
    } catch (_) {
      /* Plain notes from earlier versions remain editable. */
    }
    title.addListener(edited);
    body.addListener(edited);
    _wordCountNotifier.value = words(body.text).length;
    setState(() {
      loaded = true;
      dirty = draft != null;
      draftRestored = draft != null;
    });
  }

  void edited() {
    if (!mounted) return;
    _wordCountNotifier.value = words(body.text).length;
    if (!dirty) {
      setState(() => dirty = true);
    }
    debounce?.cancel();
    debounce = Timer(const Duration(milliseconds: 450), persistDraft);
  }

  /// A note with no words and no images has nothing worth keeping, so it is
  /// never stored as a draft. That also stops an emptied note from
  /// shadowing the saved one when the editor is reopened (M6).
  bool get empty => body.text.trim().isEmpty && attachments.isEmpty;

  Future<void> persistDraft() => widget.store.lock.synchronized(() async {
    if (empty) {
      await widget.store.removeValue(draftKey);
      return;
    }
    await widget.store.putValue(draftKey, {
      'title': title.text,
      'body': body.text,
      'subjectId': subject,
      'document': document,
    });
  });
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && dirty) persistDraft();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.store.subjectsNotifier.removeListener(subjectsChanged);
    if (widget.item != null) {
      widget.store.itemNotifier(widget.item!.id).removeListener(itemChanged);
    }
    _wordCountNotifier.dispose();
    debounce?.cancel();
    title.dispose();
    body.dispose();
    bodyFocus.removeListener(focusChanged);
    bodyFocus.dispose();
    attachmentPager.dispose();
    super.dispose();
  }

  /// Leaving the editor never commits silently.
  ///
  /// The note is autosaved as a draft, so the choice is explicit: keep the
  /// draft, or throw it away. "Done" is the only commit (M6).
  Future<void> back() async {
    if (busy) return;
    if (!dirty) {
      await leave();
      return;
    }
    if (!mounted) return;
    final choice = await studliDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Leave this note?'),
        content: Text(
          widget.item == null
              ? 'This note is not in your library yet. Your words are kept as a draft on this phone.'
              : 'Your changes are kept as a draft on this phone. The saved note stays as it was.',
        ),
        actions: [
          PressScale(
            child: TextButton(
              onPressed: () => Navigator.pop(context, 'keep'),
              child: const Text('Keep editing'),
            ),
          ),
          PressScale(
            child: TextButton(
              onPressed: () => Navigator.pop(context, 'discard'),
              child: const Text('Discard changes'),
            ),
          ),
          PressScale(
            child: FilledButton(
              onPressed: () => Navigator.pop(context, 'save'),
              child: const Text('Save and close'),
            ),
          ),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == 'discard') {
      await discard();
      return;
    }
    if (choice == 'save') {
      await save();
    }
  }

  /// Throws the draft away. A saved note keeps its content; a new note is
  /// simply never created.
  Future<void> discard() async {
    debounce?.cancel();
    await widget.store.removeValue(draftKey);
    dirty = false;
    await leave();
  }

  Future<void> leave() async {
    await widget.store.setSetting('resumeItem', null);
    if (mounted) {
      setState(() => allowPop = true);
      Navigator.pop(context);
    }
  }

  Future<void> save() async {
    if (busy) return;
    if (subject == null) {
      await chooseSubject();
      if (subject == null || !mounted) return;
    }
    if (empty) {
      if (widget.item == null) {
        setState(() => error = 'Write something or add an image before saving.');
        return;
      }
      final messenger = ScaffoldMessenger.of(context);
      // The note has been emptied. The honest outcome is to remove it
      // rather than to keep a note that says nothing (M6).
      final remove = await studliDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Delete this note?'),
          content: const Text(
            'It is empty now. You can undo this for a few seconds.',
          ),
          actions: [
            PressScale(
              child: TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Keep editing'),
              ),
            ),
            PressScale(
              child: FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Delete note'),
              ),
            ),
          ],
        ),
      );
      if (remove != true || !mounted) return;
      final id = widget.item!.id;
      await widget.store.deleteItem(id);
      await widget.store.removeValue(draftKey);
      dirty = false;
      messenger.removeCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: const Text('Note deleted.'),
          duration: Motion.undo,
          dismissDirection: DismissDirection.horizontal,
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () async {
              final undone = await widget.store.undoDelete(id);
              if (!undone) {
                messenger.showSnackBar(
                  const SnackBar(content: Text('The Undo period has ended.')),
                );
              }
            },
          ),
        ),
      );
      await leave();
      return;
    }
    debounce?.cancel();
    setState(() => busy = true);
    try {
      await widget.store.saveNote(
        id: widget.item?.id,
        subjectId: subject!,
        title: title.text.trim().isEmpty ? 'Untitled note' : title.text,
        body: body.text.trim().isEmpty ? 'Attached study images.' : body.text,
        document: document,
        details: widget.item?.details ?? '',
      );
      dirty = false;
      await leave();
    } catch (e) {
      if (mounted) setState(() => error = readableError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> chooseSubject() async {
    String? chosen = subject;
    await sheet(
      context,
      StatefulBuilder(
        builder: (context, set) => Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              sheetHeader(context, 'Save to a subject'),
              SubjectSelector(
                store: widget.store,
                value: chosen,
                title: 'Save this note to…',
                onChanged: (v) => set(() => chosen = v),
              ),
              PressScale(
                child: FilledButton(
                  onPressed: chosen == null
                      ? null
                      : () => Navigator.pop(context),
                  child: const Text('Use this subject'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (mounted && chosen != null) {
      setState(() => subject = chosen);
      edited();
    }
  }

  void prefix(String value) {
    final selection = body.selection;
    final offset = selection.start < 0 ? body.text.length : selection.start;
    final start = offset == 0 ? 0 : body.text.lastIndexOf('\n', offset - 1) + 1;
    final extent = selection.end < 0 ? offset : selection.end;
    final endAt = body.text.indexOf(
      '\n',
      extent > offset ? extent - 1 : extent,
    );
    final end = endAt < 0 ? body.text.length : endAt;
    final lines = body.text.substring(start, end).split('\n');
    final strip = RegExp(r'^(?:• |☐ |☑ |\d+\. )');
    final remove = lines.every(
      (line) => value == '1. '
          ? RegExp(r'^\d+\. ').hasMatch(line)
          : line.startsWith(value),
    );
    var number = 1;
    if (value == '1. ' && start > 0) {
      final previousLine = body.text.substring(0, start - 1).split('\n').last;
      final previousNumber = RegExp(r'^(\d+)\. ').firstMatch(previousLine);
      if (previousNumber != null) {
        number = int.parse(previousNumber.group(1)!) + 1;
      }
    }
    var lineStart = start, delta = 0;
    final replacements = <(int, String, String)>[];
    for (final line in lines) {
      final clean = line.replaceFirst(strip, '');
      final prefix = value == '1. ' ? '${number++}. ' : value;
      final replacement = remove ? clean : '$prefix$clean';
      replacements.add((lineStart, line, replacement));
      delta += replacement.length - line.length;
      lineStart += line.length + 1;
    }
    // Apply from the bottom so each edit shifts existing emphasis ranges correctly.
    for (final (at, line, replacement) in replacements.reversed) {
      body.value = TextEditingValue(
        text: body.text.replaceRange(at, at + line.length, replacement),
        selection: TextSelection.collapsed(offset: at + replacement.length),
      );
    }
    body.selection = TextSelection.collapsed(
      offset: (extent + delta).clamp(0, body.text.length),
    );
    editChecklist();
  }

  Future<void> format() async {
    final choice = await sheet<String>(
      context,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          sheetHeader(context, 'Text style'),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              for (final e in [
                ('bold', 'B'),
                ('underline', 'U'),
                ('heading', 'Heading'),
                ('body', 'Body'),
                ('bullets', 'Bullets'),
                ('numbers', 'Numbers'),
                ('checklist', 'Checklist'),
              ])
                PressScale(
                  child: TextButton(
                    onPressed: () => Navigator.pop(context, e.$1),
                    child: Text(e.$2),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
    if (choice == null) return;
    applyStyle(choice);
  }

  void applyStyle(String choice) {
    switch (choice) {
      case 'bullets':
        prefix('• ');
      case 'numbers':
        prefix('1. ');
      case 'checklist':
        prefix('☐ ');
      case 'body':
        final a = body.selection.start < 0 ? 0 : body.selection.start;
        final lineEnd = body.text.indexOf('\n', a);
        final b = body.selection.isCollapsed
            ? (lineEnd < 0 ? body.text.length : lineEnd)
            : body.selection.end;
        body.spans.removeWhere(
          (s) =>
              s['kind'] == 'heading' &&
              (s['start'] as int) <= b &&
              (s['end'] as int) > a,
        );
        body.refreshStyles();
      default:
        body.styleSelection(choice);
    }
    edited();
  }

  Future<void> attach() async {
    if (busy) return;
    if (attachments.length >= 100) {
      feedback(
        context,
        'A note can hold up to 100 images. Remove an attachment before adding another.',
      );
      return;
    }
    if (subject == null) {
      await chooseSubject();
      if (subject == null) return;
    }
    if (!mounted) return;
    final choice = await sheet<bool>(
      context,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          sheetHeader(context, 'Add to this note'),
          PressScale(
            child: ListTile(
              leading: const SketchIcon(Sketch.image),
              title: const Text('Choose screenshots'),
              subtitle: const Text('Android photo picker'),
              onTap: () => Navigator.pop(context, true),
            ),
          ),
          PressScale(
            child: ListTile(
              leading: const SketchIcon(Sketch.folder),
              title: const Text('Choose an image file'),
              subtitle: const Text('From Files'),
              onTap: () => Navigator.pop(context, false),
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
    if (choice == null) return;
    if (!mounted) return;
    setState(() => busy = true);
    List<IncomingFile> files = [];
    try {
      await persistDraft();
      files = await PlatformBridge.pick(images: choice);
      if (!mounted) return;
      final failures = <String>[];
      final capacity = 100 - attachments.length;
      for (final f in files.take(capacity)) {
        if (f.type != 'image') {
          failures.add('${f.name}: ${f.error ?? 'Choose an image file.'}');
          continue;
        }
        try {
          final id = await widget.store.importFile(
            f,
            subjectId: subject!,
            title: limited(f.name, 80),
            keepDuplicate: true,
          );
          final item = id == null ? null : await widget.store.item(id);
          if (item != null) {
            setState(() {
              attachments.add({'hash': item.hash, 'name': item.title});
              dirty = true;
            });
            edited();
            await persistDraft();
          }
        } catch (error) {
          failures.add('${f.name}: ${readableError(error)}');
        }
      }
      if (files.length > capacity) {
        failures.add(
          'A note can hold up to 100 images. Remaining selections were not copied.',
        );
      }
      if (failures.isNotEmpty && mounted) {
        feedback(context, failures.join('\n'));
      }
      if (mounted) edited();
    } catch (e) {
      if (mounted) feedback(context, readableError(e));
    } finally {
      if (mounted) setState(() => busy = false);
      await PlatformBridge.clearIncoming(
        files.map((f) => f.path).where((p) => p.isNotEmpty).toList(),
      ).catchError((_) {});
    }
  }

  Future<MaterialItem?> attachmentItem(Map a) async {
    final hash = a['hash'] as String?;
    if (hash != null && _attachmentItemCache.containsKey(hash)) {
      return _attachmentItemCache[hash];
    }
    final rows = await widget.store.db.rawQuery(
      'SELECT m.*,s.name AS subjectName FROM materials m JOIN subjects s ON s.id=m.subjectId WHERE m.hash=? AND m.type=\'image\' AND m.deletedUntil IS NULL LIMIT 1',
      [a['hash']],
    );
    final item = rows.isEmpty ? null : MaterialItem(rows.first);
    if (hash != null) _attachmentItemCache[hash] = item;
    return item;
  }

  void removeAttachment(Map<String, dynamic> a) {
    final targetHash = a['hash'] as String?;
    setState(() {
      attachments.removeWhere((item) => item['hash'] == targetHash);
      if (targetHash != null) _attachmentItemCache.remove(targetHash);
      if (attachmentPage >= attachments.length && attachmentPage > 0) {
        attachmentPage = attachments.length - 1;
      }
      dirty = true;
    });
    edited();
    persistDraft();
  }

  Future<void> openAttachment(MaterialItem item) async {
    final peers = <MaterialItem>[];
    for (final attachment in attachments) {
      final peer = await attachmentItem(attachment);
      if (peer != null) peers.add(peer);
    }
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) =>
            ImageViewerPage(store: widget.store, item: item, peers: peers),
      ),
    );
  }

  Future<void> attachmentActions(Map<String, dynamic> a) async {
    final item = await attachmentItem(a);
    if (!mounted) return;
    final choice = await sheet<String>(
      context,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          sheetHeader(context, a['name'] as String),
          for (final e in [
            ('open', 'Open image', 'View at full size'),
            ('remove', 'Remove from note', 'Remove from this note'),
            ('save', 'Save to Gallery', 'Choose the image location'),
          ])
            PressScale(
              child: ListTile(
                title: Text(e.$2),
                subtitle: Text(e.$3),
                onTap: () => Navigator.pop(context, e.$1),
              ),
            ),
          const SizedBox(height: 24),
        ],
      ),
    );
    if (!mounted) return;
    if (choice == 'remove') {
      removeAttachment(a);
    } else if (item == null) {
      feedback(
        context,
        'This attachment is unavailable. Its original may need importing again.',
      );
    } else if (choice == 'open') {
      await openAttachment(item);
    } else if (choice == 'save') {
      try {
        await PlatformBridge.saveImage(
          widget.store.fileFor(item.fileId!).path,
          item.filename,
        );
      } catch (e) {
        if (mounted) feedback(context, readableError(e));
      }
    }
  }

  Widget attachmentCard(
    Map<String, dynamic> a, {
    required bool isSingle,
  }) => FutureBuilder<MaterialItem?>(
    future: attachmentItem(a),
    builder: (context, snapshot) {
      final item = snapshot.data;
      final borderSide = BorderSide(
        color: Theme.of(context).colorScheme.outline.withValues(alpha: .5),
        width: 0.8,
      );
      if (snapshot.connectionState == ConnectionState.waiting && item == null) {
        return Container(
          height: isSingle ? 240 : 200,
          decoration: BoxDecoration(
            color: Theme.of(
              context,
            ).colorScheme.surfaceContainerHighest.withValues(alpha: .3),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: borderSide.color,
              width: borderSide.width,
            ),
          ),
          child: const Center(
            child: SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        );
      }
      if (item == null) {
        return Container(
          height: isSingle ? 120 : 200,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Theme.of(
              context,
            ).colorScheme.surfaceContainerHighest.withValues(alpha: .3),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: borderSide.color,
              width: borderSide.width,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const SketchIcon(Sketch.image, size: 28),
              const SizedBox(height: 8),
              Text(
                a['name'] as String? ?? 'Screenshot unavailable',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: busy ? null : () => removeAttachment(a),
                child: const Text('Remove from note'),
              ),
            ],
          ),
        );
      }

      final imageFile = widget.store.fileFor(item.fileId!);
      return PressScale(
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: borderSide.color,
              width: borderSide.width,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: .04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Stack(
              fit: StackFit.passthrough,
              children: [
                InkWell(
                  onTap: () => openAttachment(item),
                  child: SizedBox(
                    height: isSingle ? 240 : 200,
                    width: isSingle ? double.infinity : 260,
                    child: Hero(
                      tag: 'image:${item.id}',
                      child: Image(
                        image: boundedImage(imageFile, maxEdge: 1200),
                        fit: BoxFit.cover,
                        errorBuilder: (context, e, stack) => Container(
                          color: Theme.of(
                            context,
                          ).colorScheme.surfaceContainerHighest,
                          child: const Center(
                            child: SketchIcon(Sketch.image, size: 28),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 8,
                  right: 8,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          color: Theme.of(
                            context,
                          ).colorScheme.surface.withValues(alpha: .85),
                          shape: BoxShape.circle,
                        ),
                        child: IconButton(
                          tooltip: 'Attachment actions',
                          constraints: const BoxConstraints(
                            minWidth: 36,
                            minHeight: 36,
                          ),
                          padding: EdgeInsets.zero,
                          icon: const SketchIcon(Sketch.more, size: 20),
                          onPressed: busy ? null : () => attachmentActions(a),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        decoration: BoxDecoration(
                          color: Theme.of(
                            context,
                          ).colorScheme.surface.withValues(alpha: .85),
                          shape: BoxShape.circle,
                        ),
                        child: IconButton(
                          tooltip: 'Remove from note',
                          constraints: const BoxConstraints(
                            minWidth: 36,
                            minHeight: 36,
                          ),
                          padding: EdgeInsets.zero,
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: busy ? null : () => removeAttachment(a),
                        ),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: [
                          Colors.black.withValues(alpha: .6),
                          Colors.transparent,
                        ],
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            a['name'] as String? ?? item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          item.state == 'complete'
                              ? 'Text ready'
                              : 'Tap to zoom',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: .8),
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );

  Widget attachment(Map<String, dynamic> a) =>
      attachmentCard(a, isSingle: true);

  Widget attachmentsSection() {
    if (attachments.isEmpty) return const SizedBox.shrink();
    if (attachments.length == 1) {
      return Padding(
        padding: const EdgeInsets.only(top: 20),
        child: FadeIn(child: attachmentCard(attachments.first, isSingle: true)),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Screenshots (${attachments.length})',
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
              const Spacer(),
              Text(
                'Tap to zoom',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 204,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              itemCount: attachments.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, i) => SizedBox(
                width: 260,
                child: attachmentCard(attachments[i], isSingle: false),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void toggleHighlight() {
    if (busy) return;
    if (body.selection.isCollapsed) {
      final pos = body.selection.baseOffset;
      if (pos >= 0 && pos <= body.text.length && body.text.isNotEmpty) {
        var start = (pos == body.text.length) ? pos - 1 : pos;
        if (start < 0) start = 0;
        if (RegExp(r'\s').hasMatch(body.text[start]) && start > 0) {
          start--;
        }
        if (!RegExp(r'\s').hasMatch(body.text[start])) {
          var wordStart = start;
          while (wordStart > 0 &&
              !RegExp(r'\s').hasMatch(body.text[wordStart - 1])) {
            wordStart--;
          }
          var wordEnd = start;
          while (wordEnd < body.text.length &&
              !RegExp(r'\s').hasMatch(body.text[wordEnd])) {
            wordEnd++;
          }
          if (wordEnd > wordStart) {
            body.selection = TextSelection(
              baseOffset: wordStart,
              extentOffset: wordEnd,
            );
            body.styleSelection('highlight');
            edited();
            return;
          }
        }
      }
      feedback(context, 'Place cursor on a word or select text to highlight.');
    } else {
      body.styleSelection('highlight');
      edited();
    }
  }

  Widget _buildMainBar() => Row(
    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
    children: [
      SketchButton(
        Sketch.text,
        label: 'Text style',
        onPressed: busy ? null : format,
      ),
      SketchButton(
        Sketch.checklist,
        label: 'Add checklist',
        onPressed: busy ? null : () => prefix('☐ '),
      ),
      SketchButton(
        Sketch.marker,
        label: 'Highlight selection',
        onPressed: busy ? null : toggleHighlight,
      ),
      SketchButton(
        Sketch.image,
        label: 'Add images',
        onPressed: busy ? null : attach,
      ),
      IconButton(
        tooltip: 'Hide keyboard',
        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
        onPressed: () => FocusScope.of(context).unfocus(),
        icon: const RotatedBox(
          quarterTurns: 1,
          child: SketchIcon(Sketch.arrow, size: 20),
        ),
      ),
    ],
  );

  Widget _buildTypographyBar() => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    physics: const BouncingScrollPhysics(),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Back to tools',
          icon: const SketchIcon(Sketch.back, size: 20),
          onPressed: () => setState(() => _showTypographyBar = false),
        ),
        const SizedBox(width: 4),
        Container(
          height: 24,
          width: 1,
          color: Theme.of(context).colorScheme.outline.withValues(alpha: .3),
        ),
        const SizedBox(width: 4),
        for (final e in [
          ('bold', 'B'),
          ('underline', 'U'),
          ('heading', 'Heading'),
          ('body', 'Body'),
          ('bullets', 'Bullets'),
          ('numbers', 'Numbers'),
          ('checklist', 'Checklist'),
        ])
          PressScale(
            child: TextButton(
              onPressed: busy ? null : () => applyStyle(e.$1),
              style: TextButton.styleFrom(
                minimumSize: const Size(36, 36),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(
                e.$2,
                style: TextStyle(
                  fontWeight: e.$1 == 'bold' || e.$1 == 'heading'
                      ? FontWeight.w700
                      : FontWeight.w500,
                  fontSize: 14,
                ),
              ),
            ),
          ),
      ],
    ),
  );
  @override
  Widget build(BuildContext context) => PopScope(
    canPop: allowPop || (!dirty && !busy),
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) back();
    },
    child: Scaffold(
      appBar: AppBar(
        leading: SketchButton(Sketch.back, label: 'Back', onPressed: back),
        title: FadeThrough(
          identity: (dirty, widget.item == null),
          child: Text(
            dirty
                ? 'Draft on this phone'
                : widget.item == null
                ? 'New note · Not saved'
                : 'Saved on this phone',
          ),
        ),
        actions: [
          PressScale(
            child: TextButton(
              onPressed: busy || !loaded ? null : save,
              child: Text(busy ? 'Saving…' : 'Done'),
            ),
          ),
        ],
      ),      body: !loaded
          ? const Center(
              child: DelayedLoader(child: CircularProgressIndicator()),
            )
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
                  children: [
                    TextField(
                      controller: title,
                      enabled: !busy,
                      maxLength: 80,
                      maxLines: null,
                      style: Theme.of(context).textTheme.headlineMedium,
                      decoration: const InputDecoration(
                        hintText: 'Untitled note',
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        counterText: '',
                      ),
                    ),
                    if (draftRestored)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: Text(
                          'A draft from this phone is open here. Press Done to save it to your library.',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                    Wrap(
                      spacing: 13,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        FutureBuilder<List<Subject>>(
                          future: subjectsFuture,
                          builder: (context, s) => PressScale(
                            child: OutlinedButton(
                              onPressed: busy ? null : chooseSubject,
                              child: Text(
                                s.data
                                        ?.where((s) => s.id == subject)
                                        .firstOrNull
                                        ?.name ??
                                    'Choose subject',
                              ),
                            ),
                          ),
                        ),
                        ValueListenableBuilder<int>(
                          valueListenable: _wordCountNotifier,
                          builder: (context, count, _) => Text('$count words'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    if (!editingChecklist &&
                        body.text
                            .split('\n')
                            .any(
                              (line) =>
                                  line.startsWith('☐ ') ||
                                  line.startsWith('☑ '),
                            ))
                      checklistBody()
                    else
                      TextField(
                        controller: body,
                        enabled: !busy,
                        focusNode: bodyFocus,
                        minLines: 8,
                        maxLines: null,
                        maxLength: 20000,
                        style: Theme.of(context).textTheme.bodyLarge,
                        decoration: const InputDecoration(
                          hintText: 'Write something you want to remember…',
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          counterText: '',
                        ),
                      ),
                    attachmentsSection(),
                    if (widget.item == null)
                      const Padding(
                        padding: EdgeInsets.only(top: 20),
                        child: Text(
                          'Your note stays on this phone. Add an image from the tool bar.',
                        ),
                      ),
                    if (error != null) Text(error!),
                  ],
                ),
              ),
            ),
      bottomNavigationBar: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SafeArea(
          child: AnimatedContainer(
            duration: Motion.time(context, Motion.fast),
            curve: Motion.easeOut,
            padding: EdgeInsets.symmetric(
              horizontal: MediaQuery.viewInsetsOf(context).bottom > 0 ? 10 : 20,
              vertical: 8,
            ),
            child: Center(
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: StudliFrost(
                  radius: 30,
                  child: AnimatedSize(
                    duration: Motion.time(context, Motion.fast),
                    curve: Motion.easeOut,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      child: _showTypographyBar
                          ? _buildTypographyBar()
                          : _buildMainBar(),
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
