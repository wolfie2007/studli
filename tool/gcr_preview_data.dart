// Isolated QA fixtures. Never imported by lib/ or the production entry point.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:googleapis_auth/googleapis_auth.dart';
import 'package:http/http.dart' as http;
import 'package:study_library/core/library_store.dart';
import 'package:study_library/core/models.dart';
import 'package:study_library/features/classroom_sync/classroom_controller.dart';
import 'package:study_library/features/classroom_sync/classroom_models.dart';
import 'package:study_library/features/classroom_sync/google_classroom_clients.dart';
import 'package:study_library/features/classroom_sync/sync_engine.dart';
import 'package:study_library/features/classroom_sync/sync_repository.dart';
import 'package:study_library/features/classroom_sync/sync_service.dart';

const demoCourses = [
  ClassroomCourse(
    id: 'biology',
    name: 'Biology',
    section: 'Section A · Fall 2026',
    teacherName: 'Dr. Sara Ahmed',
  ),
  ClassroomCourse(
    id: 'statistics',
    name: 'Statistics',
    section: 'Section B · Fall 2026',
    teacherName: 'Prof. Ali Hassan',
  ),
  ClassroomCourse(
    id: 'research',
    name: 'Research Methods and Scientific Writing',
    section: 'Section A',
    teacherName: 'Dr. Farah Khan',
  ),
  ClassroomCourse(
    id: 'archived',
    name: 'Chemistry',
    section: 'Spring 2026',
    teacherName: 'Dr. Sara Ahmed',
    courseState: 'ARCHIVED',
  ),
];

List<int> demoPdf(String text) {
  final clean = text
      .replaceAll(RegExp(r'[()\\]'), '')
      .replaceAll(RegExp(r'[^\x20-\x7e]'), '-');
  final content = 'BT /F1 20 Tf 50 740 Td ($clean) Tj ET';
  final objects = [
    '<< /Type /Catalog /Pages 2 0 R >>',
    '<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
    '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Resources << /Font << /F1 4 0 R >> >> /Contents 5 0 R >>',
    '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',
    '<< /Length ${content.length} >>\nstream\n$content\nendstream',
  ];
  var pdf = '%PDF-1.4\n';
  final offsets = <int>[0];
  for (var i = 0; i < objects.length; i++) {
    offsets.add(pdf.length);
    pdf += '${i + 1} 0 obj\n${objects[i]}\nendobj\n';
  }
  final xref = pdf.length;
  pdf += 'xref\n0 ${objects.length + 1}\n0000000000 65535 f \n';
  for (final offset in offsets.skip(1)) {
    pdf += '${offset.toString().padLeft(10, '0')} 00000 n \n';
  }
  pdf +=
      'trailer\n<< /Size ${objects.length + 1} /Root 1 0 R >>\nstartxref\n$xref\n%%EOF\n';
  return utf8.encode(pdf);
}

class DemoClassroom implements ClassroomGateway {
  final Duration delay;
  DemoClassroom({this.delay = const Duration(milliseconds: 180)});
  @override
  Future<List<ClassroomCourse>> listActiveStudentCourses() async => demoCourses;
  @override
  Future<List<RemoteAttachment>> listAttachments(String courseId) async {
    if (delay != Duration.zero) await Future<void>.delayed(delay);
    RemoteAttachment item(
      String id,
      String title, {
      String mime = 'application/pdf',
      String kind = 'drive',
      String post = 'week5',
      String? body,
    }) => RemoteAttachment(
      remoteFileId: id,
      courseId: courseId,
      sourceItemId: post,
      sourceKind: 'Material',
      title: title,
      mimeType: mime,
      kind: kind,
      postTitle: 'Week 5 · Lecture and reading',
      postBody:
          body ??
          'Read the lecture before our next class. Bring your questions to the discussion.',
      modifiedTime: DateTime.utc(2026, 10, 22),
      published: DateTime.utc(2026, 10, 20).millisecondsSinceEpoch,
      url: 'https://classroom.google.com/',
      postUrl: 'https://classroom.google.com/',
    );
    return [
      item('$courseId-lecture', 'Week 5 · Lecture notes.pdf'),
      item(
        '$courseId-slides',
        'Cell structure · Slides',
        mime: 'application/vnd.google-apps.presentation',
      ),
      item(
        '$courseId-reading',
        'Recommended reading',
        kind: 'link',
        mime: 'text/link',
      ),
      item(
        '$courseId-office',
        'Lab preparation.docx',
        mime:
            'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      ),
      item('$courseId-permission', 'Restricted laboratory guide.pdf'),
      item(
        '$courseId-announcement',
        'Class discussion moved to Room 204',
        kind: 'post',
        mime: 'text/post',
        post: 'announcement',
        body:
            'Our next discussion will take place in Room 204. The lecture time stays the same.',
      ),
    ];
  }
}

class DemoDrive implements DriveGateway {
  final Duration delay;
  DemoDrive({this.delay = const Duration(milliseconds: 300)});
  @override
  Future<RemoteAttachment> hydrate(RemoteAttachment item) async => item;
  @override
  Future<void> download(RemoteAttachment item, String destinationPath) async {
    if (delay != Duration.zero) await Future<void>.delayed(delay);
    if (item.remoteFileId.endsWith('permission')) {
      throw const SyncHttpFailure('Permission denied', statusCode: 403);
    }
    await File(destinationPath).writeAsBytes(demoPdf(item.title));
  }
}

class _DemoTransport extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async =>
      throw StateError('QA fixture never calls Google');
}

class DemoSession
    implements
        ClassroomSession,
        RenewingClassroomSession,
        IdentifiedClassroomSession {
  @override
  String get accountId => 'demo';
  @override
  String get accountEmail => 'student@university.example';
  @override
  Future<AuthClient> connect() async => _client();
  @override
  Future<AuthClient?> silentClient() async => _client();
  AuthClient _client() => authenticatedClient(
    _DemoTransport(),
    AccessCredentials(
      AccessToken(
        'Bearer',
        'qa-only',
        DateTime.now().toUtc().add(const Duration(hours: 1)),
      ),
      null,
      [],
    ),
    closeUnderlyingClient: true,
  );
  @override
  Future<void> invalidateAuthorization() async {}
  @override
  Future<void> disconnect() async {}
}

ClassroomSyncController demoController(
  LibraryStore store, {
  bool immediate = false,
}) => ClassroomSyncController(
  store,
  session: DemoSession(),
  serviceFactory: (store, _) => ClassroomSyncService(
    store: store,
    classroom: DemoClassroom(
      delay: immediate ? Duration.zero : const Duration(milliseconds: 180),
    ),
    drive: DemoDrive(
      delay: immediate ? Duration.zero : const Duration(milliseconds: 300),
    ),
  ),
);

Future<void> seedClassroomDemo(LibraryStore store) async {
  if (store.settings['gcrPreviewSeeded'] == true) return;
  await store.setSettings({
    'classroomConnected': true,
    'classroomAccountId': 'demo',
    'classroomAccountEmail': 'student@university.example',
    'gcrPreviewSeeded': true,
  });
  final repo = ClassroomSyncRepository(store);
  await repo.rememberCourses(demoCourses);
  for (final course in demoCourses.take(2)) {
    final subject = await store.saveSubject(course.name);
    await repo.setCourseEnabled(course, enabled: true, subjectId: subject);
    await repo.confirmFirstSync(course.id);
    final inventory = await DemoClassroom().listAttachments(course.id);
    await repo.rememberInventory(course.id, inventory);
    await repo.savePlan(
      course.id,
      SyncPlan(unsupported: inventory.where((i) => !i.supported).toList()),
    );
    final pdf = File('${store.root.path}/${course.id}.pdf');
    await pdf.writeAsBytes(demoPdf('${course.name} - earlier lecture'));
    final local = await store.importFile(
      IncomingFile(
        path: pdf.path,
        name: 'Lecture.pdf',
        size: await pdf.length(),
        type: 'pdf',
      ),
      subjectId: subject,
      title: 'Earlier lecture',
    );
    await pdf.delete();
    final latest = inventory.first;
    await repo.setItemStatus(
      latest.withMetadata(
        title: latest.title,
        mimeType: latest.mimeType,
        modifiedTime: DateTime.utc(2026, 10, 18),
      ),
      RemoteItemStatus.done,
      localDocId: local,
    );
    await repo.rememberInventory(course.id, inventory);
    await repo.savePlan(course.id, SyncPlan(changedSnapshots: [latest]));
    await repo.setItemStatus(
      inventory[4],
      RemoteItemStatus.failed,
      error: 'The connection was interrupted. Try saving this file again.',
    );
    await repo.setCourseState(course.id, 'partialFailure');
  }
}
