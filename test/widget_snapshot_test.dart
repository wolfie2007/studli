import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_library/core/models.dart';
import 'package:study_library/features/exams/exam_models.dart';
import 'package:study_library/features/timetable/timetable_models.dart';
import 'package:study_library/services/widget_snapshot_builder.dart';

void main() {
  group('WidgetSnapshotBuilder', () {
    test('handles empty data gracefully', () {
      final snapshot = buildWidgetSnapshotData(
        exams: [],
        classes: [],
        recentMaterials: [],
        subjectNames: {},
        subjectCovers: {},
        favoriteSubjects: [],
      );

      expect(snapshot['v'], 1);
      expect(snapshot['locale'], 'en');
      expect(snapshot['labels'], isNotEmpty);
      expect(snapshot['exams'], isEmpty);
      expect(snapshot['classes'], isEmpty);
      expect(snapshot['classExceptions'], isEmpty);
      expect(snapshot['recent'], isEmpty);
      expect(snapshot['favorites'], isEmpty);
    });

    test('caps exams at 8 and sorts by date then time', () {
      final exams = List.generate(
        15,
        (i) => Exam(
          id: 'e$i',
          subject: 'Subject $i',
          date: '2026-11-${(20 - i).toString().padLeft(2, '0')}',
          time: i.isEven ? '10:00' : '09:00',
        ),
      );

      final snapshot = buildWidgetSnapshotData(
        exams: exams,
        classes: [],
        recentMaterials: [],
        subjectNames: {},
        subjectCovers: {},
        favoriteSubjects: [],
      );

      final resultExams = snapshot['exams'] as List;
      expect(resultExams.length, 8);
      // Verify ordering
      for (int i = 0; i < resultExams.length - 1; i++) {
        final a = resultExams[i] as Map;
        final b = resultExams[i + 1] as Map;
        final dateCmp = (a['date'] as String).compareTo(b['date'] as String);
        if (dateCmp == 0) {
          expect((a['time'] as String).compareTo(b['time'] as String), lessThanOrEqualTo(0));
        } else {
          expect(dateCmp, lessThan(0));
        }
      }
    });

    test('caps classes at 60 and formats times', () {
      final classes = List.generate(
        80,
        (i) => TimetableClass({
          'id': 'c$i',
          'termId': 't1',
          'subjectId': 's1',
          'title': 'Class $i',
          'room': 'Room 101',
          'day': (i % 7) + 1,
          'startMin': 600 + (i % 60),
          'endMin': 690 + (i % 60),
        }),
      );

      final snapshot = buildWidgetSnapshotData(
        exams: [],
        classes: classes,
        recentMaterials: [],
        subjectNames: {'s1': 'Computer Science'},
        subjectCovers: {'s1': 'orange'},
        favoriteSubjects: [],
      );

      final resultClasses = snapshot['classes'] as List;
      expect(resultClasses.length, 60);
      expect(resultClasses.first['subject'], 'Computer Science');
      expect(resultClasses.first['start'], '10:00');
    });

    test('caps recent materials at 3 and favorites at 4', () {
      final materials = List.generate(
        6,
        (i) => {
          'id': 'm$i',
          'fileId': 'f$i',
          'subjectId': 's$i',
          'title': 'Document $i',
          'page': 12,
          'total': 45,
        },
      );

      final subjects = List.generate(
        8,
        (i) => Subject({
          'id': 's$i',
          'name': 'Subject $i',
          'cover': i == 0 ? 'paper' : (i == 1 ? 'orange' : 'ink'),
          'sort': i,
        }),
      );

      final snapshot = buildWidgetSnapshotData(
        exams: [],
        classes: [],
        recentMaterials: materials,
        subjectNames: {for (var s in subjects) s.id: s.name},
        subjectCovers: {for (var s in subjects) s.id: s.cover},
        favoriteSubjects: subjects,
      );

      final recent = snapshot['recent'] as List;
      expect(recent.length, 3);
      expect(recent[0]['colorId'], 'white');
      expect(recent[1]['colorId'], 'orange');
      expect(recent[2]['colorId'], 'charcoal');

      final favorites = snapshot['favorites'] as List;
      expect(favorites.length, 4);
    });

    test('produces identical JSON output for identical data', () {
      final exam = Exam(id: 'e1', subject: 'Math', date: '2026-11-05');
      final snapshot1 = buildWidgetSnapshotData(
        exams: [exam],
        classes: [],
        recentMaterials: [],
        subjectNames: {},
        subjectCovers: {},
        favoriteSubjects: [],
      );
      final snapshot2 = buildWidgetSnapshotData(
        exams: [exam],
        classes: [],
        recentMaterials: [],
        subjectNames: {},
        subjectCovers: {},
        favoriteSubjects: [],
      );

      expect(jsonEncode(snapshot1), equals(jsonEncode(snapshot2)));
    });

    test('handles very long strings without crashing or formatting errors', () {
      final longTitle = 'A' * 500;
      final longRoom = 'B' * 200;
      final exam = Exam(
        id: 'e1',
        subject: longTitle,
        date: '2026-11-01',
        room: longRoom,
      );

      final snapshot = buildWidgetSnapshotData(
        exams: [exam],
        classes: [],
        recentMaterials: [],
        subjectNames: {},
        subjectCovers: {},
        favoriteSubjects: [],
      );

      expect((snapshot['exams'] as List).first['subject'], longTitle);
      expect((snapshot['exams'] as List).first['room'], longRoom);
    });
  });
}
