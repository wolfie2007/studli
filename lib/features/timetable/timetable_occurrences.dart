import 'timetable_models.dart';

/// Expands timetable classes into dated occurrences for the inclusive
/// [fromDay]..[toDay] epoch-day window. Applies term bounds, holiday breaks,
/// alternate-week patterns and per-date overrides.
List<TimetableOccurrence> timetableOccurrences({
  required TimetableTerm? term,
  required List<TimetableClass> classes,
  List<TimetableBreak> breaks = const [],
  List<TimetableOverride> overrides = const [],
  required int fromDay,
  required int toDay,
}) {
  if (classes.isEmpty) return const [];
  var startDay = fromDay;
  var endDay = toDay;
  final termStart = term?.startDay;
  final termEnd = term?.endDay;
  if (termStart != null && startDay < termStart) startDay = termStart;
  if (termEnd != null && endDay > termEnd) endDay = termEnd;
  if (endDay < startDay) return const [];
  final overrideByKey = <String, TimetableOverride>{
    for (final override in overrides)
      '${override.classId}@${override.day}': override,
  };
  final result = <TimetableOccurrence>[];
  for (var day = startDay; day <= endDay; day++) {
    var onBreak = false;
    for (final rest in breaks) {
      if (rest.covers(day)) {
        onBreak = true;
        break;
      }
    }
    if (onBreak) continue;
    final weekday = timetableWeekday(day);
    for (final entry in classes) {
      if (entry.day != weekday) continue;
      if (!_occursOn(entry, termStart, day)) continue;
      final override = overrideByKey['${entry.id}@$day'];
      if (override != null && override.action == 'cancel') {
        result.add(
          TimetableOccurrence(
            day: day,
            entry: entry,
            startMin: entry.startMin,
            endMin: entry.endMin,
            room: entry.room,
            cancelled: true,
          ),
        );
        continue;
      }
      result.add(
        TimetableOccurrence(
          day: day,
          entry: entry,
          startMin: override?.startMin ?? entry.startMin,
          endMin: override?.endMin ?? entry.endMin,
          room: override?.room ?? entry.room,
          moved: override != null,
        ),
      );
    }
  }
  result.sort((a, b) {
    final byDay = a.day.compareTo(b.day);
    if (byDay != 0) return byDay;
    final byStart = a.startMin.compareTo(b.startMin);
    if (byStart != 0) return byStart;
    return a.entry.title.compareTo(b.entry.title);
  });
  return result;
}

/// Whether [entry] runs on the given calendar day. Alternate weeks count from
/// the term's week 1: week 1 (index 0) is odd, week 2 is even, and so on.
bool _occursOn(TimetableClass entry, int? termStart, int day) {
  if (entry.weeks != 'odd' && entry.weeks != 'even') return true;
  if (termStart == null) return true;
  if (day < termStart) return false;
  final weekIndex = (day - termStart) ~/ 7;
  return entry.weeks == 'odd' ? weekIndex.isEven : weekIndex.isOdd;
}

/// The first non-cancelled occurrence with start at or after [day]/[minute].
TimetableOccurrence? nextTimetableOccurrence(
  List<TimetableOccurrence> occurrences, {
  required int day,
  required int minute,
}) {
  for (final occurrence in occurrences) {
    if (occurrence.cancelled) continue;
    if (occurrence.day > day ||
        (occurrence.day == day && occurrence.startMin >= minute)) {
      return occurrence;
    }
  }
  return null;
}

/// The class currently in session at [day]/[minute], if any.
TimetableOccurrence? currentTimetableOccurrence(
  List<TimetableOccurrence> occurrences, {
  required int day,
  required int minute,
}) {
  for (final occurrence in occurrences) {
    if (occurrence.cancelled) continue;
    if (occurrence.day == day &&
        occurrence.startMin <= minute &&
        minute < occurrence.endMin) {
      return occurrence;
    }
  }
  return null;
}
