import 'package:flutter/material.dart';

import '../core/library_store.dart';
import '../core/models.dart';
import 'design.dart';
import 'subject_book.dart';

Future<String?> editSubject(
  BuildContext context,
  LibraryStore store, {
  Subject? subject,
}) => Navigator.push<String>(
  context,
  MaterialPageRoute(
    builder: (_) => Scaffold(
      appBar: AppBar(
        title: Text(subject == null ? 'New subject' : 'Edit subject'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: _SubjectEditor(store: store, subject: subject),
        ),
      ),
    ),
  ),
);

class _SubjectEditor extends StatefulWidget {
  final LibraryStore store;
  final Subject? subject;
  const _SubjectEditor({required this.store, this.subject});
  @override
  State<_SubjectEditor> createState() => _SubjectEditorState();
}

class _SubjectEditorState extends State<_SubjectEditor> {
  late final name = TextEditingController(text: widget.subject?.name ?? '');
  late final semester = TextEditingController(
    text: widget.subject?.semester ?? '',
  );
  bool details = false, busy = false;
  late String cover = widget.subject?.cover ?? 'paper';
  String? error;
  String? savedId;
  @override
  void dispose() {
    name.dispose();
    semester.dispose();
    super.dispose();
  }

  Future<void> save() async {
    setState(() => busy = true);
    try {
      final id = await widget.store.saveSubject(
        name.text,
        semester: semester.text,
        id: widget.subject?.id,
        cover: cover,
      );
      if (mounted) {
        setState(() => savedId = id);
        await WidgetsBinding.instance.endOfFrame;
      }
      if (mounted) {
        Navigator.pop(context, id);
      }
    } catch (e) {
      if (mounted) setState(() => error = readableError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    child: Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PageHeading(
            widget.subject == null
                ? 'Give it a home.'
                : 'Make it easy to find.',
            subtitle: 'A course, a topic, or whatever makes sense to you.',
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 35, 24, 35),
            child: SharedElement(
              tag: 'subject:${widget.subject?.id ?? savedId ?? 'new'}',
              child: SubjectBook(
                subject: Subject({
                  'id': widget.subject?.id ?? '',
                  'name': name.text.isEmpty ? 'Your subject' : name.text,
                  'count': widget.subject?.count ?? 0,
                  'cover': cover,
                }),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: name,
                  maxLength: 120,
                  onChanged: (_) => setState(() {}),
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    labelText: 'Subject name',
                    hintText: 'e.g. Database Systems',
                    errorText: error,
                  ),
                  onSubmitted: (_) => save(),
                ),
                const SizedBox(height: 20),
                const Text(
                  'Book cover',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  children: [
                    for (final value in ['paper', 'ink', 'orange'])
                      PressScale(
                        child: ChoiceChip(
                          label: Text(
                            '${value[0].toUpperCase()}${value.substring(1)}',
                          ),
                          selected: cover == value,
                          onSelected: (_) => setState(() => cover = value),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 20),
                const Text(
                  'You can rename this subject or change its cover later.',
                ),
                PressScale(
                  child: TextButton(
                    onPressed: () => setState(() => details = !details),
                    child: Text(
                      details
                          ? 'Hide optional details'
                          : 'More details (optional)',
                    ),
                  ),
                ),
                AnimatedSize(
                  duration: Motion.time(context, Motion.base),
                  child: details
                      ? TextField(
                          controller: semester,
                          maxLength: 40,
                          decoration: const InputDecoration(
                            labelText: 'Semester (optional)',
                            hintText: 'e.g. Spring 2026',
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: PressScale(
                    child: FilledButton(
                      onPressed: busy ? null : save,
                      child: Text(busy ? 'Saving…' : 'Save subject'),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class SubjectSelector extends StatelessWidget {
  final LibraryStore store;
  final String? value;
  final ValueChanged<String?> onChanged;
  final String title;
  const SubjectSelector({
    super.key,
    required this.store,
    required this.value,
    required this.onChanged,
    this.title = 'Save these to…',
  });
  @override
  Widget build(BuildContext context) => FutureBuilder<List<Subject>>(
    future: store.subjects(),
    builder: (context, snapshot) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PressScale(
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: snapshot.hasData
                ? () async {
                    var selected = value;
                    var query = '';
                    final result = await sheet<String>(
                      context,
                      StatefulBuilder(
                        builder: (context, set) => Padding(
                          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              sheetHeader(context, title),
                              TextField(
                                decoration: const InputDecoration(
                                  hintText: 'Find a subject',
                                ),
                                onChanged: (v) =>
                                    set(() => query = normalize(v)),
                              ),
                              const SizedBox(height: 12),
                              SizedBox(
                                height: MediaQuery.sizeOf(context).height * .35,
                                child: ListView(
                                  children: [
                                    for (final subject in snapshot.data!.where(
                                      (s) => normalize(s.label).contains(query),
                                    ))
                                      PressScale(
                                        child: ListTile(
                                          contentPadding: EdgeInsets.zero,
                                          leading: const SketchIcon(
                                            Sketch.book,
                                          ),
                                          title: Text(subject.label),
                                          selected: selected == subject.id,
                                          trailing: selected == subject.id
                                              ? const SketchIcon(Sketch.check)
                                              : null,
                                          onTap: () =>
                                              set(() => selected = subject.id),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              PressScale(
                                child: TextButton(
                                  onPressed: () async {
                                    final id = await editSubject(
                                      context,
                                      store,
                                    );
                                    if (id != null && context.mounted) {
                                      Navigator.pop(context, id);
                                    }
                                  },
                                  child: const Text('+ New subject'),
                                ),
                              ),
                              PressScale(
                                child: FilledButton(
                                  onPressed: selected == null
                                      ? null
                                      : () => Navigator.pop(context, selected),
                                  child: const Text('Use this subject'),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                    if (result != null) onChanged(result);
                  }
                : null,
            child: InputDecorator(
              decoration: const InputDecoration(labelText: 'Subject'),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      (snapshot.data ?? [])
                              .where((s) => s.id == value)
                              .firstOrNull
                              ?.label ??
                          'Choose a subject',
                    ),
                  ),
                  const RotatedBox(
                    quarterTurns: 1,
                    child: SketchIcon(Sketch.arrow, size: 20),
                  ),
                ],
              ),
            ),
          ),
        ),
        PressScale(
          child: TextButton(
            onPressed: () async {
              final id = await editSubject(context, store);
              if (id != null) onChanged(id);
            },
            child: const Text('+ Create subject'),
          ),
        ),
      ],
    ),
  );
}

Future<void> manageSubject(
  BuildContext context,
  LibraryStore store,
  Subject subject,
) async {
  final action = await sheet<String>(
    context,
    Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        sheetHeader(context, subject.name),
        PressScale(
          child: ListTile(
            leading: const SketchIcon(Sketch.edit),
            title: const Text('Edit subject'),
            onTap: () => Navigator.pop(context, 'edit'),
            minVerticalPadding: 12,
          ),
        ),
        PressScale(
          child: ListTile(
            leading: SketchIcon(
              Sketch.trash,
              color: Theme.of(context).colorScheme.error,
            ),
            title: Text(
              'Delete subject',
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontWeight: FontWeight.w600,
              ),
            ),
            onTap: () => Navigator.pop(context, 'delete'),
            minVerticalPadding: 12,
          ),
        ),
        const SizedBox(height: 24),
      ],
    ),
  );
  if (!context.mounted) return;
  if (action == 'edit') {
    await editSubject(context, store, subject: subject);
    return;
  }
  if (action == 'delete') {
    await deleteSubjectFlow(context, store, subject);
  }
}

Future<void> deleteSubjectFlow(
  BuildContext context,
  LibraryStore store,
  Subject subject,
) async {
  final subjects = (await store.subjects())
      .where((s) => s.id != subject.id)
      .toList();
  if (!context.mounted) return;
  String? moveTo;
  bool deleteMaterials = subject.count == 0;
  final confirmed = await studliDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, set) => AlertDialog(
        title: Text('Delete ${subject.name}?'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                subject.count == 0
                    ? 'This subject is empty.'
                    : 'Choose what happens to its ${countLabel(subject.count, 'material')}.',
              ),
              if (subject.count > 0) ...[
                RadioGroup<bool>(
                  groupValue: deleteMaterials,
                  onChanged: (v) => set(() => deleteMaterials = v!),
                  child: Column(
                    children: [
                      PressScale(
                        child: RadioListTile(
                          value: false,
                          title: const Text(
                            'Move materials to another subject',
                          ),
                        ),
                      ),
                      PressScale(
                        child: RadioListTile(
                          value: true,
                          title: const Text('Delete all materials permanently'),
                        ),
                      ),
                    ],
                  ),
                ),
                if (!deleteMaterials)
                  DropdownButton<String>(
                    icon: const RotatedBox(
                      quarterTurns: 1,
                      child: SketchIcon(Sketch.arrow, size: 20),
                    ),
                    value: moveTo,
                    isExpanded: true,
                    hint: Text(
                      subjects.isEmpty
                          ? 'Create another subject first'
                          : 'Choose destination',
                    ),
                    items: subjects
                        .map(
                          (s) => DropdownMenuItem(
                            value: s.id,
                            child: Text(s.label),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => set(() => moveTo = v),
                  ),
              ],
            ],
          ),
        ),
        actions: [
          PressScale(
            child: TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
          ),
          PressScale(
            child: TextButton(
              onPressed: !deleteMaterials && moveTo == null
                  ? null
                  : () => Navigator.pop(context, true),
              child: Text(deleteMaterials ? 'Delete' : 'Move & delete'),
            ),
          ),
        ],
      ),
    ),
  );
  if (confirmed == true) {
    try {
      await store.deleteSubject(
        subject.id,
        moveTo: deleteMaterials ? null : moveTo,
      );
      if (context.mounted) feedback(context, 'Subject deleted.');
    } catch (e) {
      if (context.mounted) feedback(context, readableError(e));
    }
  }
}
