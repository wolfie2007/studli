import '../../core/models.dart';
import 'timetable_models.dart';

class TimetableParseResult {
  final List<TimetableDraftRow> rows;
  final List<TimetableProblem> problems;
  final int duplicates;
  const TimetableParseResult({
    required this.rows,
    this.problems = const [],
    this.duplicates = 0,
  });

  bool get ok => rows.isNotEmpty;
  bool get hasAlternatingWeeks =>
      rows.any((row) => row.weeks == 'odd' || row.weeks == 'even');

  List<String> get subjects {
    final seen = <String>{};
    final ordered = <String>[];
    for (final row in rows) {
      if (seen.add(normalize(row.title))) ordered.add(row.title);
    }
    return ordered;
  }
}

const _dayAliases = {
  'mon': 1,
  'monday': 1,
  'mo': 1,
  'tue': 2,
  'tues': 2,
  'tuesday': 2,
  'tu': 2,
  'wed': 3,
  'weds': 3,
  'wednesday': 3,
  'we': 3,
  'thu': 4,
  'thur': 4,
  'thurs': 4,
  'thursday': 4,
  'th': 4,
  'fri': 5,
  'friday': 5,
  'fr': 5,
  'sat': 6,
  'saturday': 6,
  'sa': 6,
  'sun': 7,
  'sunday': 7,
  'su': 7,
};

const _headerAliases = <String, String>{
  'day': 'day',
  'days': 'day',
  'weekday': 'day',
  'week day': 'day',
  'start': 'start',
  'starts': 'start',
  'start time': 'start',
  'starttime': 'start',
  'from': 'start',
  'begin': 'start',
  'begins': 'start',
  'begin time': 'start',
  'start at': 'start',
  'end': 'end',
  'ends': 'end',
  'end time': 'end',
  'endtime': 'end',
  'to': 'end',
  'finish': 'end',
  'finishes': 'end',
  'till': 'end',
  'until': 'end',
  'end at': 'end',
  'subject': 'subject',
  'subject name': 'subject',
  'class': 'subject',
  'class name': 'subject',
  'course': 'subject',
  'course name': 'subject',
  'title': 'subject',
  'module': 'subject',
  'paper': 'subject',
  'room': 'room',
  'rooms': 'room',
  'room no': 'room',
  'room number': 'room',
  'location': 'room',
  'venue': 'room',
  'hall': 'room',
  'classroom': 'room',
  'class room': 'room',
  'place': 'room',
  'teacher': 'teacher',
  'instructor': 'teacher',
  'faculty': 'teacher',
  'professor': 'teacher',
  'prof': 'teacher',
  'tutor': 'teacher',
  'lecturer': 'teacher',
  'taught by': 'teacher',
  'type': 'kind',
  'kind': 'kind',
  'class type': 'kind',
  'session': 'kind',
  'session type': 'kind',
  'weeks': 'weeks',
  'week': 'weeks',
  'pattern': 'weeks',
  'week pattern': 'weeks',
  'week type': 'weeks',
  'alternating': 'weeks',
  'alternation': 'weeks',
  'parity': 'weeks',
};

String _headerKey(String cell) {
  var value = cell.toLowerCase().replaceAll('"', '').trim();
  value = value.replaceAll(RegExp(r'[.:#*]+'), ' ');
  value = value.replaceAll(RegExp(r'\s+'), ' ').trim();
  return _headerAliases[value] ?? '';
}

String _detectDelimiter(String headerLine) {
  var best = ',';
  var bestCount = 0;
  for (final delimiter in [',', ';', '\t']) {
    var count = 0;
    var quoted = false;
    for (var i = 0; i < headerLine.length; i++) {
      final ch = headerLine[i];
      if (ch == '"') {
        quoted = !quoted;
      } else if (ch == delimiter && !quoted) {
        count++;
      }
    }
    if (count > bestCount) {
      bestCount = count;
      best = delimiter;
    }
  }
  return best;
}

List<String> _splitRow(String line, String delimiter) {
  final cells = <String>[];
  final buffer = StringBuffer();
  var quoted = false;
  for (var i = 0; i < line.length; i++) {
    final ch = line[i];
    if (ch == '"') {
      if (quoted && i + 1 < line.length && line[i + 1] == '"') {
        buffer.write('"');
        i++;
      } else {
        quoted = !quoted;
      }
    } else if (ch == delimiter && !quoted) {
      cells.add(buffer.toString());
      buffer.clear();
    } else {
      buffer.write(ch);
    }
  }
  cells.add(buffer.toString());
  return cells.map((cell) => cell.trim()).toList();
}

int? _parseDay(String raw) {
  final value = raw.toLowerCase().replaceAll('.', '').trim();
  if (value.isEmpty) return null;
  final number = int.tryParse(value);
  if (number != null && number >= 1 && number <= 7) return number;
  return _dayAliases[value];
}

int? _parseTime(String raw) {
  var value = raw.toLowerCase().replaceAll(RegExp(r'\s+'), '');
  value = value
      .replaceAll('a.m.', 'am')
      .replaceAll('p.m.', 'pm')
      .replaceAll('a.m', 'am')
      .replaceAll('p.m', 'pm');
  if (value.isEmpty) return null;
  if (RegExp(r'^\d{1,2}:\d{2}:\d{2}$').hasMatch(value)) {
    value = value.substring(0, value.lastIndexOf(':'));
  }
  String? meridiem;
  if (value.endsWith('am') || value.endsWith('pm')) {
    meridiem = value.substring(value.length - 2);
    value = value.substring(0, value.length - 2);
  }
  final match = RegExp(r'^(\d{1,2})[:.]?(\d{2})?$').firstMatch(value);
  if (match == null) return null;
  var hours = int.parse(match.group(1)!);
  final minutes = match.group(2) == null ? 0 : int.parse(match.group(2)!);
  if (meridiem != null && (hours < 1 || hours > 12)) return null;
  if (meridiem == 'pm' && hours < 12) hours += 12;
  if (meridiem == 'am' && hours == 12) hours = 0;
  if (hours > 23 || minutes > 59) return null;
  return hours * 60 + minutes;
}

(int, int)? _parseTimeRange(String raw) {
  final parts = raw.split(RegExp(r'\s*[-–—]\s*'));
  if (parts.length != 2) return null;
  final start = _parseTime(parts[0]);
  final end = _parseTime(parts[1]);
  if (start == null || end == null) return null;
  return (start, end);
}

String? _parseWeeks(String raw) {
  final value = raw.toLowerCase().replaceAll('.', '').trim();
  if (value.isEmpty ||
      const [
        'all',
        'every',
        'every week',
        'each',
        'weekly',
        '-',
      ].contains(value)) {
    return 'all';
  }
  if (const [
    'odd',
    'a',
    'week a',
    'alternate',
    'odd week',
    'odd weeks',
  ].contains(value)) {
    return 'odd';
  }
  if (const [
    'even',
    'b',
    'week b',
    'even week',
    'even weeks',
  ].contains(value)) {
    return 'even';
  }
  return null;
}

String _parseKind(String raw) {
  final value = raw.toLowerCase().trim();
  if (value.isEmpty) return 'lecture';
  if (value.startsWith('lab') || value.startsWith('prac')) return 'lab';
  if (value.startsWith('tut') || value.startsWith('sem')) return 'tutorial';
  if (value.startsWith('lec') ||
      value.startsWith('class') ||
      value.startsWith('theory')) {
    return 'lecture';
  }
  return 'other';
}

String _cleanPlace(String raw) {
  final value = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
  final lower = value.toLowerCase();
  if (const [
    'unknown',
    'n/a',
    'na',
    'none',
    '-',
    '—',
    'tba',
    'tbd',
    '?',
  ].contains(lower)) {
    return '';
  }
  return value;
}

/// Parses a single clock value (24h `HH:MM`, 12h `8:30 am`, dotted `08.30`)
/// into minutes past midnight. Returns null when it cannot be read.
int? parseTimetableTime(String raw) => _parseTime(raw);

/// Reads a bell schedule ("08:00, 08:50, 9:40") into ordered period start
/// minutes. Blank or unreadable parts are skipped.
List<int> parseBellSchedule(String input) {
  final times = <int>[];
  for (final part in input.split(RegExp(r'[,;\n]'))) {
    final value = _parseTime(part);
    if (value != null) times.add(value);
  }
  return times;
}

TimetableParseResult parseTimetableCsv(String input) {
  final cleaned = input.replaceAll('\uFEFF', '');
  final lines = cleaned.split(RegExp(r'\r\n|\r|\n'));
  var headerIndex = -1;
  var delimiter = ',';
  var columns = <String, int>{};
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i].trim();
    if (line.isEmpty || line.startsWith('```')) continue;
    final candidate = _detectDelimiter(line);
    final cells = _splitRow(line, candidate);
    if (cells.length < 3) continue;
    final mapped = <String, int>{};
    for (var c = 0; c < cells.length; c++) {
      final key = _headerKey(cells[c]);
      if (key.isNotEmpty && !mapped.containsKey(key)) mapped[key] = c;
    }
    if (mapped.containsKey('day') &&
        mapped.containsKey('start') &&
        mapped.containsKey('subject')) {
      headerIndex = i;
      delimiter = candidate;
      columns = mapped;
      break;
    }
  }
  if (headerIndex < 0) {
    return const TimetableParseResult(
      rows: [],
      problems: [
        TimetableProblem(
          0,
          '',
          'Could not find a table header. Keep the first line exactly '
              'day,start,end,subject,room,teacher,type,weeks',
        ),
      ],
    );
  }
  final rows = <TimetableDraftRow>[];
  final problems = <TimetableProblem>[];
  final seen = <String>{};
  var duplicates = 0;
  for (var i = headerIndex + 1; i < lines.length; i++) {
    final line = lines[i].trim();
    if (line.isEmpty || line.startsWith('```')) continue;
    if (!line.contains(delimiter)) {
      if (rows.isNotEmpty) break;
      continue;
    }
    if (rows.length >= timetableMaxClasses) {
      problems.add(
        TimetableProblem(
          i + 1,
          limited(line, 60),
          'Only the first $timetableMaxClasses classes are imported.',
        ),
      );
      break;
    }
    final cells = _splitRow(line, delimiter);
    String cell(String key) {
      final index = columns[key];
      if (index == null || index >= cells.length) return '';
      return cells[index];
    }

    final day = _parseDay(cell('day'));
    if (day == null) {
      problems.add(
        TimetableProblem(
          i + 1,
          limited(line, 60),
          'Unrecognized day. Use Mon, Tue, Wed, Thu, Fri, Sat or Sun.',
        ),
      );
      continue;
    }
    var startText = cell('start');
    var endText = cell('end');
    var start = _parseTime(startText);
    var end = _parseTime(endText);
    if (end == null && endText.isEmpty) {
      final range = _parseTimeRange(startText);
      if (range != null) {
        start = range.$1;
        end = range.$2;
        endText = 'range';
      }
    }
    if (start == null) {
      problems.add(
        TimetableProblem(
          i + 1,
          limited(line, 60),
          'Could not read the start time. Use 24-hour HH:MM like 08:30.',
        ),
      );
      continue;
    }
    if (end == null) {
      problems.add(
        TimetableProblem(
          i + 1,
          limited(line, 60),
          'Could not read the end time. Use 24-hour HH:MM like 09:50.',
        ),
      );
      continue;
    }
    if (end <= start) {
      problems.add(
        TimetableProblem(
          i + 1,
          limited(line, 60),
          'The end time is not after the start time.',
        ),
      );
      continue;
    }
    final title = limited(cell('subject').trim(), 80);
    if (title.isEmpty) {
      problems.add(
        TimetableProblem(i + 1, limited(line, 60), 'This class has no name.'),
      );
      continue;
    }
    String weeks = 'all';
    final weeksText = cell('weeks');
    if (weeksText.isEmpty) {
      weeks = 'all';
    } else {
      final parsed = _parseWeeks(weeksText);
      if (parsed == null) {
        problems.add(
          TimetableProblem(
            i + 1,
            limited(line, 60),
            'Unclear week pattern "$weeksText". Use all, odd or even.',
          ),
        );
        continue;
      }
      weeks = parsed;
    }
    final room = limited(_cleanPlace(cell('room')), 40);
    final teacher = limited(_cleanPlace(cell('teacher')), 60);
    final kind = _parseKind(cell('kind'));
    final key =
        '$day|$start|$end|${normalize(title)}|${normalize(room)}|$weeks';
    if (!seen.add(key)) {
      duplicates++;
      continue;
    }
    rows.add(
      TimetableDraftRow(
        day: day,
        startMin: start,
        endMin: end,
        title: title,
        room: room,
        teacher: teacher,
        kind: kind,
        weeks: weeks,
      ),
    );
  }
  return TimetableParseResult(
    rows: rows,
    problems: problems,
    duplicates: duplicates,
  );
}

const _promptCore = '''
Convert my class timetable into CSV.

Output rules:
- Output only the CSV. No explanations, no notes, no markdown fences.
- The first line must be exactly:
day,start,end,subject,room,teacher,type,weeks
- day: Mon, Tue, Wed, Thu, Fri, Sat or Sun
- start/end: 24-hour clock as HH:MM (example 08:30). Convert any other time format.
- subject: the class or course name, short (2 to 6 words)
- room: exactly as shown (example C-204 or Lab 3). If it is missing, write unknown
- teacher: teacher name if shown, otherwise write unknown
- type: lecture, lab, tutorial or other
- weeks: all, odd or even. If my timetable uses A/B weeks, use odd for A and even for B.
- One row per class per day. If the same class happens on Monday and Wednesday, write two rows.
- Do not invent rooms or teachers. Do not merge different classes into one row.
''';

String aiTimetablePrompt({List<String> periodStarts = const []}) {
  final buffer = StringBuffer(_promptCore);
  if (periodStarts.isNotEmpty) {
    buffer.writeln(
      'If my timetable uses period numbers (P1, P2, "1st period") instead '
      'of clock times, convert them with this bell schedule (a period ends '
      'when the next one starts, and the last one lasts 45 minutes):',
    );
    for (var i = 0; i < periodStarts.length; i++) {
      buffer.writeln('P${i + 1} = ${periodStarts[i]}');
    }
  }
  buffer.writeln();
  buffer.writeln('Here is my timetable:');
  buffer.write('<paste your timetable text here, or attach a photo or PDF>');
  return buffer.toString();
}
