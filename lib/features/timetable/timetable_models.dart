import '../../core/models.dart';

const timetableDays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const timetableKinds = ['lecture', 'lab', 'tutorial', 'other'];
const timetableWeeks = ['all', 'odd', 'even'];
const timetableMaxClasses = 250;
const timetableDefaultLead = 15;
const timetableLeadChoices = [5, 10, 15, 30, 60];

String timetableDayName(int day) =>
    day >= 1 && day <= timetableDays.length ? timetableDays[day - 1] : '?';

/// Calendar-day index (1970-01-01 = 0) computed from the local date only, so
/// wall-clock math stays stable across timezones and daylight saving.
int epochDayOf(DateTime date) =>
    DateTime.utc(date.year, date.month, date.day).millisecondsSinceEpoch ~/
    Duration.millisecondsPerDay;

/// Local midnight for a calendar-day index.
DateTime timetableDate(int epochDay) {
  final utc = DateTime.utc(1970, 1, 1).add(Duration(days: epochDay));
  return DateTime(utc.year, utc.month, utc.day);
}

/// Resolve a wall-clock class minute without elapsed-time DST arithmetic.
DateTime timetableLocalTime(int epochDay, int minutes) {
  final day = timetableDate(epochDay);
  return DateTime(day.year, day.month, day.day, minutes ~/ 60, minutes % 60);
}

/// ISO weekday (1 = Monday … 7 = Sunday) for a calendar-day index.
/// 1970-01-01 was a Thursday, so the offset is 3.
int timetableWeekday(int epochDay) => ((epochDay + 3) % 7) + 1;

String timetableMinutesLabel(int minutes) =>
    '${(minutes ~/ 60).toString().padLeft(2, '0')}:'
    '${(minutes % 60).toString().padLeft(2, '0')}';

/// A room reads as a place, not as a countdown.
///
/// "D-1" on its own looks like "day minus one"; "Room D-1" is unambiguous
/// wherever the code lands (V7).
String timetableRoomLabel(String room) =>
    room.isEmpty ? 'Room not set' : 'Room $room';

/// Wall-clock label like `1:05 pm`, for notifications and the schedule list.
String timetableClockLabel(int minutes) {
  final hour24 = minutes ~/ 60;
  final hour = hour24 % 12 == 0 ? 12 : hour24 % 12;
  return '$hour:${(minutes % 60).toString().padLeft(2, '0')} '
      '${hour24 < 12 ? 'am' : 'pm'}';
}

class TimetableTerm {
  final DataRow data;
  const TimetableTerm(this.data);
  String get id => data['id'] as String;
  String get name => data['name'] as String;
  int? get startDay => data['startDay'] as int?;
  int? get endDay => data['endDay'] as int?;
  bool get active => data['active'] == 1;
}

class TimetableClass {
  final DataRow data;
  const TimetableClass(this.data);
  String get id => data['id'] as String;
  String get termId => data['termId'] as String;
  String? get subjectId => data['subjectId'] as String?;
  String get title => data['title'] as String;
  String get teacher => data['teacher'] as String? ?? '';
  String get room => data['room'] as String? ?? '';
  int get day => data['day'] as int;
  int get startMin => data['startMin'] as int;
  int get endMin => data['endMin'] as int;
  String get kind => data['kind'] as String? ?? 'lecture';
  String get weeks => data['weeks'] as String? ?? 'all';
  String get startLabel => timetableMinutesLabel(startMin);
  String get endLabel => timetableMinutesLabel(endMin);
  String get roomLabel => timetableRoomLabel(room);
}

class TimetableOverride {
  final DataRow data;
  const TimetableOverride(this.data);
  String get id => data['id'] as String;
  String get classId => data['classId'] as String;
  int get day => data['day'] as int;
  String get action => data['action'] as String;
  String? get room => data['room'] as String?;
  int? get startMin => data['startMin'] as int?;
  int? get endMin => data['endMin'] as int?;
}

class TimetableBreak {
  final DataRow data;
  const TimetableBreak(this.data);
  String get id => data['id'] as String;
  String get termId => data['termId'] as String;
  int get fromDay => data['fromDay'] as int;
  int get toDay => data['toDay'] as int;
  String get label => data['label'] as String? ?? '';
  bool covers(int day) => day >= fromDay && day <= toDay;
}

class TimetableOccurrence {
  final int day;
  final TimetableClass entry;
  final int startMin;
  final int endMin;
  final String room;
  final bool cancelled;
  final bool moved;
  const TimetableOccurrence({
    required this.day,
    required this.entry,
    required this.startMin,
    required this.endMin,
    required this.room,
    this.cancelled = false,
    this.moved = false,
  });
  String get startLabel => timetableMinutesLabel(startMin);
  String get endLabel => timetableMinutesLabel(endMin);
  String get roomLabel => timetableRoomLabel(room);
  bool get roomMissing => room.isEmpty;
}

class TimetableDraftRow {
  final int day;
  final int startMin;
  final int endMin;
  final String title;
  final String room;
  final String teacher;
  final String kind;
  final String weeks;
  const TimetableDraftRow({
    required this.day,
    required this.startMin,
    required this.endMin,
    required this.title,
    this.room = '',
    this.teacher = '',
    this.kind = 'lecture',
    this.weeks = 'all',
  });
  String get startLabel => timetableMinutesLabel(startMin);
  String get endLabel => timetableMinutesLabel(endMin);
}

class TimetableProblem {
  final int line;
  final String text;
  final String reason;
  const TimetableProblem(this.line, this.text, this.reason);
}
