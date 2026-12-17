import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/library_store.dart';
import '../core/models.dart';
import '../core/note_drafts.dart';
import '../core/platform_bridge.dart';
import 'design.dart';
import 'motion_image_viewer.dart';
import 'note_text_controller.dart';
import 'note_toolbar.dart';
import 'subject_forms.dart';

export 'note_text_controller.dart';

Future<void> resumeNoteDraft(BuildContext context, LibraryStore store) async {
  try {
    final drafts = await store.newDrafts();
    final subjects = {for (final s in await store.subjects()) s.id: s.name};
    if (!context.mounted || drafts.isEmpty) return;
    final localizations = MaterialLocalizations.of(context);
    final selected = await sheet<NewNoteDraft>(
      context,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          sheetHeader(context, 'Drafts'),
          for (final draft in drafts)
            if (draft.unavailable)
              const ListTile(enabled: false, title: Text('Draft unreadable'))
            else
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                title: Text(
                  draft.title.isEmpty ? 'Untitled note' : draft.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  [
                    subjects[draft.subjectId] ?? 'No subject',
                    if (draft.modified case final time?)
                      localizations.formatShortDate(time),
                  ].join(' · '),
                ),
                trailing: const SketchIcon(Sketch.arrow, size: 20),
                onTap: () => Navigator.pop(context, draft),
              ),
          const SizedBox(height: 24),
        ],
      ),
    );
    if (!context.mounted || selected == null) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => NoteEditorPage(store: store, newDraftId: selected.id),
      ),
    );
  } catch (e) {
    if (context.mounted) feedback(context, readableError(e));
  }
}

class _NoteSnapshot {
  final String text;
  final List<Map<String, dynamic>> spans;
  final TextSelection selection;
  _NoteSnapshot(this.text, this.spans, this.selection);
}

class NoteEditorPage extends StatefulWidget {
  final LibraryStore store;
  final String? subjectId;
  final MaterialItem? item;
  final String? newDraftId;
  const NoteEditorPage({
    super.key,
    required this.store,
    this.subjectId,
    this.item,
    this.newDraftId,
  }) : assert(item == null || newDraftId == null);
  @override
  State<NoteEditorPage> createState() => _NoteEditorPageState();
}

class _NoteEditorPageState extends State<NoteEditorPage>
    with WidgetsBindingObserver {
  final title = TextEditingController();
  final body = NoteTextController();
  final bodyFocus = FocusNode();
  final titleFocus = FocusNode();
  final attachments = <Map<String, dynamic>>[];
  final _attachmentsKey = GlobalKey();
  final Map<String, MaterialItem?> _attachmentItemCache = {};
  final ValueNotifier<int> _wordCountNotifier = ValueNotifier<int>(0);
  final List<_NoteSnapshot> _undo = [];
  final List<_NoteSnapshot> _redo = [];

  bool editingChecklist = false;
  bool typing = false;
  bool showFormatBar = false;
  bool busy = false;
  bool dirty = false;
  bool loaded = false;
  bool draftRestored = false;
  bool _leaving = false;
  bool _closing = false;
  bool _loadFailed = false;
  bool _applyingFormat = false;
  String? subject, error;
  String _lastCountedText = '';
  Timer? _draftTimer, _wordTimer;
  late Future<List<Subject>> subjectsFuture = widget.store.subjects();

  late final String? _newDraftId = widget.item == null
      ? widget.newDraftId ?? uuid.v4()
      : null;
  late final String draftKey = widget.item == null
      ? 'draft:new:$_newDraftId'
      : 'draft:${widget.item!.id}';
  String _previousTitle = '', _previousBody = '';
  int _revision = 0, _persisted = 0;
  bool _finalizing = false;
  static const _draftError = 'Draft could not be saved. Try again.';
  String get document =>
      jsonEncode({'spans': body.spans, 'attachments': attachments});
  bool get hasContent =>
      title.text.trim().isNotEmpty ||
      body.text.trim().isNotEmpty ||
      attachments.isNotEmpty;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.store.subjectsNotifier.addListener(subjectsChanged);
    if (widget.item != null) {
      widget.store.itemNotifier(widget.item!.id).addListener(itemChanged);
    }
    bodyFocus.addListener(focusChanged);
    titleFocus.addListener(focusChanged);
    load();
  }

  void subjectsChanged() {
    if (mounted) {
      setState(() {
        subjectsFuture = widget.store.subjects();
      });
    }
  }

  void itemChanged() {
    if (mounted) setState(() {});
  }

  void focusChanged() {
    if (!mounted) return;
    setState(() {
      typing = bodyFocus.hasFocus || titleFocus.hasFocus;
      if (!bodyFocus.hasFocus) {
        editingChecklist = false;
        showFormatBar = false;
      }
    });
  }

  Map<String, dynamic> _document(String? encoded) {
    try {
      final data = jsonDecode(
        encoded == null || encoded.isEmpty ? '{}' : encoded,
      );
      return data is Map ? Map<String, dynamic>.from(data) : {};
    } catch (_) {
      return {};
    }
  }

  List<Map<String, dynamic>> _spansFrom(Map<String, dynamic> doc) =>
      (doc['spans'] as List? ?? [])
          .whereType<Map>()
          .map((span) => Map<String, dynamic>.from(span))
          .toList();

  List<Map<String, dynamic>> _attachmentsFrom(Map<String, dynamic> doc) =>
      (doc['attachments'] as List? ?? [])
          .whereType<Map>()
          .map((attachment) => Map<String, dynamic>.from(attachment))
          .toList();

  Future<void> load() async {
    if (_loadFailed) setState(() => _loadFailed = false);
    try {
      await _loadDraft();
    } catch (_) {
      if (mounted) setState(() => _loadFailed = true);
    }
  }

  Future<void> _loadDraft() async {
    final draft = await widget.store.value(draftKey) as Map?;
    if (!mounted) return;
    if (widget.newDraftId != null && draft == null) {
      throw const FormatException('This draft is unavailable.');
    }
    final encoded = draft?['document'] as String?;
    if (encoded != null && encoded.isNotEmpty && jsonDecode(encoded) is! Map) {
      throw const FormatException('Invalid draft document.');
    }
    final doc = _document(
      draft?['document'] as String? ?? widget.item?.document ?? '{}',
    );
    title.text = draft?['title'] as String? ?? widget.item?.title ?? '';
    body.load(
      draft?['body'] as String? ?? widget.item?.body ?? '',
      _spansFrom(doc),
    );
    attachments
      ..clear()
      ..addAll(_attachmentsFrom(doc));
    subject =
        draft?['subjectId'] as String? ??
        widget.item?.subjectId ??
        widget.subjectId;
    if (draft != null && subject != null) {
      final subjects = await subjectsFuture;
      if (!mounted) return;
      if (!subjects.any((s) => s.id == subject)) subject = null;
    }
    _previousTitle = title.text;
    _previousBody = body.text;
    title.addListener(_textChanged);
    body.addListener(_textChanged);
    _lastCountedText = body.text;
    _wordCountNotifier.value = words(body.text).length;
    setState(() {
      loaded = true;
      dirty = draft != null;
      draftRestored = draft != null;
    });
  }

  void _scheduleWordCount({bool immediate = false}) {
    _wordTimer?.cancel();
    if (immediate) {
      _lastCountedText = body.text;
      _wordCountNotifier.value = words(body.text).length;
      return;
    }
    if (body.text == _lastCountedText) return;
    _wordTimer = Timer(const Duration(milliseconds: 220), () {
      if (!mounted) return;
      _lastCountedText = body.text;
      _wordCountNotifier.value = words(body.text).length;
    });
  }

  void _textChanged() {
    // Controller notifications also include selection and composing ranges.
    // Track the text even during undo/load so the next caret move stays inert.
    if (_previousTitle == title.text && _previousBody == body.text) return;
    _previousTitle = title.text;
    _previousBody = body.text;
    edited();
  }

  void edited({bool clearHistory = true}) {
    if (!mounted || _applyingFormat) return;
    _revision++;
    final hadHistory = _undo.isNotEmpty || _redo.isNotEmpty;
    if (clearHistory) {
      _undo.clear();
      _redo.clear();
    }
    var changed = hadHistory && clearHistory;
    if (!dirty) {
      dirty = true;
      changed = true;
    }
    if (error != null && error != _draftError) {
      error = null;
      changed = true;
    }
    if (changed) setState(() {});
    _scheduleWordCount();
    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(milliseconds: 350), _autosave);
  }

  Future<void> persistDraft() async {
    _draftTimer?.cancel();
    if (_persisted == _revision) return;
    final revision = _revision;
    if (!hasContent) {
      await widget.store.removeValue(draftKey);
    } else {
      await widget.store.putValue(draftKey, {
        'title': title.text,
        'body': body.text,
        'subjectId': subject,
        'document': document,
        'modified': DateTime.now().millisecondsSinceEpoch,
      });
    }
    _persisted = revision;
  }

  Future<void> _autosave() async {
    if (_finalizing) return;
    final revision = _revision;
    try {
      await persistDraft();
      if (mounted && revision == _revision && error == _draftError) {
        setState(() => error = null);
      }
    } catch (_) {
      if (mounted && !_finalizing && revision == _revision) {
        setState(() => error = _draftError);
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && dirty) {
      _draftTimer?.cancel();
      unawaited(_autosave());
    }
  }

  @override
  void dispose() {
    if (dirty) {
      _draftTimer?.cancel();
      unawaited(_autosave());
    }
    WidgetsBinding.instance.removeObserver(this);
    widget.store.subjectsNotifier.removeListener(subjectsChanged);
    if (widget.item != null) {
      widget.store.itemNotifier(widget.item!.id).removeListener(itemChanged);
    }
    _draftTimer?.cancel();
    _wordTimer?.cancel();
    _wordCountNotifier.dispose();
    title.dispose();
    body.dispose();
    bodyFocus.removeListener(focusChanged);
    bodyFocus.dispose();
    titleFocus.removeListener(focusChanged);
    titleFocus.dispose();
    super.dispose();
  }

  _NoteSnapshot _snapshot() => _NoteSnapshot(
    body.text,
    body.spans.map((span) => Map<String, dynamic>.from(span)).toList(),
    body.selection,
  );

  void _record(_NoteSnapshot snapshot) {
    _undo.add(snapshot);
    if (_undo.length > 40) _undo.removeAt(0);
    _redo.clear();
  }

  void _restore(_NoteSnapshot snapshot) {
    _applyingFormat = true;
    body.restore(snapshot.text, snapshot.spans, snapshot.selection);
    _applyingFormat = false;
    edited(clearHistory: false);
    setState(() {});
  }

  bool _change(bool Function() change) {
    final before = _snapshot();
    _applyingFormat = true;
    final changed = change();
    _applyingFormat = false;
    if (!changed) return false;
    _record(before);
    edited(clearHistory: false);
    setState(() {});
    return true;
  }

  void _undoFormat() {
    if (_undo.isEmpty) return;
    final current = _snapshot();
    final snapshot = _undo.removeLast();
    _redo.add(current);
    if (_redo.length > 40) _redo.removeAt(0);
    _restore(snapshot);
  }

  void _redoFormat() {
    if (_redo.isEmpty) return;
    final current = _snapshot();
    final snapshot = _redo.removeLast();
    _undo.add(current);
    if (_undo.length > 40) _undo.removeAt(0);
    _restore(snapshot);
  }

  void _showEditor({int? caret}) {
    final at = caret ?? (body.selection.start < 0 ? body.text.length : null);
    if (at != null) {
      body.selection = TextSelection.collapsed(
        offset: at.clamp(0, body.text.length),
      );
    }
    if (!editingChecklist || !showFormatBar) {
      setState(() {
        editingChecklist = true;
        showFormatBar = true;
      });
    }
    // FocusNode queues the request if the checklist is still switching to
    // its editor. Never replay the old selection after a prefix edit.
    bodyFocus.requestFocus();
    _revealCaret();
  }

  bool _revealPending = false;
  void _revealCaret() {
    if (_revealPending) return;
    _revealPending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _revealPending = false;
      if (!mounted || !bodyFocus.hasFocus || !body.selection.isValid) return;
      final editor = bodyFocus.context
          ?.findAncestorStateOfType<EditableTextState>();
      editor?.bringIntoView(body.selection.extent);
    });
  }

  void editChecklistAt(int offset) {
    if (busy) return;
    _showEditor(caret: offset);
  }

  void openStyle() => _showEditor();

  void _applyKind(String kind) {
    if (busy) return;
    if (body.selection.isCollapsed && kind != 'heading') {
      feedback(context, 'Select words first.');
      return;
    }
    if (!_change(() => body.toggleStyle(kind))) {
      feedback(
        context,
        kind == 'heading' ? 'Write a line first.' : 'Select words first.',
      );
    }
  }

  void _applyHeading() => _applyKind('heading');

  void _applyBody() {
    if (busy) return;
    _change(body.removeHeading);
  }

  void _applyPrefix(String prefix) {
    if (busy) return;
    _showEditor();
    _change(() => body.toggleLinePrefix(prefix));
  }

  void _clearFormatting() {
    if (busy) return;
    _change(body.clearSelection);
  }

  void toggleHighlight() {
    if (busy) return;
    if (!bodyFocus.hasFocus && !editingChecklist) {
      _showEditor(caret: body.text.length);
      feedback(context, 'Select words to highlight.');
      return;
    }
    if (body.selection.isCollapsed) {
      final word = body.wordAt(body.selection.start);
      if (word == null) {
        feedback(context, 'Select words to highlight.');
        return;
      }
      body.selection = word;
    }
    if (!_change(() => body.toggleStyle('highlight'))) {
      feedback(context, 'Select words to highlight.');
    }
  }

  void addChecklist() {
    if (busy) return;
    _showEditor();
    _change(() => body.toggleLinePrefix('☐ '));
  }

  Future<bool> _chooseSubject({bool forSave = false}) async {
    final chosen = await pickSubject(
      context,
      widget.store,
      value: subject,
      title: forSave ? 'Save to subject' : 'Choose subject',
    );
    if (chosen == null || !mounted) return false;
    if (chosen != subject) {
      setState(() => subject = chosen);
      edited(clearHistory: false);
    }
    return true;
  }

  Future<void> back() => leave();

  Future<void> leave() async {
    if (busy || _leaving) return;
    _closing = true;
    setState(() => busy = true);
    _draftTimer?.cancel();
    _wordTimer?.cancel();
    if (dirty) {
      try {
        await persistDraft();
        dirty = false;
      } catch (_) {
        _closing = false;
        if (mounted) {
          setState(() {
            busy = false;
            error = _draftError;
          });
        }
        return;
      }
    }
    await _finish();
  }

  Future<void> _finish() async {
    try {
      await widget.store.setSetting('resumeItem', null);
    } catch (_) {}
    if (!mounted || _leaving) return;
    setState(() => _leaving = true);
    Navigator.pop(context);
  }

  Future<void> save() async {
    if (busy || _leaving) return;
    if (!hasContent) {
      setState(() => error = 'Add a title, some words, or an image.');
      return;
    }
    if (subject == null && !await _chooseSubject(forSave: true)) return;
    if (!mounted || busy || _leaving) return;
    _draftTimer?.cancel();
    _finalizing = true;
    setState(() => busy = true);
    try {
      await widget.store.saveNote(
        id: widget.item?.id,
        newDraftId: _newDraftId,
        subjectId: subject!,
        title: title.text.trim().isEmpty ? 'Untitled note' : title.text.trim(),
        body: body.text,
        document: document,
        details: widget.item?.details ?? '',
      );
      dirty = false;
      await _finish();
    } catch (e) {
      _finalizing = false;
      if (mounted && dirty) unawaited(_autosave());
      if (mounted) setState(() => error = readableError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void _resetClean(MaterialItem? saved) {
    _applyingFormat = true;
    _undo.clear();
    _redo.clear();
    title.text = saved?.title ?? '';
    final doc = _document(saved?.document);
    body.load(saved?.body ?? '', _spansFrom(doc));
    attachments
      ..clear()
      ..addAll(_attachmentsFrom(doc));
    subject = saved?.subjectId ?? widget.subjectId;
    _persisted = ++_revision;
    _applyingFormat = false;
    _attachmentItemCache.clear();
    _lastCountedText = body.text;
    _wordCountNotifier.value = words(body.text).length;
    dirty = false;
    draftRestored = false;
    error = null;
    editingChecklist = false;
    showFormatBar = false;
  }

  Future<void> discardDraft() async {
    if (busy) return;
    final scheme = Theme.of(context).colorScheme;
    final confirmed = await studliDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard draft?'),
        content: Text(
          widget.item == null
              ? 'This new note will not be kept.'
              : 'The saved note stays as it was.',
        ),
        actions: [
          PressScale(
            child: TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
          ),
          PressScale(
            child: FilledButton(
              onPressed: () => Navigator.pop(context, true),
              style: FilledButton.styleFrom(
                backgroundColor: scheme.error,
                foregroundColor: scheme.onError,
              ),
              child: const Text('Discard'),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => busy = true);
    _finalizing = true;
    _draftTimer?.cancel();
    try {
      final saved = widget.item == null
          ? null
          : await widget.store.item(widget.item!.id);
      if (widget.item != null && saved == null) {
        throw const FormatException('The saved note is unavailable.');
      }
      await widget.store.removeValue(draftKey);
      if (mounted) setState(() => _resetClean(saved));
    } catch (e) {
      if (mounted) setState(() => error = readableError(e));
    } finally {
      _finalizing = false;
      if (mounted) setState(() => busy = false);
    }
  }

  void _scrollToAttachments() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _attachmentsKey.currentContext;
      if (!mounted || target == null) return;
      Scrollable.ensureVisible(
        target,
        alignment: .15,
        duration: Motion.time(context, Motion.base),
        curve: Motion.easeOut,
      );
    });
  }

  Future<void> attach() async {
    if (busy) return;
    if (attachments.length >= 100) {
      feedback(
        context,
        'A note can hold up to 100 images. Remove one before adding another.',
      );
      return;
    }
    if (subject == null && !await _chooseSubject()) return;
    if (!mounted) return;
    final choice = await sheet<bool>(
      context,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          sheetHeader(context, 'Add images'),
          PressScale(
            child: ListTile(
              leading: const SketchIcon(Sketch.image),
              title: const Text('Choose photos'),
              onTap: () => Navigator.pop(context, true),
            ),
          ),
          PressScale(
            child: ListTile(
              leading: const SketchIcon(Sketch.folder),
              title: const Text('Choose files'),
              onTap: () => Navigator.pop(context, false),
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    setState(() => busy = true);
    List<IncomingFile> files = [];
    var added = 0;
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
            added++;
            edited();
            await _autosave();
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
      if (!mounted) return;
      if (failures.isNotEmpty) {
        feedback(context, failures.join('\n'));
      } else if (added > 0) {
        feedback(context, added == 1 ? 'Image added.' : '$added images added.');
      }
      if (added > 0) _scrollToAttachments();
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
    final item = hash == null
        ? null
        : await widget.store.materialWithHash(hash, type: 'image');
    if (hash != null) _attachmentItemCache[hash] = item;
    return item;
  }

  void removeAttachment(Map<String, dynamic> a) {
    final index = attachments.indexOf(a);
    if (index < 0) return;
    setState(() {
      attachments.removeAt(index);
      dirty = true;
    });
    edited();
    unawaited(_autosave());
    feedback(
      context,
      'Image removed.',
      action: SnackBarAction(
        label: 'Undo',
        onPressed: () {
          if (!mounted || busy || _leaving) return;
          setState(() {
            attachments.insert(
              index.clamp(0, attachments.length),
              Map<String, dynamic>.from(a),
            );
            dirty = true;
          });
          edited();
          unawaited(_autosave());
        },
      ),
    );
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
    final name = (a['name'] as String?)?.trim();
    final scheme = Theme.of(context).colorScheme;
    final choice = await sheet<String>(
      context,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          sheetHeader(context, name == null || name.isEmpty ? 'Image' : name),
          PressScale(
            child: ListTile(
              leading: const SketchIcon(Sketch.share),
              title: const Text('Open image'),
              onTap: () => Navigator.pop(context, 'open'),
            ),
          ),
          PressScale(
            child: ListTile(
              leading: const SketchIcon(Sketch.image),
              title: const Text('Save to Gallery'),
              onTap: () => Navigator.pop(context, 'save'),
            ),
          ),
          PressScale(
            child: ListTile(
              leading: SketchIcon(Sketch.trash, color: scheme.error),
              title: Text(
                'Remove from note',
                style: TextStyle(
                  color: scheme.error,
                  fontWeight: FontWeight.w600,
                ),
              ),
              onTap: () => Navigator.pop(context, 'remove'),
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'remove') {
      removeAttachment(a);
      return;
    }
    if (item == null || item.fileId == null) {
      feedback(
        context,
        'This image is unavailable. Import it again to use it.',
      );
      return;
    }
    if (choice == 'open') {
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

  Widget attachmentCard(Map<String, dynamic> a, {required bool isSingle}) =>
      FutureBuilder<MaterialItem?>(
        future: attachmentItem(a),
        builder: (context, snapshot) {
          final item = snapshot.data;
          final scheme = Theme.of(context).colorScheme;
          final borderSide = BorderSide(
            color: scheme.outline.withValues(alpha: .5),
            width: .8,
          );
          if (snapshot.connectionState == ConnectionState.waiting &&
              item == null) {
            return Container(
              height: isSingle ? 240 : 200,
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest.withValues(alpha: .3),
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
                color: scheme.surfaceContainerHighest.withValues(alpha: .3),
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
                    (a['name'] as String?)?.trim().isNotEmpty == true
                        ? a['name'] as String
                        : 'Image unavailable',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 8),
                  PressScale(
                    child: TextButton(
                      onPressed: busy ? null : () => removeAttachment(a),
                      child: const Text('Remove from note'),
                    ),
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
                              color: scheme.surfaceContainerHighest,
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
                      child: Container(
                        decoration: BoxDecoration(
                          color: scheme.surface.withValues(alpha: .88),
                          shape: BoxShape.circle,
                        ),
                        child: PressScale(
                          child: IconButton(
                            tooltip: 'Image actions',
                            constraints: const BoxConstraints(
                              minWidth: 44,
                              minHeight: 44,
                            ),
                            padding: EdgeInsets.zero,
                            icon: const SketchIcon(Sketch.more, size: 20),
                            onPressed: busy ? null : () => attachmentActions(a),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: IgnorePointer(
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
                          child: Text(
                            (a['name'] as String?)?.trim().isNotEmpty == true
                                ? a['name'] as String
                                : item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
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

  Widget attachmentsSection() {
    if (attachments.isEmpty) return const SizedBox.shrink();
    if (attachments.length == 1) {
      return Padding(
        key: _attachmentsKey,
        padding: const EdgeInsets.only(top: 20),
        child: FadeIn(child: attachmentCard(attachments.first, isSingle: true)),
      );
    }
    return Padding(
      key: _attachmentsKey,
      padding: const EdgeInsets.only(top: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Images (${attachments.length})',
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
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

  void _toggleChecklistAt(int start, bool checked) {
    if (busy) return;
    setState(() {
      body.value = body.value.copyWith(
        text: body.text.replaceRange(start, start + 1, checked ? '☐' : '☑'),
      );
    });
  }

  Widget checklistBody() {
    var offset = 0;
    final scheme = Theme.of(context).colorScheme;
    final base = Theme.of(
      context,
    ).textTheme.bodyLarge?.copyWith(height: 1.35, letterSpacing: -0.1);
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: busy ? null : () => editChecklistAt(body.text.length),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final line in body.text.split('\n'))
            (() {
              final start = offset;
              offset += line.length + 1;
              final check = line.startsWith('☐ ') || line.startsWith('☑ ');
              final isChecked = line.startsWith('☑ ');
              final textStart = start + (check ? 2 : 0);
              final text = Text.rich(
                body.rangeSpan(
                  textStart,
                  start + line.length,
                  style: base,
                  highlightFill: NoteTextController.highlightFill(scheme),
                  highlightInk: NoteTextController.highlightInk(scheme),
                ),
              );
              if (!check) {
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: busy ? null : () => editChecklistAt(textStart),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 28),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: text,
                    ),
                  ),
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 48,
                    height: 48,
                    child: Center(
                      child: Semantics(
                        label: isChecked ? 'Uncheck item' : 'Check item',
                        child: LivingInkCheckbox(
                          checked: isChecked,
                          onChanged: busy
                              ? null
                              : (_) => _toggleChecklistAt(start, isChecked),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: busy ? null : () => editChecklistAt(textStart),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: CheckStrike(checked: isChecked, child: text),
                      ),
                    ),
                  ),
                ],
              );
            })(),
          const SizedBox(height: 80, width: double.infinity),
        ],
      ),
    );
  }

  Widget subjectButton() => FutureBuilder<List<Subject>>(
    future: subjectsFuture,
    builder: (context, snapshot) {
      final label =
          (snapshot.data ?? [])
              .where((item) => item.id == subject)
              .firstOrNull
              ?.name ??
          'Choose subject';
      final scheme = Theme.of(context).colorScheme;
      return PressScale(
        child: OutlinedButton(
          onPressed: busy ? null : _chooseSubject,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 48),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            side: BorderSide(
              color: scheme.onSurface.withValues(alpha: .30),
              width: 1.1,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SketchIcon(Sketch.book, size: 20),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 4),
              const SketchIcon(Sketch.down, size: 20),
            ],
          ),
        ),
      );
    },
  );

  Widget draftBanner() => Container(
    margin: const EdgeInsets.only(bottom: 14),
    padding: const EdgeInsets.fromLTRB(12, 4, 6, 4),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      children: [
        const SketchIcon(Sketch.note, size: 20),
        const SizedBox(width: 10),
        const Expanded(child: Text('Draft restored.')),
        PressScale(
          child: TextButton(
            onPressed: busy ? null : discardDraft,
            child: const Text('Discard'),
          ),
        ),
      ],
    ),
  );

  Widget errorNotice() => Container(
    margin: const EdgeInsets.only(bottom: 14),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.error.withValues(alpha: .08),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(
        color: Theme.of(context).colorScheme.error.withValues(alpha: .35),
      ),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SketchIcon(
          Sketch.info,
          size: 20,
          color: Theme.of(context).colorScheme.error,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
        if (error == _draftError)
          TextButton(
            onPressed: busy ? null : _autosave,
            child: const Text('Retry'),
          ),
      ],
    ),
  );

  Widget _bodyEditor() => TextField(
    controller: body,
    enabled: !busy,
    focusNode: bodyFocus,
    minLines: 8,
    maxLines: null,
    maxLength: 20000,
    keyboardType: TextInputType.multiline,
    textInputAction: TextInputAction.newline,
    autocorrect: true,
    enableSuggestions: true,
    scrollPadding: const EdgeInsets.only(bottom: 24),
    style: Theme.of(context).textTheme.bodyLarge,
    decoration: const InputDecoration(
      filled: false,
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
      counterText: '',
    ),
  );

  Widget buildBody(BuildContext context) {
    if (typing || editingChecklist) return _bodyEditor();
    final hasChecks = body.text
        .split('\n')
        .any((line) => line.startsWith('☐ ') || line.startsWith('☑ '));
    if (hasChecks) return checklistBody();
    return _bodyEditor();
  }

  Widget buildTitle(BuildContext context) =>
      ValueListenableBuilder<TextEditingValue>(
        valueListenable: title,
        builder: (context, value, _) {
          final text = value.text.trim();
          final scheme = Theme.of(context).colorScheme;
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  text.isEmpty
                      ? (widget.item == null ? 'New note' : 'Untitled note')
                      : text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 6),
              Semantics(
                label: dirty ? 'Draft' : 'Saved',
                child: AnimatedContainer(
                  duration: Motion.time(context, Motion.fast),
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: dirty
                        ? accent
                        : scheme.onSurface.withValues(alpha: .30),
                  ),
                ),
              ),
            ],
          );
        },
      );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _leaving || (!dirty && !busy),
    onPopInvokedWithResult: (didPop, _) {
      if (didPop) {
        if (_leaving) return;
        unawaited(
          widget.store.setSetting('resumeItem', null).catchError((_) {}),
        );
        return;
      }
      unawaited(leave());
    },
    child: Scaffold(
      appBar: AppBar(
        leading: SketchButton(
          Sketch.back,
          label: 'Back',
          onPressed: busy ? null : back,
        ),
        title: buildTitle(context),
        actions: [
          if (typing)
            Semantics(
              label: 'Hide keyboard',
              button: true,
              excludeSemantics: true,
              onTap: () => FocusScope.of(context).unfocus(),
              child: TextButton(
                onPressed: () => FocusScope.of(context).unfocus(),
                child: const Text('Hide'),
              ),
            ),
          PressScale(
            child: TextButton(
              onPressed: busy || !loaded ? null : save,
              child: Text(busy ? 'Saving…' : 'Done'),
            ),
          ),
        ],
      ),
      body: _loadFailed
          ? Center(
              child: TextButton(
                onPressed: load,
                child: const Text('Retry opening note'),
              ),
            )
          : !loaded
          ? const Center(
              child: DelayedLoader(child: CircularProgressIndicator()),
            )
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
                  children: [
                    if (busy && !_closing)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 12),
                        child: LinearProgressIndicator(minHeight: 2),
                      ),
                    TextField(
                      controller: title,
                      focusNode: titleFocus,
                      enabled: !busy,
                      maxLength: 80,
                      maxLines: null,
                      textInputAction: TextInputAction.next,
                      textCapitalization: TextCapitalization.sentences,
                      inputFormatters: [
                        FilteringTextInputFormatter.deny(RegExp(r'\n')),
                      ],
                      onSubmitted: (_) => _showEditor(caret: body.text.length),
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
                    if (draftRestored) draftBanner(),
                    Wrap(
                      spacing: 13,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        subjectButton(),
                        ValueListenableBuilder<int>(
                          valueListenable: _wordCountNotifier,
                          builder: (context, count, _) => Text(
                            countLabel(count, 'word'),
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.onSurfaceVariant,
                                ),
                          ),
                        ),
                      ],
                    ),
                    AnimatedSize(
                      duration: Motion.time(context, Motion.fast),
                      curve: Motion.easeOut,
                      child: error == null
                          ? const SizedBox.shrink()
                          : Padding(
                              padding: const EdgeInsets.only(top: 14),
                              child: Semantics(
                                liveRegion: true,
                                child: errorNotice(),
                              ),
                            ),
                    ),
                    const SizedBox(height: 18),
                    buildBody(context),
                    attachmentsSection(),
                  ],
                ),
              ),
            ),
      bottomNavigationBar: NoteDockSurface(
        onSettled: _revealCaret,
        child: showFormatBar
            ? NoteFormatBar(
                controller: body,
                busy: busy,
                canUndo: _undo.isNotEmpty,
                canRedo: _redo.isNotEmpty,
                onBack: () => setState(() => showFormatBar = false),
                onBold: () => _applyKind('bold'),
                onUnderline: () => _applyKind('underline'),
                onHeading: _applyHeading,
                onBody: _applyBody,
                onBullets: () => _applyPrefix('• '),
                onNumbers: () => _applyPrefix('1. '),
                onChecklist: () => _applyPrefix('☐ '),
                onClear: _clearFormatting,
                onUndo: _undoFormat,
                onRedo: _redoFormat,
              )
            : NoteToolDock(
                busy: busy,
                onStyle: openStyle,
                onHighlight: toggleHighlight,
                onChecklist: addChecklist,
                onImages: attach,
              ),
      ),
    ),
  );
}
