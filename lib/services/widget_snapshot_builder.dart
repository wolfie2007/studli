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
  'noFavoritesHint': 'Star a subject to put it here',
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
    final sName = c.subjectId != null ? (subjectNames[c.subjectId] ?? c.title) : c.title;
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
    final diffDays = overrideDate.difference(DateTime(currentTime.year, currentTime.month, currentTime.day)).inDays;
    if (diffDays >= 0 && diffDays <= 14) {
      exceptions.add({
        'date': overrideDate.toIso8601String().substring(0, 10),
        'weekday': timetableWeekday(o.day),
        'start': timetableMinutesLabel(o.startMin ?? c.startMin),
        'cancelled': o.action == 'cancelled',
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
      'fileId': m['fileId'] ?? m['id'] ?? '',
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
    'v': 1,
    'locale': locale,
    'labels': labels ?? defaultWidgetLabels,
    'exams': cappedExams,
    'classes': mappedClasses,
    'classExceptions': exceptions,
    'recent': mappedRecent,
    'favorites': mappedFavorites,
  };
}

/// Builds the snapshot from the live LibraryStore.
Future<Map<String, dynamic>> buildWidgetSnapshot(LibraryStore store) async {
  // Query subjects
  final subjects = await store.subjects();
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

  // Query recent materials
  final recentMaterials = await store.db.query(
    'materials',
    where: "state != 'deleted' AND opened IS NOT NULL",
    orderBy: 'opened DESC',
    limit: 3,
  );

  // Query favorite subjects
  final favoriteSubjects = subjects.take(4).toList();

  return buildWidgetSnapshotData(
    exams: exams,
    classes: classes,
    overrides: overrides,
    recentMaterials: recentMaterials,
    subjectNames: subjectNames,
    subjectCovers: subjectCovers,
    favoriteSubjects: favoriteSubjects,
  );
}
