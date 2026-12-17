import 'package:sqflite/sqflite.dart';

import '../../core/library_store.dart';
import '../../core/models.dart';
import 'timetable_models.dart';
import 'timetable_occurrences.dart';

/// Settings keys stored in the shared `settings` blob.
const timetableRemindersKey = 'timetableReminders';
const timetableLeadKey = 'timetableLead';
const timetableStartPingKey = 'timetableStartPing';
const timetablePausedUntilKey = 'timetablePausedUntil';

class TimetableImportSummary {
  final String termId;
  final int classes;
  final int subjectsCreated;
  const TimetableImportSummary({
    required this.termId,
    required this.classes,
    required this.subjectsCreated,
  });
}

/// Reads and writes the timetable tables added in schema version 5. All writes
/// run under the store lock, commit in a single transaction and fan out one
/// change notification, matching the classroom sync repository.
class TimetableRepository {
  final LibraryStore store;
  final Map<String, Object?>? _reminderSettings;
  const TimetableRepository(
    this.store, {
    Map<String, Object?>? reminderSettings,
  }) : _reminderSettings = reminderSettings;

  Map<String, Object?> get _settings => _reminderSettings ?? store.settings;

  /// Reminder settings. Defaults are chosen so a freshly imported timetable
  /// starts reminding without further setup.
  bool get remindersEnabled => _settings[timetableRemindersKey] != false;
  int get leadMinutes {
    final value = _settings[timetableLeadKey];
    return value is int && timetableLeadChoices.contains(value)
        ? value
        : timetableDefaultLead;
  }

  bool get startPing => _settings[timetableStartPingKey] == true;
  int? get pausedUntil {
    final value = _settings[timetablePausedUntilKey];
    return value is int ? value : null;
  }

  bool pausedOn(int day) {
    final until = pausedUntil;
    return until != null && day <= until;
  }

  Future<void> setRemindersEnabled(bool value) =>
      store.setSetting(timetableRemindersKey, value);

  Future<void> setLeadMinutes(int value) async {
    if (!timetableLeadChoices.contains(value)) {
      throw const FormatException('Choose a valid reminder time.');
    }
    await store.setSetting(timetableLeadKey, value);
  }

  Future<void> setStartPing(bool value) =>
      store.setSetting(timetableStartPingKey, value);

  Future<void> setPausedUntil(int? day) =>
      store.setSetting(timetablePausedUntilKey, day);

  Future<List<TimetableTerm>> terms() async => (await store.db.query(
    'timetable_terms',
    orderBy: 'created DESC',
  )).map(TimetableTerm.new).toList();

  /// The active term, or the newest one when none is flagged active.
  Future<TimetableTerm?> activeTerm() async {
    final active = await store.db.query(
      'timetable_terms',
      where: 'active=1',
      orderBy: 'created DESC',
      limit: 1,
    );
    if (active.isNotEmpty) return TimetableTerm(active.first);
    final newest = await store.db.query(
      'timetable_terms',
      orderBy: 'created DESC',
      limit: 1,
    );
    return newest.isEmpty ? null : TimetableTerm(newest.first);
  }

  /// Returns the current active term ID, or seamlessly initializes an ongoing
  /// default schedule container if no term exists yet.
  Future<String> ensureActiveTerm({String defaultName = 'My Schedule'}) async {
    final current = await activeTerm();
    if (current != null) return current.id;
    return await saveTerm(
      name: defaultName,
      startDay: null,
      endDay: null,
      active: true,
    );
  }

  Future<TimetableTerm?> _term(String id) async {
    final rows = await store.db.query(
      'timetable_terms',
      where: 'id=?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : TimetableTerm(rows.first);
  }

  Future<List<TimetableClass>> classes({String? termId}) async {
    final rows = termId == null
        ? await store.db.query(
            'timetable_classes',
            orderBy: 'day,startMin,title COLLATE NOCASE',
          )
        : await store.db.query(
            'timetable_classes',
            where: 'termId=?',
            whereArgs: [termId],
            orderBy: 'day,startMin,title COLLATE NOCASE',
          );
    return rows.map(TimetableClass.new).toList();
  }

  Future<List<TimetableOverride>> overrides() async => (await store.db.query(
    'timetable_overrides',
  )).map(TimetableOverride.new).toList();

  Future<List<TimetableBreak>> breaks({String? termId}) async {
    final rows = termId == null
        ? await store.db.query('timetable_breaks')
        : await store.db.query(
            'timetable_breaks',
            where: 'termId=?',
            whereArgs: [termId],
          );
    return rows.map(TimetableBreak.new).toList();
  }

  /// Expands the active (or given) term into dated occurrences for
  /// [fromDay]..[toDay].
  Future<List<TimetableOccurrence>> occurrences({
    required int fromDay,
    required int toDay,
    String? termId,
  }) async {
    final term = termId == null ? await activeTerm() : await _term(termId);
    if (term == null) return const [];
    return timetableOccurrences(
      term: term,
      classes: await classes(termId: term.id),
      breaks: await breaks(termId: term.id),
      overrides: await overrides(),
      fromDay: fromDay,
      toDay: toDay,
    );
  }

  /// Compact reminder list for the native scheduler. Studli computes the dates
  /// here, so the background side only has to place alarms — it never repeats
  /// the week/parity/override logic. Times are absolute epoch milliseconds.
  ///
  /// The wall-clock fields ([day] and [startMin]) travel with every entry so
  /// the native side can re-resolve the same local time after a timezone or
  /// clock change, without waiting for the app to run again (TR1).
  Future<List<Map<String, Object?>>> reminderPayload({
    int days = 32,
    int limit = 250,
    DateTime? now,
  }) async {
    if (!remindersEnabled) return const [];
    final clock = now ?? DateTime.now();
    final today = epochDayOf(clock);
    final occurrencesToday = await occurrences(
      fromDay: today,
      toDay: today + days,
    );
    final lead = leadMinutes;
    final payload = <Map<String, Object?>>[];
    for (final occurrence in occurrencesToday) {
      if (occurrence.cancelled || pausedOn(occurrence.day)) continue;
      final start = timetableLocalTime(occurrence.day, occurrence.startMin);
      final at = start.subtract(Duration(minutes: lead));
      final end = timetableLocalTime(occurrence.day, occurrence.endMin);
      // Keep live occurrences in the plan: native start-time snoozes still
      // belong to them after the original lead alarm has fired.
      if (!end.isAfter(clock)) continue;
      payload.add({
        'id': '${occurrence.entry.id}#${occurrence.day}',
        'at': at.millisecondsSinceEpoch,
        'start': start.millisecondsSinceEpoch,
        'end': end.millisecondsSinceEpoch,
        'day': occurrence.day,
        'startMin': occurrence.startMin,
        'endMin': occurrence.endMin,
        'title': occurrence.entry.title,
        'room': occurrence.room,
        'lead': lead,
      });
      if (payload.length >= limit) break;
    }
    return payload;
  }

  Future<String> saveTerm({
    String? id,
    required String name,
    int? startDay,
    int? endDay,
    bool active = true,
  }) => store.lock.synchronized(() async {
    name = requiredText(name, 'Term name', 60);
    _checkRange(startDay, endDay);
    final termId = id ?? uuid.v4();
    await store.db.transaction((tx) async {
      if (active) await tx.update('timetable_terms', {'active': 0});
      if (id == null) {
        await tx.insert('timetable_terms', {
          'id': termId,
          'name': name,
          'startDay': startDay,
          'endDay': endDay,
          'active': active ? 1 : 0,
          'created': DateTime.now().millisecondsSinceEpoch,
        });
      } else {
        final count = await tx.update(
          'timetable_terms',
          {
            'name': name,
            'startDay': startDay,
            'endDay': endDay,
            'active': active ? 1 : 0,
          },
          where: 'id=?',
          whereArgs: [id],
        );
        if (count == 0) {
          throw const FormatException('That term no longer exists.');
        }
      }
    });
    store.changed(domain: StoreChangeDomain.timetable);
    return termId;
  });

  Future<void> setActiveTerm(String id) => store.lock.synchronized(() async {
    await store.db.transaction((tx) async {
      await tx.update('timetable_terms', {'active': 0});
      final count = await tx.update(
        'timetable_terms',
        {'active': 1},
        where: 'id=?',
        whereArgs: [id],
      );
      if (count == 0) {
        throw const FormatException('That term no longer exists.');
      }
    });
    store.changed(domain: StoreChangeDomain.timetable);
  });

  Future<void> deleteTerm(String id) => store.lock.synchronized(() async {
    if ((await store.db.query(
      'timetable_terms',
      where: 'active=1',
    )).any((row) => row['id'] == id)) {
      await store.db.update('timetable_terms', {'active': 0});
    }
    await store.db.delete('timetable_terms', where: 'id=?', whereArgs: [id]);
    store.changed(domain: StoreChangeDomain.timetable);
  });

  Future<String> saveClass({
    String? id,
    required String termId,
    String? subjectId,
    required String title,
    String room = '',
    String teacher = '',
    required int day,
    required int startMin,
    required int endMin,
    String kind = 'lecture',
    String weeks = 'all',
  }) => store.lock.synchronized(() async {
    title = requiredText(title, 'Class name', 80);
    room = limited(room.trim(), 40);
    teacher = limited(teacher.trim(), 60);
    _validateClass(
      day: day,
      startMin: startMin,
      endMin: endMin,
      title: title,
      kind: kind,
      weeks: weeks,
    );
    final classId = id ?? uuid.v4();
    await store.db.transaction((tx) async {
      if ((await tx.query(
        'timetable_terms',
        where: 'id=?',
        whereArgs: [termId],
      )).isEmpty) {
        throw const FormatException('Choose an existing term before saving.');
      }
      if (subjectId != null) await store.checkSubject(tx, subjectId);
      final data = <String, Object?>{
        'id': classId,
        'termId': termId,
        'subjectId': subjectId,
        'title': title,
        'room': room,
        'teacher': teacher,
        'day': day,
        'startMin': startMin,
        'endMin': endMin,
        'kind': kind,
        'weeks': weeks,
      };
      if (id == null) {
        final sort = Sqflite.firstIntValue(
          await tx.rawQuery(
            'SELECT COALESCE(MAX(sort),-1)+1 FROM timetable_classes WHERE termId=?',
            [termId],
          ),
        )!;
        await tx.insert('timetable_classes', {...data, 'sort': sort});
      } else {
        final count = await tx.update(
          'timetable_classes',
          data,
          where: 'id=?',
          whereArgs: [id],
        );
        if (count == 0) {
          throw const FormatException('That class no longer exists.');
        }
      }
    });
    store.changed(domain: StoreChangeDomain.timetable);
    return classId;
  });

  /// Validates the complete immutable draft before one atomic multi-day commit.
  Future<List<String>> saveClassBatch({
    required String termId,
    required List<TimetableDraftRow> rows,
  }) => store.lock.synchronized(() async {
    if (rows.isEmpty ||
        rows.length > 7 ||
        rows.map((r) => r.day).toSet().length != rows.length) {
      throw const FormatException('Choose distinct weekdays for this class.');
    }
    for (final row in rows) {
      _validateClass(
        day: row.day,
        startMin: row.startMin,
        endMin: row.endMin,
        title: row.title,
        kind: row.kind,
        weeks: row.weeks,
      );
      requiredText(row.title, 'Class name', 80);
    }
    final ids = <String>[];
    await store.db.transaction((tx) async {
      if ((await tx.query(
        'timetable_terms',
        where: 'id=?',
        whereArgs: [termId],
      )).isEmpty) {
        throw const FormatException('That term no longer exists.');
      }
      var sort = Sqflite.firstIntValue(
        await tx.rawQuery(
          'SELECT COALESCE(MAX(sort),-1)+1 FROM timetable_classes WHERE termId=?',
          [termId],
        ),
      )!;
      for (final row in rows) {
        final id = uuid.v4();
        await tx.insert('timetable_classes', {
          'id': id,
          'termId': termId,
          'subjectId': null,
          'title': row.title.trim(),
          'room': limited(row.room.trim(), 40),
          'teacher': limited(row.teacher.trim(), 60),
          'day': row.day,
          'startMin': row.startMin,
          'endMin': row.endMin,
          'kind': row.kind,
          'weeks': row.weeks,
          'sort': sort++,
        });
        ids.add(id);
      }
    });
    store.changed(domain: StoreChangeDomain.timetable);
    return ids;
  });

  Future<void> deleteClass(String id) => store.lock.synchronized(() async {
    await store.db.delete('timetable_classes', where: 'id=?', whereArgs: [id]);
    store.changed(domain: StoreChangeDomain.timetable);
  });

  Future<void> setOverride({
    required String classId,
    required int epochDay,
    required String action,
    String? room,
    int? startMin,
    int? endMin,
  }) => store.lock.synchronized(() async {
    if (action != 'cancel' && action != 'move') {
      throw const FormatException('Choose cancel or move.');
    }
    final date = epochDay;
    if (date < -25567 || date > 2932896) {
      throw const FormatException('Choose a supported calendar date.');
    }
    if (action == 'move') {
      if (startMin == null || endMin == null) {
        throw const FormatException('Choose the new start and end time.');
      }
      _checkTimes(startMin, endMin);
    }
    if ((await store.db.query(
      'timetable_classes',
      where: 'id=?',
      whereArgs: [classId],
    )).isEmpty) {
      throw const FormatException('That class no longer exists.');
    }
    final classRows = await store.db.query(
      'timetable_classes',
      where: 'id=?',
      whereArgs: [classId],
    );
    final entry = TimetableClass(classRows.single);
    final term = await _term(entry.termId);
    final actual = term == null
        ? <TimetableOccurrence>[]
        : timetableOccurrences(
            term: term,
            classes: [entry],
            breaks: await breaks(termId: entry.termId),
            overrides: const [],
            fromDay: date,
            toDay: date,
          );
    if (actual.isEmpty) {
      throw const FormatException('That class does not occur on this date.');
    }
    await store.db.insert('timetable_overrides', {
      'id': uuid.v4(),
      'classId': classId,
      'day': date,
      'action': action,
      'room': room,
      'startMin': startMin,
      'endMin': endMin,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    store.changed(domain: StoreChangeDomain.timetable);
  });

  Future<void> clearOverride({required String classId, required int day}) =>
      store.lock.synchronized(() async {
        await store.db.delete(
          'timetable_overrides',
          where: 'classId=? AND day=?',
          whereArgs: [classId, day],
        );
        store.changed(domain: StoreChangeDomain.timetable);
      });

  Future<String> addBreak({
    required String termId,
    required int fromDay,
    required int toDay,
    String label = '',
  }) => store.lock.synchronized(() async {
    if (toDay < fromDay) {
      throw const FormatException('The break cannot end before it starts.');
    }
    if ((await store.db.query(
      'timetable_terms',
      where: 'id=?',
      whereArgs: [termId],
    )).isEmpty) {
      throw const FormatException('Choose an existing term.');
    }
    final id = uuid.v4();
    await store.db.insert('timetable_breaks', {
      'id': id,
      'termId': termId,
      'fromDay': fromDay,
      'toDay': toDay,
      'label': limited(label.trim(), 60),
    });
    store.changed(domain: StoreChangeDomain.timetable);
    return id;
  });

  Future<void> removeBreak(String id) => store.lock.synchronized(() async {
    await store.db.delete('timetable_breaks', where: 'id=?', whereArgs: [id]);
    store.changed(domain: StoreChangeDomain.timetable);
  });

  /// Imports parsed rows as the classes of [termName], replacing any existing
  /// classes for that term. Missing subjects are created in the library.
  Future<TimetableImportSummary> importClasses({
    required String termName,
    int? startDay,
    int? endDay,
    required List<TimetableDraftRow> rows,
    bool createSubjects = true,
  }) => store.lock.synchronized(() async {
    final name = requiredText(termName, 'Term name', 60);
    if (rows.isEmpty) {
      throw const FormatException('There are no classes to import.');
    }
    if (rows.length > timetableMaxClasses) {
      throw const FormatException(
        'A timetable can hold up to $timetableMaxClasses classes.',
      );
    }
    _checkRange(startDay, endDay);
    for (final row in rows) {
      _validateClass(
        day: row.day,
        startMin: row.startMin,
        endMin: row.endMin,
        title: row.title,
        kind: row.kind,
        weeks: row.weeks,
      );
    }
    var subjectsCreated = 0;
    var resolvedId = uuid.v4();
    await store.db.transaction((tx) async {
      final existing = await tx.query(
        'timetable_terms',
        where: 'name=?',
        whereArgs: [name],
        limit: 1,
      );
      await tx.update('timetable_terms', {'active': 0});
      if (existing.isEmpty) {
        await tx.insert('timetable_terms', {
          'id': resolvedId,
          'name': name,
          'startDay': startDay,
          'endDay': endDay,
          'active': 1,
          'created': DateTime.now().millisecondsSinceEpoch,
        });
      } else {
        resolvedId = existing.first['id'] as String;
        await tx.update(
          'timetable_terms',
          {'startDay': startDay, 'endDay': endDay, 'active': 1},
          where: 'id=?',
          whereArgs: [resolvedId],
        );
      }
      await tx.delete(
        'timetable_classes',
        where: 'termId=?',
        whereArgs: [resolvedId],
      );
      var sort = 0;
      for (final row in rows) {
        final (subjectId, created) = await _resolveSubject(
          tx,
          row.title,
          create: createSubjects,
        );
        if (created) subjectsCreated++;
        await tx.insert('timetable_classes', {
          'id': uuid.v4(),
          'termId': resolvedId,
          'subjectId': subjectId,
          'title': row.title,
          'room': row.room,
          'teacher': row.teacher,
          'day': row.day,
          'startMin': row.startMin,
          'endMin': row.endMin,
          'kind': row.kind,
          'weeks': row.weeks,
          'sort': sort++,
        });
      }
    });
    store.changed(domain: StoreChangeDomain.timetable);
    return TimetableImportSummary(
      termId: resolvedId,
      classes: rows.length,
      subjectsCreated: subjectsCreated,
    );
  });

  Future<void> clearTimetable() => store.lock.synchronized(() async {
    await store.db.transaction((tx) async {
      await tx.delete('timetable_overrides');
      await tx.delete('timetable_breaks');
      await tx.delete('timetable_classes');
      await tx.delete('timetable_terms');
    });
    store.changed(domain: StoreChangeDomain.timetable);
  });

  /// Finds a subject by normalized title (empty semester) or creates one.
  Future<(String?, bool)> _resolveSubject(
    DatabaseExecutor tx,
    String title, {
    required bool create,
  }) async {
    final normalized = normalize(title);
    final found = await tx.query(
      'subjects',
      where: 'normalized=? AND semester=?',
      whereArgs: [normalized, ''],
      limit: 1,
    );
    if (found.isNotEmpty) return (found.first['id'] as String, false);
    if (!create) return (null, false);
    final id = uuid.v4();
    final sort = Sqflite.firstIntValue(
      await tx.rawQuery('SELECT COALESCE(MAX(sort),-1)+1 FROM subjects'),
    )!;
    await tx.insert('subjects', {
      'id': id,
      'name': title,
      'semester': '',
      'normalized': normalized,
      'sort': sort,
      'cover': 'paper',
    });
    return (id, true);
  }
}

void _checkTimes(int startMin, int endMin) {
  if (startMin < 0 || endMin > 1440 || startMin >= endMin) {
    throw const FormatException('The end time must be after the start time.');
  }
}

void _checkRange(int? startDay, int? endDay) {
  if (startDay != null && endDay != null && endDay < startDay) {
    throw const FormatException('The term cannot end before it starts.');
  }
}

void _validateClass({
  required int day,
  required int startMin,
  required int endMin,
  required String title,
  required String kind,
  required String weeks,
}) {
  if (day < 1 || day > 7) {
    throw const FormatException('Choose a day between Monday and Sunday.');
  }
  _checkTimes(startMin, endMin);
  if (title.trim().isEmpty) {
    throw const FormatException('Class name is required.');
  }
  if (!timetableKinds.contains(kind)) {
    throw const FormatException('Choose a valid class type.');
  }
  if (!timetableWeeks.contains(weeks)) {
    throw const FormatException('Choose all, odd or even weeks.');
  }
}
