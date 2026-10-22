import '../core/library_store.dart';
import '../core/models.dart';
import '../features/exams/exam_models.dart';
import '../features/exams/exam_repository.dart';
import '../features/timetable/timetable_models.dart';
import '../features/timetable/timetable_repository.dart';

const defaultWidgetLabels = <String, String>{
  'exam': 'Exam',
  'day': 'day',
  'days': 'days',
  'today': 'Today',
  'nextClass': 'Next class',
  'now': 'Now',
  'then': 'Then',
  'tomorrow': 'Tomorrow',
  'min': 'min',
  'hour': 'hour',
  'hours': 'hours',
  'lastClassToday': 'Last class today',
  'doneForToday': 'Done for today',
  'next30': 'Next 30 days',
  'noOtherExams': 'No other exams in the next 30 days',
  'noExams': 'No exams yet',
  'noExamsHint': 'Tap to add a date',
  'noTimetable': 'Import your timetable',
  'noTimetableHint': 'Tap to add your classes',
  'nothingOpened': 'Nothing opened yet',
  'nothingOpenedHint': 'Open a deck to continue here',
  'fileUnavailable': 'File unavailable',
  'fileUnavailableHint': 'Tap to open your Library',
  'noFavorites': 'No favorites yet',
  'noFavoritesHint': 'Star a material to put it here',
  'searchEverything': 'Search everything',
  'search': 'Search',
  'newNote': 'New note',
  'addFiles': 'Add files',
  'library': 'Library',
};

String bookCoverToColorId(String? cover) {
  switch (cover) {
    case 'paper':
      return 'white';
    case 'orange':
      return 'orange';
    case 'ink':
    default:
      return 'charcoal';
  }
}

/// Pure data builder for the widget snapshot JSON.
/// Fully testable without requiring SQLite or platform bindings.
Map<String, dynamic> buildWidgetSnapshotData({
  required List<Exam> exams,
  required List<TimetableClass> classes,
  List<TimetableOccurrence>? datedOccurrences,
  List<Map<String, dynamic>>? starredMaterials,
  List<TimetableOverride> overrides = const [],
  required List<Map<String, dynamic>> recentMaterials,
  required Map<String, String> subjectNames,
  required Map<String, String> subjectCovers,
  required List<Subject> favoriteSubjects,
  String locale = 'en',
  Map<String, String>? labels,
  DateTime? now,
}) {
  final currentTime = now ?? DateTime.now();

  // 1. Exams: cap at 8, sorted by date then time
  final sortedExams = List<Exam>.from(exams)
    ..sort((a, b) {
      final dateCmp = a.date.compareTo(b.date);
      if (dateCmp != 0) return dateCmp;
      return (a.time ?? '').compareTo(b.time ?? '');
    });
  final cappedExams = sortedExams.take(8).map((e) => e.toMap()).toList();

  // 2. Classes: weekly pattern capped at 60
  final mappedClasses = classes.take(60).map((c) {
    final sName = c.subjectId != null
        ? (subjectNames[c.subjectId] ?? c.title)
        : c.title;
    return <String, dynamic>{
      'subjectId': ?c.subjectId,
      'subject': sName,
      if (c.room.isNotEmpty) 'room': c.room,
      'weekday': c.day,
      'start': timetableMinutesLabel(c.startMin),
      'end': timetableMinutesLabel(c.endMin),
    };
  }).toList();

  // 3. Class exceptions for next 14 days
  final exceptions = <Map<String, dynamic>>[];
  final classById = {for (final c in classes) c.id: c};
  for (final o in overrides) {
    final c = classById[o.classId];
    if (c == null) continue;
    final overrideDate = timetableDate(o.day);
    final diffDays = overrideDate
        .difference(
          DateTime(currentTime.year, currentTime.month, currentTime.day),
        )
        .inDays;
    if (diffDays >= 0 && diffDays <= 14) {
      exceptions.add({
        'date': overrideDate.toIso8601String().substring(0, 10),
        'weekday': timetableWeekday(o.day),
        'start': timetableMinutesLabel(o.startMin ?? c.startMin),
        'cancelled': o.action == 'cancel',
      });
    }
  }

  // 4. Recent materials: up to 3
  final mappedRecent = <Map<String, dynamic>>[];
  for (final m in recentMaterials.take(3)) {
    final subId = m['subjectId'] as String?;
    final subName = subId != null ? (subjectNames[subId] ?? '') : '';
    final subCover = subId != null ? subjectCovers[subId] : null;
    mappedRecent.add({
      'fileId': m['id'] ?? m['fileId'] ?? '',
      'type': m['type'] ?? 'pdf',
      'subjectId': ?subId,
      'title': m['title'] ?? '',
      'subject': subName,
      'page': (m['page'] as num?)?.toInt() ?? 1,
      'total': (m['total'] as num?)?.toInt() ?? 1,
      'colorId': bookCoverToColorId(subCover),
    });
  }

  // 5. Favorites: up to 4
  final mappedFavorites = <Map<String, dynamic>>[];
  for (final s in favoriteSubjects.take(4)) {
    mappedFavorites.add({
      'id': s.id,
      'type': 'subject',
      'title': s.name,
      'count': s.count,
      'colorId': bookCoverToColorId(s.cover),
    });
  }

  return {
    'v': datedOccurrences == null ? 1 : 2,
    if (datedOccurrences != null) ...{
      'generatedAt': DateTime(
        currentTime.year,
        currentTime.month,
        currentTime.day,
      ).millisecondsSinceEpoch,
      'validThrough': DateTime(
        currentTime.year,
        currentTime.month,
        currentTime.day + 32,
      ).millisecondsSinceEpoch,
      'timezone': currentTime.timeZoneName,
      'occurrences': [
        for (final occurrence in datedOccurrences.where((o) => !o.cancelled))
          {
            'id': '${occurrence.entry.id}#${occurrence.day}',
            'classId': occurrence.entry.id,
            'date': timetableDate(
              occurrence.day,
            ).toIso8601String().substring(0, 10),
            'subjectId': ?occurrence.entry.subjectId,
            'subject': occurrence.entry.title,
            'room': occurrence.room,
            'start': occurrence.startLabel,
            'end': occurrence.endLabel,
          },
      ],
    },
    'locale': locale,
    'labels': labels ?? defaultWidgetLabels,
    'exams': cappedExams,
    'classes': mappedClasses,
    // Dated rows already apply class-specific changes. Legacy time-only
    // exceptions would also cancel an unrelated class at the same start time.
    'classExceptions': datedOccurrences == null ? exceptions : [],
    'recent': mappedRecent,
    'favorites': starredMaterials == null
        ? mappedFavorites
        : [
            for (final m in starredMaterials.take(4))
              {
                'id': m['id'],
                'type': 'material',
                'title': m['title'],
                'count': 1,
                'colorId': bookCoverToColorId(subjectCovers[m['subjectId']]),
              },
          ],
  };
}

/// Builds the snapshot from the live LibraryStore.
Future<Map<String, dynamic>> buildWidgetSnapshot(
  LibraryStore store,
) => store.lock.synchronized(() async {
  // Query subjects
  final subjects = (await store.db.query('subjects')).map(Subject.new).toList();
  final subjectNames = {for (final s in subjects) s.id: s.name};
  final subjectCovers = {for (final s in subjects) s.id: s.cover};

  // Query exams
  final examRepo = ExamRepository(store);
  final exams = await examRepo.upcomingExams(limit: 8);

  // Query timetable classes & overrides
  final timetableRepo = TimetableRepository(store);
  final term = await timetableRepo.activeTerm();
  final classes = term != null
      ? await timetableRepo.classes(termId: term.id)
      : <TimetableClass>[];
  final overrides = await timetableRepo.overrides();
  final today = epochDayOf(DateTime.now());
  final dated = await timetableRepo.occurrences(
    fromDay: today,
    toDay: today + 31,
  );

  // Query recent materials
  final recentRows = await store.db.query(
    'materials',
    where:
        "deletedUntil IS NULL AND opened IS NOT NULL AND (type='note' OR state != 'missing')",
    orderBy: 'opened DESC',
  );
  final recentMaterials = <Map<String, Object?>>[];
  for (final row in recentRows) {
    final fileId = row['fileId'] as String?;
    if (row['type'] == 'note' ||
        (fileId != null && await store.fileFor(fileId).exists())) {
      recentMaterials.add(row);
      if (recentMaterials.length == 3) break;
    }
  }

  // Query favorite subjects
  final starred = await store.db.query(
    'materials',
    where: 'deletedUntil IS NULL AND favorite=1',
    orderBy: 'favorited DESC,id',
    limit: 4,
  );
  final favoriteSubjects = <Subject>[];

  return buildWidgetSnapshotData(
    exams: exams,
    classes: classes,
    overrides: overrides,
    datedOccurrences: dated,
    starredMaterials: starred,
    recentMaterials: recentMaterials,
    subjectNames: subjectNames,
    subjectCovers: subjectCovers,
    favoriteSubjects: favoriteSubjects,
  );
});
