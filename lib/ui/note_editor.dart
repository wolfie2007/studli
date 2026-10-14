import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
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
  String? subject, error;
  Timer? debounce;
  bool busy = false, dirty = false, allowPop = false, loaded = false;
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

  Future<void> persistDraft() => widget.store.lock.synchronized(
    () => widget.store.putValue(draftKey, {
      'title': title.text,
      'body': body.text,
      'subjectId': subject,
      'document': document,
    }),
  );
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

  Future<void> back() async {
    if (busy) return;
    if (!dirty) {
      await leave();
      return;
    }
    final choice = await studliDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Keep your changes?'),
        content: const Text('This note has edits that have not been saved.'),
        actions: [
          PressScale(
            child: TextButton(
              onPressed: () => Navigator.pop(context, 'discard'),
              child: const Text('Discard changes'),
            ),
          ),
          PressScale(
            child: TextButton(
              onPressed: () => Navigator.pop(context, 'draft'),
              child: const Text('Keep draft'),
            ),
          ),
          PressScale(
            child: FilledButton(
              onPressed: () => Navigator.pop(context, 'save'),
              child: const Text('Save note'),
            ),
          ),
        ],
      ),
    );
    if (choice == 'save') {
      await save();
      return;
    }
    if (choice == 'draft') await persistDraft();
    if (choice == 'discard') {
      debounce?.cancel();
      await widget.store.lock.synchronized(
        () => widget.store.db.delete(
          'meta',
          where: 'key=?',
          whereArgs: [draftKey],
        ),
      );
    }
    if (choice == 'draft' || choice == 'discard') await leave();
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
      if (subject == null) return;
    }
    if (body.text.trim().isEmpty && attachments.isEmpty) {
      setState(() => error = 'Write something or add an image before saving.');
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
      if (mounted) Motion.haptic(context, kind: HapticKind.medium);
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
            attachments.add({'hash': item.hash, 'name': item.title});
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
            ('remove', 'Remove from note', 'Keep the screenshot file'),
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
      attachments.remove(a);
      edited();
    } else if (item == null) {
      feedback(
        context,
        'This attachment is unavailable. Its original may need importing again.',
      );
    } else if (choice == 'open') {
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

  Widget attachment(Map<String, dynamic> a) => FutureBuilder<MaterialItem?>(
    future: attachmentItem(a),
    builder: (context, snapshot) => Container(
      margin: const EdgeInsets.only(top: 16),
      decoration: BoxDecoration(
        border: Border.all(color: Theme.of(context).colorScheme.outline),
        borderRadius: BorderRadius.circular(16),
      ),
      child: PressScale(
        child: ListTile(
          contentPadding: const EdgeInsets.all(10),
          leading: snapshot.data?.fileId == null
              ? const SketchIcon(Sketch.image)
              : SharedElement(
                  tag: 'image:${snapshot.data!.id}',
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image(
                      image: boundedImage(
                        widget.store.fileFor(snapshot.data!.fileId!),
                        maxEdge: 200,
                      ),
                      width: 74,
                      height: 54,
                      fit: BoxFit.cover,
                      errorBuilder: (context, e, stack) =>
                          const SketchIcon(Sketch.image),
                    ),
                  ),
                ),
          title: Text(
            a['name'] as String,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(
            snapshot.data?.state == 'complete'
                ? 'Screenshot · Text ready'
                : 'Screenshot · ${snapshot.data?.coverage ?? 'Unavailable'}',
          ),
          trailing: SketchButton(
            Sketch.more,
            label: 'Attachment actions',
            onPressed: busy ? null : () => attachmentActions(a),
          ),
        ),
      ),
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
      ),
      body: !loaded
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
                    if (attachments.length == 1)
                      StaggerIn(index: 0, child: attachment(attachments.first))
                    else if (attachments.length > 1) ...[
                      SizedBox(
                        height:
                            (MediaQuery.textScalerOf(context).scale(16) * 7 +
                                    54)
                                .clamp(166, 380),
                        child: PageView.builder(
                          controller: attachmentPager,
                          physics: const MotionPagePhysics(),
                          itemCount: attachments.length,
                          onPageChanged: (page) {
                            setState(() => attachmentPage = page);
                            Motion.haptic(context);
                          },
                          itemBuilder: (context, i) => Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 2),
                            child: attachment(attachments[i]),
                          ),
                        ),
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SketchButton(
                            Sketch.back,
                            label: 'Previous attachment',
                            onPressed: attachmentPage > 0
                                ? () => attachmentPager.previousPage(
                                    duration: Motion.time(context, Motion.base),
                                    curve: Motion.easeOut,
                                  )
                                : null,
                          ),
                          Text('${attachmentPage + 1} / ${attachments.length}'),
                          SketchButton(
                            Sketch.arrow,
                            label: 'Next attachment',
                            onPressed: attachmentPage < attachments.length - 1
                                ? () => attachmentPager.nextPage(
                                    duration: Motion.time(context, Motion.base),
                                    curve: Motion.easeOut,
                                  )
                                : null,
                          ),
                        ],
                      ),
                    ],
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
      bottomNavigationBar: AnimatedPadding(
        duration: Motion.time(context, const Duration(milliseconds: 250)),
        curve: Curves.fastEaseInToSlowEaseOut,
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SafeArea(
          child: Center(
            heightFactor: 1,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(32, 8, 32, 16),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 500),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(40),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: Theme.of(context).brightness == Brightness.dark
                              ? .35
                              : .12,
                        ),
                        blurRadius: 18,
                        offset: const Offset(0, 6),
                        spreadRadius: -2,
                      ),
                    ],
                  ),
                  child: GlassContainer(
                    useOwnLayer: true,
                    shape: const LiquidRoundedSuperellipse(borderRadius: 40),
                    settings: LiquidGlassSettings(
                      thickness: 26,
                      blur: 4,
                      refractiveIndex: 1.25,
                      chromaticAberration: 0.28,
                      glassColor: Theme.of(context).colorScheme.surface
                          .withValues(
                            alpha:
                                Theme.of(context).brightness == Brightness.dark
                                ? .80
                                : .88,
                          ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      child: Row(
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
                            onPressed: busy
                                ? null
                                : () {
                                    if (body.selection.isCollapsed) {
                                      feedback(
                                        context,
                                        'Select the words you want to highlight.',
                                      );
                                    } else {
                                      body.styleSelection('highlight');
                                      edited();
                                    }
                                  },
                          ),
                          SketchButton(
                            Sketch.image,
                            label: 'Add images',
                            onPressed: busy ? null : attach,
                          ),
                          SketchButton(
                            Sketch.close,
                            label: 'Hide keyboard',
                            onPressed: () => FocusScope.of(context).unfocus(),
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
}
