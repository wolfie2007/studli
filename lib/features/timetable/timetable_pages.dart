import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/library_store.dart';
import '../../core/platform_bridge.dart';
import '../../ui/design.dart';
import 'timetable_csv.dart';
import 'timetable_models.dart';
import 'timetable_occurrences.dart';
import 'timetable_reminders.dart';
import 'timetable_repository.dart';

const _termLengths = <int, String>{
  0: 'No dates',
  12: '12 weeks',
  16: '16 weeks',
  20: '20 weeks',
};

/// Width of the leading time column on each class row. Wide enough for the
/// widest 24-hour range ("00:00–00:00") at tabular figures, with breathing room.
const _timeColumnWidth = 108.0;
const _timeGap = 14.0;

/// The full Schedule surface: the week at a glance, plus import, manual editing
/// and reminder settings. Reached from the Library strip and Settings.
class TimetablePage extends StatefulWidget {
  final LibraryStore store;
  const TimetablePage({super.key, required this.store});
  @override
  State<TimetablePage> createState() => _TimetablePageState();
}

class _TimetablePageState extends State<TimetablePage> {
  LibraryStore get store => widget.store;
  TimetableRepository get repo => TimetableRepository(store);
  late Future<_Schedule> future = _load();

  @override
  void initState() {
    super.initState();
    store.timetableNotifier.addListener(reload);
  }

  @override
  void dispose() {
    store.timetableNotifier.removeListener(reload);
    super.dispose();
  }

  void reload() {
    if (mounted) setState(() { future = _load(); });
  }

  Future<_Schedule> _load() async {
    final term = await repo.activeTerm();
    final classes = term == null
        ? <TimetableClass>[]
        : await repo.classes(termId: term.id);
    final overrides = await repo.overrides();
    return _Schedule(term, classes, overrides);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Schedule')),
    body: FutureBuilder<_Schedule>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return ListView(
            children: [
              const PageHeading('Schedule'),
              EmptyState(
                title: 'Your schedule could not load.',
                body: readableError(snapshot.error!),
              ),
            ],
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: DelayedLoader());
        }
        final data = snapshot.data!;
        if (data.term == null || data.classes.isEmpty) return _empty(context);
        return _week(context, data);
      },
    ),
  );

  Widget _empty(BuildContext context) => ListView(
    children: [
      const PageHeading(
        'Your week, at a glance.',
        subtitle: 'Bring your class timetable in once',
      ),
      const Center(child: StoryArt('screen-18-1', height: 150)),
      const Padding(
        padding: EdgeInsets.fromLTRB(24, 8, 24, 24),
        child: Text(
          'Copy a ready-made question, paste it into any AI along with your '
          'timetable, then bring the table back here. Nothing leaves your '
          'phone unless you paste it yourself.',
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          children: [
            SizedBox(
              width: double.infinity,
              child: PressScale(
                child: FilledButton(
                  onPressed: () => _openImport(context),
                  child: const Text('Import from an AI'),
                ),
              ),
            ),
            const SizedBox(height: 8),
            PressScale(
              child: TextButton(
                onPressed: () => editTimetableClass(context, store),
                child: const Text('Add a class by hand'),
              ),
            ),
          ],
        ),
      ),
    ],
  );

  Widget _week(BuildContext context, _Schedule data) {
    final today = epochDayOf(DateTime.now());
    final todayIndex = timetableWeekday(today);
    final rows = <Widget>[
      PageHeading(
        'Your week.',
        subtitle: _termSubtitle(data.term!),
        trailing: SketchButton(
          Sketch.edit,
          label: 'Edit class list',
          onPressed: () => _openImport(context),
        ),
      ),
      _ReminderBanner(store: store, onTap: () => _openReminders(context)),
      _actionRow(context, data),
    ];
    for (var day = 1; day <= 7; day++) {
      final items = data.classes.where((c) => c.day == day).toList()
        ..sort((a, b) => a.startMin.compareTo(b.startMin));
      if (items.isEmpty) continue;
      rows.add(
        SectionLabel(
          day == todayIndex
              ? '${timetableDayName(day)} · Today'
              : timetableDayName(day),
        ),
      );
      for (final item in items) {
        rows.add(_classRow(context, data, item, today));
      }
    }
    rows.add(const SizedBox(height: 40));
    return ListView(
      padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
      children: rows,
    );
  }

  String _termSubtitle(TimetableTerm term) {
    final start = term.startDay;
    final end = term.endDay;
    if (start == null || end == null) return term.name;
    final weeks = ((end - start) ~/ 7) + 1;
    return '${term.name} · $weeks ${weeks == 1 ? 'week' : 'weeks'}';
  }

  Widget _actionRow(BuildContext context, _Schedule data) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 4, 24, 8),
    child: Row(
      children: [
        Expanded(
          child: PressScale(
            child: OutlinedButton.icon(
              onPressed: () => editTimetableClass(context, store, termId: data.term!.id),
              icon: const SketchIcon(Sketch.add, size: 20),
              label: const Text('Add class'),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _classRow(
    BuildContext context,
    _Schedule data,
    TimetableClass item,
    int today,
  ) {
    final override = data.overrideFor(item.id, today);
    final cancelled = override?.action == 'cancel';
    final moved = override?.action == 'move';
    final start = override?.startMin ?? item.startMin;
    final end = override?.endMin ?? item.endMin;
    final room = override?.room ?? item.room;
    final details = [
      if (room.isNotEmpty) room,
      if (item.teacher.isNotEmpty) item.teacher,
      _kindLabel(item.kind),
    ].join(' · ');
    return PressScale(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 2),
        title: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: _timeColumnWidth,
              child: Text(
                '${timetableMinutesLabel(start)}–${timetableMinutesLabel(end)}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(width: _timeGap),
            Expanded(
              child: Text(
                item.title,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  decoration: cancelled ? TextDecoration.lineThrough : null,
                  color: cancelled
                      ? Theme.of(context).colorScheme.onSurfaceVariant
                      : null,
                ),
              ),
            ),
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(
            left: _timeColumnWidth + _timeGap,
            top: 2,
          ),
          child: Text(
            cancelled
                ? 'Cancelled today'
                : moved
                ? '$details · Moved today'
                : details,
          ),
        ),
        trailing: AppIconButton(
          icon: AppIcons.more,
          semanticLabel: 'Class options',
          size: 20,
          onPressed: () => _classMenu(context, data, item, today),
        ),
        onTap: cancelled ? null : () => editTimetableClass(context, store, termId: item.termId, existing: item),
      ),
    );
  }

  String _kindLabel(String kind) => switch (kind) {
    'lab' => 'Lab',
    'tutorial' => 'Tutorial',
    'other' => 'Session',
    _ => 'Lecture',
  };

  Future<void> _classMenu(
    BuildContext context,
    _Schedule data,
    TimetableClass item,
    int today,
  ) async {
    final occursToday = item.day == timetableWeekday(today);
    final override = data.overrideFor(item.id, today);
    final action = await sheet<String>(
      context,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          sheetHeader(context, item.title),
          for (final entry in <(String, String, Sketch)>[
            ('edit', 'Edit this class', Sketch.edit),
            ('add', 'Add another class', Sketch.add),
            if (occursToday && override == null)
              ('cancel', 'Cancel just today', Sketch.close),
            if (occursToday && override != null)
              ('undo', "Undo today's change", Sketch.refresh),
          ])
            PressScale(
              child: ListTile(
                leading: SketchIcon(entry.$3),
                title: Text(entry.$2),
                onTap: () => Navigator.pop(context, entry.$1),
              ),
            ),
          PressScale(
            child: ListTile(
              leading: const SketchIcon(Sketch.trash),
              title: const Text('Delete this class'),
              onTap: () => Navigator.pop(context, 'delete'),
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
    if (action == null || !context.mounted) return;
    switch (action) {
      case 'edit':
        await editTimetableClass(context, store, termId: item.termId, existing: item);
      case 'add':
        await editTimetableClass(context, store, termId: item.termId);
      case 'cancel':
        await repo.setOverride(classId: item.id, day: today, action: 'cancel');
        if (context.mounted) feedback(context, '${item.title} is off today.');
      case 'undo':
        await repo.clearOverride(classId: item.id, day: today);
        if (context.mounted) feedback(context, 'Today is back to normal.');
      case 'delete':
        final ok = await studliDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Delete this class?'),
            content: Text('“${item.title}” will be removed from your timetable.'),
            actions: [
              PressScale(
                child: TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Keep'),
                ),
              ),
              PressScale(
                child: FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Delete'),
                ),
              ),
            ],
          ),
        );
        if (ok == true) await repo.deleteClass(item.id);
    }
  }

  Future<void> _openImport(BuildContext context) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => TimetableImportPage(store: store)),
    );
  }

  Future<void> _openReminders(BuildContext context) =>
      showTimetableReminders(context, store);
}

/// A single quiet line on the Library: what is happening now, or what is next.
/// It only appears once a timetable exists and there is something to say, so
/// the shelf is unchanged for people who do not use the schedule.
class TimetableStrip extends StatefulWidget {
  final LibraryStore store;
  const TimetableStrip({super.key, required this.store});
  @override
  State<TimetableStrip> createState() => _TimetableStripState();
}

class _TimetableStripState extends State<TimetableStrip> {
  late Future<String?> future = _label();

  @override
  void initState() {
    super.initState();
    widget.store.timetableNotifier.addListener(reload);
  }

  @override
  void dispose() {
    widget.store.timetableNotifier.removeListener(reload);
    super.dispose();
  }

  void reload() {
    if (mounted) setState(() { future = _label(); });
  }

  Future<String?> _label() async {
    final repo = TimetableRepository(widget.store);
    final term = await repo.activeTerm();
    if (term == null) return null;
    final occurrences = await repo.occurrences(
      fromDay: epochDayOf(DateTime.now()),
      toDay: epochDayOf(DateTime.now()) + 6,
    );
    if (occurrences.isEmpty) return null;
    final now = DateTime.now();
    final today = epochDayOf(now);
    final minute = now.hour * 60 + now.minute;
    final current = currentTimetableOccurrence(
      occurrences,
      day: today,
      minute: minute,
    );
    if (current != null) {
      return 'Now · ${current.entry.title} · ${current.roomLabel}';
    }
    final next = nextTimetableOccurrence(
      occurrences,
      day: today,
      minute: minute,
    );
    if (next == null) return null;
    final when = next.day == today
        ? timetableClockLabel(next.startMin)
        : timetableDayName(timetableWeekday(next.day));
    return 'Up next · $when · ${next.entry.title} · ${next.roomLabel}';
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<String?>(
    future: future,
    builder: (context, snapshot) {
      final label = snapshot.data;
      if (label == null) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
        child: Material(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
          child: PressScale(
            child: InkWell(
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => TimetablePage(store: widget.store),
                ),
              ),
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 14,
                ),
                child: Row(
                  children: [
                    const SketchIcon(Sketch.calendar, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14),
                      ),
                    ),
                    const SketchIcon(Sketch.arrow, size: 20),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _Schedule {
  final TimetableTerm? term;
  final List<TimetableClass> classes;
  final List<TimetableOverride> overrides;
  const _Schedule(this.term, this.classes, this.overrides);

  TimetableOverride? overrideFor(String classId, int day) => overrides
      .where((o) => o.classId == classId && o.day == day)
      .firstOrNull;
}

class _ReminderBanner extends StatelessWidget {
  final LibraryStore store;
  final VoidCallback onTap;
  const _ReminderBanner({required this.store, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final repo = TimetableRepository(store);
    final on = repo.remindersEnabled;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
      child: Material(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
        child: PressScale(
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  const SketchIcon(Sketch.reminder, size: 20),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      on
                          ? 'Reminders on · ${repo.leadMinutes} min before class'
                          : 'Reminders are off',
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                    ),
                  ),
                  const SketchIcon(Sketch.arrow, size: 20),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Lets the owner set up, edit or remove a single class by hand.
Future<void> editTimetableClass(
  BuildContext context,
  LibraryStore store, {
  String? termId,
  TimetableClass? existing,
}) async {
  final repo = TimetableRepository(store);
  var resolvedTerm = termId;
  resolvedTerm ??= existing?.termId ?? (await repo.activeTerm())?.id;
  if (!context.mounted) return;
  if (resolvedTerm == null) {
    final created = await _termSheet(context, store);
    if (created == null || !context.mounted) return;
    resolvedTerm = created;
  }
  final name = TextEditingController(text: existing?.title ?? '');
  final room = TextEditingController(text: existing?.room ?? '');
  final teacher = TextEditingController(text: existing?.teacher ?? '');
  final start = TextEditingController(
    text: existing == null ? '' : timetableMinutesLabel(existing.startMin),
  );
  final end = TextEditingController(
    text: existing == null ? '' : timetableMinutesLabel(existing.endMin),
  );
  var day = existing?.day ?? 1;
  var kind = existing?.kind ?? 'lecture';
  var weeks = existing?.weeks ?? 'all';
  String? error;
  final saved = await sheet<bool>(
    context,
    StatefulBuilder(
      builder: (context, set) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            sheetHeader(
              context,
              existing == null ? 'Add a class' : 'Edit class',
            ),
            TextField(
              controller: name,
              maxLength: 80,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Class name'),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: start,
                    decoration: const InputDecoration(
                      labelText: 'Starts',
                      hintText: '08:30',
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: end,
                    decoration: const InputDecoration(
                      labelText: 'Ends',
                      hintText: '09:50',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Text('Day', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (var d = 1; d <= 7; d++)
                  ChoiceChip(
                    label: Text(timetableDayName(d)),
                    selected: day == d,
                    onSelected: (_) => set(() => day = d),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              controller: room,
              maxLength: 40,
              decoration: const InputDecoration(
                labelText: 'Room (optional)',
                counterText: '',
              ),
            ),
            TextField(
              controller: teacher,
              maxLength: 60,
              decoration: const InputDecoration(
                labelText: 'Teacher (optional)',
                counterText: '',
              ),
            ),
            const SizedBox(height: 16),
            const Text('Type', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final k in timetableKinds)
                  ChoiceChip(
                    label: Text(_kindName(k)),
                    selected: kind == k,
                    onSelected: (_) => set(() => kind = k),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            const Text('Weeks', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final w in timetableWeeks)
                  ChoiceChip(
                    label: Text(_weekName(w)),
                    selected: weeks == w,
                    onSelected: (_) => set(() => weeks = w),
                  ),
              ],
            ),
            if (error != null) ...[
              const SizedBox(height: 12),
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.secondary),
              ),
            ],
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: PressScale(
                child: FilledButton(
                  onPressed: () async {
                    final startMin = parseTimetableTime(start.text);
                    final endMin = parseTimetableTime(end.text);
                    if (name.text.trim().isEmpty) {
                      set(() => error = 'Give this class a name.');
                      return;
                    }
                    if (startMin == null || endMin == null) {
                      set(() => error = 'Use 24-hour times like 08:30.');
                      return;
                    }
                    if (endMin <= startMin) {
                      set(() => error = 'The end time must be after the start.');
                      return;
                    }
                    try {
                      await repo.saveClass(
                        id: existing?.id,
                        termId: resolvedTerm!,
                        subjectId: existing?.subjectId,
                        title: name.text,
                        room: room.text,
                        teacher: teacher.text,
                        day: day,
                        startMin: startMin,
                        endMin: endMin,
                        kind: kind,
                        weeks: weeks,
                      );
                      if (context.mounted) Navigator.pop(context, true);
                    } catch (e) {
                      set(() => error = readableError(e));
                    }
                  },
                  child: Text(existing == null ? 'Add class' : 'Save changes'),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
  name.dispose();
  room.dispose();
  teacher.dispose();
  start.dispose();
  end.dispose();
  if (saved == true) {
    await syncTimetableReminders(store);
    if (context.mounted) feedback(context, existing == null ? 'Class added.' : 'Class updated.');
  }
}

String _kindName(String kind) => switch (kind) {
  'lab' => 'Lab',
  'tutorial' => 'Tutorial',
  'other' => 'Other',
  _ => 'Lecture',
};

String _weekName(String weeks) => switch (weeks) {
  'odd' => 'Odd weeks (A)',
  'even' => 'Even weeks (B)',
  _ => 'Every week',
};

Future<String?> _termSheet(BuildContext context, LibraryStore store) async {
  final repo = TimetableRepository(store);
  final name = TextEditingController(text: 'My timetable');
  var weeks = 16;
  final created = await sheet<String>(
    context,
    StatefulBuilder(
      builder: (context, set) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            sheetHeader(context, 'Name your term'),
            TextField(
              controller: name,
              maxLength: 60,
              decoration: const InputDecoration(labelText: 'Term name'),
            ),
            const SizedBox(height: 8),
            const Text('How long does it run?'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final entry in _termLengths.entries)
                  ChoiceChip(
                    label: Text(entry.value),
                    selected: weeks == entry.key,
                    onSelected: (_) => set(() => weeks = entry.key),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: PressScale(
                child: FilledButton(
                  onPressed: () async {
                    final (start, end) = _termRange(weeks);
                    final id = await repo.saveTerm(
                      name: name.text.trim().isEmpty ? 'My timetable' : name.text,
                      startDay: start,
                      endDay: end,
                    );
                    if (context.mounted) Navigator.pop(context, id);
                  },
                  child: const Text('Create term'),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
  name.dispose();
  return created;
}

(int?, int?) _termRange(int weeks) {
  if (weeks <= 0) return (null, null);
  final today = epochDayOf(DateTime.now());
  final monday = today - (timetableWeekday(today) - 1);
  return (monday, monday + weeks * 7 - 1);
}

/// The reminder settings sheet. Changes apply immediately and re-sync the
/// native schedule.
Future<void> showTimetableReminders(
  BuildContext context,
  LibraryStore store,
) async {
  final repo = TimetableRepository(store);
  var enabled = repo.remindersEnabled;
  var lead = repo.leadMinutes;
  var pauseToday = repo.pausedOn(epochDayOf(DateTime.now()));
  var allowed = true;
  var exact = true;
  try {
    final permission = await PlatformBridge.timetablePermission();
    allowed = permission['notifications'] != false;
    exact = permission['exactAlarm'] != false;
  } catch (_) {}
  if (!context.mounted) return;
  await sheet<void>(
    context,
    StatefulBuilder(
      builder: (context, set) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            sheetHeader(context, 'Class reminders'),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              secondary: const SketchIcon(Sketch.reminder),
              title: const Text('Remind me before class'),
              value: enabled,
              onChanged: (v) async {
                set(() => enabled = v);
                await repo.setRemindersEnabled(v);
                await syncTimetableReminders(store);
              },
            ),
            if (enabled) ...[
              const SizedBox(height: 4),
              const Text(
                'How early?',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final choice in timetableLeadChoices)
                    ChoiceChip(
                      label: Text('$choice min'),
                      selected: lead == choice,
                      onSelected: (_) async {
                        set(() => lead = choice);
                        await repo.setLeadMinutes(choice);
                        await syncTimetableReminders(store);
                      },
                    ),
                ],
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Pause for the rest of today'),
                value: pauseToday,
                onChanged: (v) async {
                  set(() => pauseToday = v);
                  final today = epochDayOf(DateTime.now());
                  await repo.setPausedUntil(v ? today : null);
                  await syncTimetableReminders(store);
                },
              ),
            ],
            if (!allowed) ...[
              const SizedBox(height: 8),
              const Text(
                'Android notifications are off, so class reminders cannot show '
                'yet.',
              ),
              PressScale(
                child: TextButton(
                  onPressed: () async {
                    final granted =
                        await PlatformBridge.notificationPermission(
                          request: true,
                        );
                    set(() => allowed = granted);
                    if (!granted) await PlatformBridge.notificationSettings();
                  },
                  child: const Text('Enable in Android'),
                ),
              ),
            ],
            if (enabled && allowed && !exact) ...[
              const SizedBox(height: 8),
              const Text(
                'Turn on “Alarms & reminders” so your phone can deliver class '
                'reminders on time.',
              ),
              PressScale(
                child: TextButton(
                  onPressed: () async {
                    await PlatformBridge.timetableExactAlarmSettings();
                  },
                  child: const Text('Open alarm settings'),
                ),
              ),
            ],
            const SizedBox(height: 8),
            PressScale(
              child: OutlinedButton.icon(
                onPressed: () async {
                  await PlatformBridge.timetableTest();
                },
                icon: const SketchIcon(Sketch.reminder, size: 20),
                label: const Text('Send a test reminder'),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Studli shows a quiet heads-up before each class. Some phones '
              '(Xiaomi, Infinix, Tecno, Vivo) delay background alarms until you '
              'allow Studli to run in the background.',
              style: TextStyle(fontSize: 12),
            ),
          ],
        ),
      ),
    ),
  );
}

/// The import wizard: copy a question, paste the AI's table, check it, save it.
class TimetableImportPage extends StatefulWidget {
  final LibraryStore store;
  const TimetableImportPage({super.key, required this.store});
  @override
  State<TimetableImportPage> createState() => _TimetableImportPageState();
}

class _TimetableImportPageState extends State<TimetableImportPage> {
  LibraryStore get store => widget.store;
  TimetableRepository get repo => TimetableRepository(store);
  int step = 0;
  final bell = TextEditingController();
  final paste = TextEditingController();
  final termName = TextEditingController(text: 'My timetable');
  List<TimetableDraftRow> rows = [];
  List<TimetableProblem> problems = [];
  int duplicates = 0;
  int termWeeks = 16;
  bool saving = false;
  String? error;

  @override
  void dispose() {
    bell.dispose();
    paste.dispose();
    termName.dispose();
    super.dispose();
  }

  Future<void> _copyPrompt() async {
    final prompt = aiTimetablePrompt(
      periodStarts: parseBellSchedule(bell.text).map(timetableMinutesLabel).toList(),
    );
    await Clipboard.setData(ClipboardData(text: prompt));
    if (mounted) feedback(context, 'Question copied. Paste it into any AI.');
  }

  void _read() {
    final result = parseTimetableCsv(paste.text);
    setState(() {
      rows = [...result.rows];
      problems = result.problems;
      duplicates = result.duplicates;
      if (result.ok) {
        step = 2;
      } else {
        error = 'That did not look like the table. Keep the header line and try again.';
      }
    });
  }

  Future<void> _save() async {
    if (rows.isEmpty) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final (start, end) = _termRange(termWeeks);
      final summary = await repo.importClasses(
        termName: termName.text.trim().isEmpty ? 'My timetable' : termName.text,
        startDay: start,
        endDay: end,
        rows: rows,
      );
      await syncTimetableReminders(store);
      if (mounted) {
        feedback(
          context,
          '${summary.classes} ${summary.classes == 1 ? 'class' : 'classes'} '
          'added${summary.subjectsCreated > 0 ? ' · ${summary.subjectsCreated} new subject(s)' : ''}.',
        );
        Navigator.pop(context, true);
      }
    } catch (e) {
      setState(() {
        saving = false;
        error = readableError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Import timetable')),
    body: ListView(
      padding: EdgeInsets.only(bottom: 40 + MediaQuery.paddingOf(context).bottom),
      children: [
        PageHeading(
          switch (step) {
            0 => 'Bring your timetable in.',
            1 => 'Paste the table.',
            _ => 'Check it, then save.',
          },
          subtitle: switch (step) {
            0 => 'Step 1 of 3',
            1 => 'Step 2 of 3',
            _ => 'Step 3 of 3',
          },
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: switch (step) {
            0 => _intro(context),
            1 => _pasteStep(context),
            _ => _reviewStep(context),
          },
        ),
      ],
    ),
  );

  Widget _intro(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text(
        'Copy the question below, paste it into any AI (with a photo of your '
        'timetable if you like), then paste the table the AI gives you back '
        'into Studli.',
      ),
      const SizedBox(height: 20),
      SizedBox(
        width: double.infinity,
        child: PressScale(
          child: FilledButton.icon(
            onPressed: _copyPrompt,
            icon: const SketchIcon(Sketch.text, size: 20),
            label: const Text('Copy the question'),
          ),
        ),
      ),
      const SizedBox(height: 20),
      TextField(
        controller: bell,
        maxLines: 2,
        minLines: 1,
        decoration: const InputDecoration(
          labelText: 'Bell schedule (optional)',
          hintText: '08:00, 08:50, 09:40',
          helperText: 'Only if your timetable uses period numbers like P1, P2.',
        ),
      ),
      const SizedBox(height: 24),
      SizedBox(
        width: double.infinity,
        child: PressScale(
          child: OutlinedButton(
            onPressed: () => setState(() => step = 1),
            child: const Text('I have the table'),
          ),
        ),
      ),
    ],
  );

  Widget _pasteStep(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text('Paste the whole table the AI gave you.'),
      const SizedBox(height: 16),
      TextField(
        controller: paste,
        maxLines: 12,
        minLines: 6,
        style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
        decoration: const InputDecoration(
          hintText: 'day,start,end,subject,room,teacher,type,weeks',
        ),
      ),
      if (error != null) ...[
        const SizedBox(height: 12),
        Text(
          error!,
          style: TextStyle(color: Theme.of(context).colorScheme.secondary),
        ),
      ],
      const SizedBox(height: 20),
      SizedBox(
        width: double.infinity,
        child: PressScale(
          child: FilledButton(
            onPressed: _read,
            child: const Text('Read my table'),
          ),
        ),
      ),
      const SizedBox(height: 8),
      PressScale(
        child: TextButton(
          onPressed: () => setState(() {
            step = 0;
            error = null;
          }),
          child: const Text('Back'),
        ),
      ),
    ],
  );

  Widget _reviewStep(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        '${rows.length} ${rows.length == 1 ? 'class' : 'classes'} ready'
        '${duplicates > 0 ? ' · $duplicates duplicate(s) skipped' : ''}.',
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      const SizedBox(height: 16),
      TextField(
        controller: termName,
        maxLength: 60,
        decoration: const InputDecoration(labelText: 'Term name'),
      ),
      const SizedBox(height: 8),
      const Text('How long does it run?'),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        children: [
          for (final entry in _termLengths.entries)
            ChoiceChip(
              label: Text(entry.value),
              selected: termWeeks == entry.key,
              onSelected: (_) => setState(() => termWeeks = entry.key),
            ),
        ],
      ),
      if (problems.isNotEmpty) ...[
        const SizedBox(height: 16),
        Text(
          '${problems.length} line(s) need a look:',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        for (final problem in problems.take(6))
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'Line ${problem.line}: ${problem.reason}',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
      ],
      const SizedBox(height: 20),
      for (var day = 1; day <= 7; day++)
        ..._dayPreview(context, day),
      if (error != null) ...[
        const SizedBox(height: 12),
        Text(
          error!,
          style: TextStyle(color: Theme.of(context).colorScheme.secondary),
        ),
      ],
      const SizedBox(height: 20),
      SizedBox(
        width: double.infinity,
        child: PressScale(
          child: FilledButton(
            onPressed: saving || rows.isEmpty ? null : _save,
            child: Text(saving ? 'Saving…' : 'Save to my schedule'),
          ),
        ),
      ),
      const SizedBox(height: 8),
      PressScale(
        child: TextButton(
          onPressed: saving
              ? null
              : () => setState(() {
                  step = 1;
                  error = null;
                }),
          child: const Text('Paste again'),
        ),
      ),
    ],
  );

  List<Widget> _dayPreview(BuildContext context, int day) {
    final items = rows.where((r) => r.day == day).toList()
      ..sort((a, b) => a.startMin.compareTo(b.startMin));
    if (items.isEmpty) return const [];
    return [
      SectionLabel(timetableDayName(day)),
      for (final row in items)
        PressScale(
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 24),
            leading: SizedBox(
              width: 108,
              child: Text(
                '${row.startLabel}–${row.endLabel}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            title: Text(row.title),
            subtitle: Text(
              [
                if (row.room.isNotEmpty) row.room,
                if (row.teacher.isNotEmpty) row.teacher,
              ].join(' · '),
            ),
            trailing: AppIconButton(
              icon: AppIcons.close,
              semanticLabel: 'Remove ${row.title}',
              size: 20,
              onPressed: () => setState(() => rows.remove(row)),
            ),
          ),
        ),
    ];
  }
}
