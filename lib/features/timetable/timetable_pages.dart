import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/library_store.dart';
import '../../core/platform_bridge.dart';
import '../../ui/design.dart';
import '../exams/exam_sheet.dart';
import 'timetable_csv.dart';
import 'timetable_models.dart';
import 'timetable_occurrences.dart';
import 'timetable_reminders.dart';
import 'timetable_repository.dart';
import 'timetable_time_picker.dart';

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
    if (mounted) {
      setState(() {
        future = _load();
      });
    }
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
    appBar: AppBar(
      actions: [
        AppIconButton(
          icon: AppIcons.calendar,
          semanticLabel: 'Add exam date',
          onPressed: () => showExamSheet(context, store: store),
        ),
      ],
    ),
    body: FutureBuilder<_Schedule>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return ListView(
            children: [
              const PageHeading('Your week.'),
              EmptyState.failed(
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
      const PageHeading('Your week.'),
      const Center(child: ThemedStudliArt('screen-18-1', height: 160)),
      const Padding(
        padding: EdgeInsets.fromLTRB(24, 8, 24, 24),
        child: Text('Nothing leaves your phone unless you paste it yourself.'),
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
        rows.add(_classRow(context, data, item, today, todayIndex));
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
              onPressed: () =>
                  editTimetableClass(context, store, termId: data.term!.id),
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
    int todayIndex,
  ) {
    final override = data.overrideFor(item.id, today);
    final cancelled = override?.action == 'cancel';
    final moved = override?.action == 'move';
    final start = override?.startMin ?? item.startMin;
    final end = override?.endMin ?? item.endMin;
    final room = override?.room ?? item.room;
    final details = [
      if (room.isNotEmpty) timetableRoomLabel(room),
      if (item.teacher.isNotEmpty) item.teacher,
      if (item.kind != 'lecture') _kindLabel(item.kind),
    ].join(' · ');
    // Today sits on a raised sheet, so the day you are in is the day you can
    // find (V7).
    final isToday = item.day == todayIndex;
    final scheme = Theme.of(context).colorScheme;
    return PressScale(
      child: Material(
        key: ValueKey(isToday ? 'today-class-${item.id}' : 'class-${item.id}'),
        color: isToday ? scheme.surfaceContainerHighest : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 18,
            vertical: 2,
          ),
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
          onTap: cancelled
              ? null
              : () => editTimetableClass(
                  context,
                  store,
                  termId: item.termId,
                  existing: item,
                ),
        ),
      ),
    );
  }

  String _kindLabel(String kind) => switch (kind) {
    'lab' => 'Lab',
    'tutorial' => 'Seminar',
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
          // The row itself opens the editor and "Add class" lives on the
          // timetable, so repeating both here made the menu longer without
          // offering anything the screen did not (X1).
          for (final entry in <(String, String, Sketch)>[
            if (occursToday && override == null)
              ('cancel', 'Cancel just today', Sketch.close),
            if (occursToday && override != null)
              ('undo', "Undo today's change", Sketch.undo),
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
    try {
      switch (action) {
        case 'cancel':
          await repo.setOverride(
            classId: item.id,
            epochDay: today,
            action: 'cancel',
          );
          if (context.mounted) feedback(context, '${item.title} is off today.');
        case 'undo':
          await repo.clearOverride(classId: item.id, day: today);
          if (context.mounted) feedback(context, 'Today is back to normal.');
        case 'delete':
          final ok = await studliDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('Delete this class?'),
              content: Text(
                '“${item.title}” will be removed from your timetable.',
              ),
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
    } catch (error) {
      if (context.mounted) feedback(context, readableError(error));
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

class _TimetableStripState extends State<TimetableStrip>
    with WidgetsBindingObserver {
  Timer? _boundary;
  late Future<String?> future = _label();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.store.timetableNotifier.addListener(reload);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _boundary?.cancel();
    widget.store.timetableNotifier.removeListener(reload);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) reload();
    if (state != AppLifecycleState.resumed) _boundary?.cancel();
  }

  void reload() {
    if (mounted) {
      setState(() {
        future = _label();
      });
    }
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
    final boundaries = <DateTime>[
      DateTime(now.year, now.month, now.day + 1),
      for (final occurrence in occurrences.where((o) => !o.cancelled)) ...[
        timetableLocalTime(occurrence.day, occurrence.startMin),
        timetableLocalTime(occurrence.day, occurrence.endMin),
      ],
    ].where((date) => date.isAfter(now)).toList()..sort();
    _boundary?.cancel();
    if (mounted && boundaries.isNotEmpty) {
      _boundary = Timer(boundaries.first.difference(now), reload);
    }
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

  TimetableOverride? overrideFor(String classId, int day) =>
      overrides.where((o) => o.classId == classId && o.day == day).firstOrNull;
}

class _ReminderBanner extends StatelessWidget {
  final LibraryStore store;
  final VoidCallback onTap;
  const _ReminderBanner({required this.store, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final repo = TimetableRepository(store);
    final on = repo.remindersEnabled;
    return FutureBuilder<Map<String, dynamic>>(
      future: PlatformBridge.timetablePermission(),
      builder: (context, snapshot) {
        final allowed = snapshot.data?['notifications'] != false;
        return ValueListenableBuilder(
          valueListenable: reminderStatus(store),
          builder: (context, status, _) {
            final warning =
                (on && !allowed) ||
                status == ReminderStatus.failed ||
                status == ReminderStatus.refreshFailed;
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
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      child: Row(
                        children: [
                          SketchIcon(
                            Sketch.reminder,
                            size: 20,
                            color: warning
                                ? Theme.of(context).colorScheme.error
                                : null,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              switch (status) {
                                ReminderStatus.failed =>
                                  'Reminder update failed · Retry',
                                ReminderStatus.refreshFailed =>
                                  'Reminder refresh failed · Retry',
                                ReminderStatus.updating =>
                                  'Updating reminders…',
                                _ when !on => 'Reminders are off',
                                _ when !allowed =>
                                  'Enable Android notifications',
                                ReminderStatus.unknown => 'Class reminders',
                                _ =>
                                  'Reminders on · ${repo.leadMinutes} min before class',
                              },
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                                color: warning
                                    ? Theme.of(context).colorScheme.error
                                    : null,
                              ),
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
      },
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
    resolvedTerm = await repo.ensureActiveTerm();
    if (!context.mounted) return;
  }

  // Pre-load existing classes in active term to detect live schedule overlaps
  List<TimetableClass> existingClasses = await repo.classes(
    termId: resolvedTerm,
  );
  if (!context.mounted) return;

  final name = TextEditingController(text: existing?.title ?? '');
  final room = TextEditingController(text: existing?.room ?? '');
  final teacher = TextEditingController(text: existing?.teacher ?? '');

  int startMin = existing?.startMin ?? (8 * 60 + 30); // 08:30
  int endMin = existing?.endMin ?? (9 * 60 + 50); // 09:50
  Set<int> selectedDays = {existing?.day ?? DateTime.now().weekday.clamp(1, 7)};
  var kind = existing?.kind ?? 'lecture';
  var weeks = existing?.weeks ?? 'all';
  var showAdvancedWeeks = weeks != 'all';
  String? pickingTime; // null | 'start' | 'end'
  String? error;
  String? successNote;
  bool isSaving = false;
  bool anyAdded = false;
  bool sheetOpen = true;

  final saved = await sheet<bool>(
    context,
    StatefulBuilder(
      builder: (context, set) {
        final theme = Theme.of(context);

        // Find any conflict on any of the selected days
        TimetableClass? conflict;
        int? conflictDay;
        for (final d in selectedDays) {
          for (final c in existingClasses) {
            if (c.id == existing?.id) continue;
            if (c.day == d) {
              if (startMin < c.endMin && endMin > c.startMin) {
                conflict = c;
                conflictDay = d;
                break;
              }
            }
          }
          if (conflict != null) break;
        }

        return Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              sheetHeader(
                context,
                existing == null ? 'Add a class' : 'Edit class',
              ),

              // Hero class title
              TextField(
                controller: name,
                maxLength: 80,
                textCapitalization: TextCapitalization.words,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
                decoration: const InputDecoration(
                  labelText: 'Class name',
                  counterText: '',
                ),
                onChanged: (_) {
                  if (error != null) set(() => error = null);
                  if (successNote != null) set(() => successNote = null);
                },
              ),
              const SizedBox(height: 14),

              // Class type segmented chips
              const Text(
                'Type',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                children: [
                  for (final k in timetableKinds)
                    PressScale(
                      child: ChoiceChip(
                        label: Text(_kindName(k)),
                        selected: kind == k,
                        onSelected: (_) {
                          Haptics.select(context);
                          set(() => kind = k);
                        },
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),

              // Multi-day selector
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Days',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  if (existing == null)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _DayPresetChip(
                          label: 'Mon–Fri',
                          selected:
                              selectedDays.containsAll([1, 2, 3, 4, 5]) &&
                              selectedDays.length == 5,
                          onTap: () {
                            Haptics.select(context);
                            set(() => selectedDays = {1, 2, 3, 4, 5});
                          },
                        ),
                        const SizedBox(width: 6),
                        _DayPresetChip(
                          label: 'MWF',
                          selected:
                              selectedDays.containsAll([1, 3, 5]) &&
                              selectedDays.length == 3,
                          onTap: () {
                            Haptics.select(context);
                            set(() => selectedDays = {1, 3, 5});
                          },
                        ),
                        const SizedBox(width: 6),
                        _DayPresetChip(
                          label: 'Tue/Thu',
                          selected:
                              selectedDays.containsAll([2, 4]) &&
                              selectedDays.length == 2,
                          onTap: () {
                            Haptics.select(context);
                            set(() => selectedDays = {2, 4});
                          },
                        ),
                      ],
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (var d = 1; d <= 7; d++)
                    PressScale(
                      child: ChoiceChip(
                        label: Text(timetableDayName(d)),
                        selected: selectedDays.contains(d),
                        onSelected: (selected) {
                          Haptics.select(context);
                          set(() {
                            if (existing != null) {
                              selectedDays = {d};
                            } else {
                              if (selected) {
                                selectedDays.add(d);
                              } else if (selectedDays.length > 1) {
                                selectedDays.remove(d);
                              }
                            }
                          });
                        },
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),

              // Dual tactile time capsules
              const Text(
                'Time',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  _TimeCapsule(
                    label: 'STARTS',
                    minutes: startMin,
                    isSelected: pickingTime == 'start',
                    onTap: () {
                      Haptics.select(context);
                      set(
                        () => pickingTime = pickingTime == 'start'
                            ? null
                            : 'start',
                      );
                    },
                  ),
                  const SizedBox(width: 12),
                  _TimeCapsule(
                    label: 'ENDS',
                    minutes: endMin,
                    isSelected: pickingTime == 'end',
                    onTap: () {
                      Haptics.select(context);
                      set(
                        () => pickingTime = pickingTime == 'end' ? null : 'end',
                      );
                    },
                  ),
                ],
              ),

              // Tactile time wheel + duration shortcuts (when picking)
              if (pickingTime != null) ...[
                const SizedBox(height: 12),
                if (pickingTime == 'start')
                  StudliTimePicker(
                    key: const ValueKey('start_picker'),
                    initialMinutes: startMin,
                    onTimeChanged: (newStart) {
                      set(() {
                        startMin = newStart;
                        if (endMin <= startMin) {
                          endMin = (startMin + 50).clamp(0, 1439);
                        }
                      });
                    },
                  )
                else
                  StudliTimePicker(
                    key: const ValueKey('end_picker'),
                    initialMinutes: endMin,
                    relativeStartMinutes: startMin,
                    onTimeChanged: (newEnd) {
                      set(() => endMin = newEnd);
                    },
                    onDurationSelected: (newEnd) {
                      set(() => endMin = newEnd);
                    },
                  ),
              ],

              // Real-time conflict warning banner
              if (conflict != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.amber.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: Colors.amber.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    children: [
                      const AppIcon(
                        AppIcons.about,
                        size: 20,
                        color: Colors.amber,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Overlaps with ${conflict.title} (${timetableClockLabel(conflict.startMin)}–${timetableClockLabel(conflict.endMin)}) on ${timetableDayName(conflictDay!)}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 16),

              // Side-by-side room and teacher row (Fixed 12px gap)
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: room,
                      maxLength: 40,
                      decoration: const InputDecoration(
                        labelText: 'Room',
                        counterText: '',
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: teacher,
                      maxLength: 60,
                      decoration: const InputDecoration(
                        labelText: 'Teacher',
                        counterText: '',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Collapsible bi-weekly pattern
              InkWell(
                onTap: () {
                  Haptics.select(context);
                  set(() => showAdvancedWeeks = !showAdvancedWeeks);
                },
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppIcon(
                        showAdvancedWeeks
                            ? AppIcons.chevronUp
                            : AppIcons.chevronDown,
                        size: 20,
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.6,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        showAdvancedWeeks
                            ? 'Hide alternating weeks'
                            : 'Alternating weeks',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: 0.65,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (showAdvancedWeeks) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final w in timetableWeeks)
                      PressScale(
                        child: ChoiceChip(
                          label: Text(_weekName(w)),
                          selected: weeks == w,
                          onSelected: (_) {
                            Haptics.select(context);
                            set(() => weeks = w);
                          },
                        ),
                      ),
                  ],
                ),
              ],

              // Error note
              if (error != null) ...[
                const SizedBox(height: 12),
                Text(
                  error!,
                  style: TextStyle(color: theme.colorScheme.secondary),
                ),
              ],

              // Success note (from Add & add another)
              if (successNote != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: theme.colorScheme.primary.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Row(
                    children: [
                      AppIcon(
                        AppIcons.checkCircle,
                        size: 20,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          successNote!,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 20),

              // Action buttons
              if (existing == null)
                Row(
                  children: [
                    Expanded(
                      child: PressScale(
                        child: OutlinedButton(
                          onPressed: isSaving
                              ? null
                              : () async {
                                  if (name.text.trim().isEmpty) {
                                    set(
                                      () => error = 'Give this class a name.',
                                    );
                                    return;
                                  }
                                  if (endMin <= startMin) {
                                    set(
                                      () => error =
                                          'The end time must be after the start.',
                                    );
                                    return;
                                  }
                                  if (selectedDays.isEmpty) {
                                    set(
                                      () => error = 'Select at least one day.',
                                    );
                                    return;
                                  }
                                  set(() {
                                    isSaving = true;
                                    error = null;
                                  });
                                  final savedTitle = name.text.trim();
                                  try {
                                    await repo.saveClassBatch(
                                      termId: resolvedTerm!,
                                      rows: [
                                        for (final d in selectedDays)
                                          TimetableDraftRow(
                                            day: d,
                                            title: savedTitle,
                                            room: room.text,
                                            teacher: teacher.text,
                                            startMin: startMin,
                                            endMin: endMin,
                                            kind: kind,
                                            weeks: weeks,
                                          ),
                                      ],
                                    );
                                    anyAdded = true;
                                    existingClasses = await repo.classes(
                                      termId: resolvedTerm,
                                    );
                                    await syncTimetableReminders(store);
                                    if (context.mounted) {
                                      Haptics.checkbox(context);
                                    }
                                    if (!sheetOpen || !context.mounted) return;
                                    name.clear();
                                    set(() {
                                      isSaving = false;
                                      successNote =
                                          'Added "$savedTitle" · Ready for next class';
                                    });
                                  } catch (e) {
                                    if (!sheetOpen || !context.mounted) return;
                                    set(() {
                                      isSaving = false;
                                      error = readableError(e);
                                    });
                                  }
                                },
                          child: const Text('Add & add another'),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: PressScale(
                        child: FilledButton(
                          onPressed: isSaving
                              ? null
                              : () async {
                                  if (name.text.trim().isEmpty) {
                                    set(
                                      () => error = 'Give this class a name.',
                                    );
                                    return;
                                  }
                                  if (endMin <= startMin) {
                                    set(
                                      () => error =
                                          'The end time must be after the start.',
                                    );
                                    return;
                                  }
                                  if (selectedDays.isEmpty) {
                                    set(
                                      () => error = 'Select at least one day.',
                                    );
                                    return;
                                  }
                                  set(() {
                                    isSaving = true;
                                    error = null;
                                  });
                                  try {
                                    await repo.saveClassBatch(
                                      termId: resolvedTerm!,
                                      rows: [
                                        for (final d in selectedDays)
                                          TimetableDraftRow(
                                            day: d,
                                            title: name.text.trim(),
                                            room: room.text,
                                            teacher: teacher.text,
                                            startMin: startMin,
                                            endMin: endMin,
                                            kind: kind,
                                            weeks: weeks,
                                          ),
                                      ],
                                    );
                                    anyAdded = true;
                                    if (context.mounted) {
                                      Navigator.pop(context, true);
                                    }
                                  } catch (e) {
                                    if (!sheetOpen || !context.mounted) return;
                                    set(() {
                                      isSaving = false;
                                      error = readableError(e);
                                    });
                                  }
                                },
                          child: const Text('Add class'),
                        ),
                      ),
                    ),
                  ],
                )
              else
                SizedBox(
                  width: double.infinity,
                  child: PressScale(
                    child: FilledButton(
                      onPressed: isSaving
                          ? null
                          : () async {
                              if (name.text.trim().isEmpty) {
                                set(() => error = 'Give this class a name.');
                                return;
                              }
                              if (endMin <= startMin) {
                                set(
                                  () => error =
                                      'The end time must be after the start.',
                                );
                                return;
                              }
                              set(() {
                                isSaving = true;
                                error = null;
                              });
                              try {
                                await repo.saveClass(
                                  id: existing.id,
                                  termId: resolvedTerm!,
                                  subjectId: existing.subjectId,
                                  title: name.text.trim(),
                                  room: room.text,
                                  teacher: teacher.text,
                                  day: selectedDays.first,
                                  startMin: startMin,
                                  endMin: endMin,
                                  kind: kind,
                                  weeks: weeks,
                                );
                                if (context.mounted) {
                                  Navigator.pop(context, true);
                                }
                              } catch (e) {
                                if (!sheetOpen || !context.mounted) return;
                                set(() {
                                  isSaving = false;
                                  error = readableError(e);
                                });
                              }
                            },
                      child: const Text('Save changes'),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    ),
  );
  sheetOpen = false;
  name.dispose();
  room.dispose();
  teacher.dispose();
  if (saved == true || anyAdded) {
    await syncTimetableReminders(store);
    try {
      final perm = await PlatformBridge.timetablePermission();
      if (perm['notifications'] == false) {
        await PlatformBridge.notificationPermission(request: true);
      }
    } catch (_) {}
    if (context.mounted) {
      feedback(
        context,
        existing == null
            ? (saved == true ? 'Class added.' : 'Classes added.')
            : 'Class updated.',
      );
    }
  }
}

String _kindName(String kind) => switch (kind) {
  'lab' => 'Lab',
  'tutorial' => 'Seminar',
  'other' => 'Other',
  _ => 'Lecture',
};

String _weekName(String weeks) => switch (weeks) {
  'odd' => 'Odd weeks (A)',
  'even' => 'Even weeks (B)',
  _ => 'Every week',
};

class _TimeCapsule extends StatelessWidget {
  final String label;
  final int minutes;
  final bool isSelected;
  final VoidCallback onTap;

  const _TimeCapsule({
    required this.label,
    required this.minutes,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final surface = theme.colorScheme.surfaceContainerHighest;

    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: isSelected
                ? primary.withValues(alpha: 0.08)
                : surface.withValues(alpha: 0.4),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected
                  ? primary
                  : theme.colorScheme.outlineVariant.withValues(alpha: 0.35),
              width: isSelected ? 1.5 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.3,
                  color: isSelected
                      ? primary
                      : theme.colorScheme.onSurface.withValues(alpha: 0.6),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                timetableClockLabel(minutes),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DayPresetChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _DayPresetChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        height: 44,
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: selected
                  ? theme.colorScheme.primary.withValues(alpha: 0.12)
                  : theme.colorScheme.surfaceContainerHighest.withValues(
                      alpha: 0.45,
                    ),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: selected
                    ? theme.colorScheme.primary
                    : theme.colorScheme.outlineVariant.withValues(alpha: 0.3),
              ),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurface,
              ),
            ),
          ),
        ),
      ),
    );
  }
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
            ValueListenableBuilder(
              valueListenable: reminderStatus(store),
              builder: (context, status, _) =>
                  status == ReminderStatus.failed ||
                      status == ReminderStatus.refreshFailed
                  ? TextButton.icon(
                      icon: const SketchIcon(Sketch.refresh),
                      onPressed: () => syncTimetableReminders(store),
                      label: const Text('Retry reminder update'),
                    )
                  : const SizedBox.shrink(),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              secondary: const SketchIcon(Sketch.reminder),
              title: const Text('Remind me before class'),
              value: enabled,
              onChanged: (v) async {
                set(() => enabled = v);
                await repo.setRemindersEnabled(v);
                await syncTimetableReminders(store);
                if (v && !allowed) {
                  final granted = await PlatformBridge.notificationPermission(
                    request: true,
                  );
                  if (!context.mounted) return;
                  set(() => allowed = granted);
                  if (!granted) await PlatformBridge.notificationSettings();
                }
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
                    PressScale(
                      child: ChoiceChip(
                        label: Text('$choice min'),
                        selected: lead == choice,
                        onSelected: (_) async {
                          if (lead != choice) Haptics.select(context);
                          set(() => lead = choice);
                          await repo.setLeadMinutes(choice);
                          await syncTimetableReminders(store);
                        },
                      ),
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
                    final granted = await PlatformBridge.notificationPermission(
                      request: true,
                    );
                    if (!context.mounted) return;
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
                  final sent = await PlatformBridge.timetableTest();
                  if (!sent && context.mounted) {
                    await PlatformBridge.notificationPermission(request: true);
                    final status = await PlatformBridge.timetablePermission();
                    final granted = status['notifications'] == true;
                    if (!context.mounted) return;
                    set(() => allowed = granted);
                    if (!granted && context.mounted) {
                      feedback(
                        context,
                        'Notifications are off in Android settings.',
                      );
                      await PlatformBridge.notificationSettings(
                        channelId: 'classes-v2',
                      );
                    } else if (granted) {
                      final retry = await PlatformBridge.timetableTest();
                      if (retry && context.mounted) {
                        feedback(context, 'Test reminder sent.');
                      }
                    }
                  } else if (sent && context.mounted) {
                    feedback(context, 'Test reminder sent.');
                  }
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
            const SizedBox(height: 6),
            PressScale(
              child: TextButton.icon(
                onPressed: () async {
                  await PlatformBridge.batteryOptimizationSettings();
                },
                icon: const SketchIcon(Sketch.settings, size: 20),
                label: const Text('Allow unrestricted background activity'),
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact,
                ),
              ),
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
      periodStarts: parseBellSchedule(
        bell.text,
      ).map(timetableMinutesLabel).toList(),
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
        error =
            'That did not look like the table. Keep the header line and try again.';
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
    appBar: AppBar(),
    body: ListView(
      padding: EdgeInsets.only(
        bottom: 40 + MediaQuery.paddingOf(context).bottom,
      ),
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
        'Copy the question, add a photo of your timetable, then paste the '
        "AI's reply back here.",
      ),
      const SizedBox(height: 20),
      SizedBox(
        width: double.infinity,
        child: PressScale(
          child: FilledButton.icon(
            onPressed: _copyPrompt,
            icon: const SketchIcon(Sketch.copy, size: 20),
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
          labelText: 'Bell schedule',
          hintText: '08:00, 08:50, 09:40',
          helperText: 'For period numbers like P1.',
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
            PressScale(
              child: ChoiceChip(
                label: Text(entry.value),
                selected: termWeeks == entry.key,
                onSelected: (_) => setState(() => termWeeks = entry.key),
              ),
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
      for (var day = 1; day <= 7; day++) ..._dayPreview(context, day),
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
