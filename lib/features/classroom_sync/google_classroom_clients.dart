import 'dart:io';

import 'package:extension_google_sign_in_as_googleapis_auth/extension_google_sign_in_as_googleapis_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/classroom/v1.dart' as classroom;
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:googleapis_auth/googleapis_auth.dart';
import 'package:http/http.dart' as http;

import 'classroom_config.dart';
import 'classroom_models.dart';
import 'sync_engine.dart';

/// The Google account side of a Classroom connection.
///
/// Kept as an interface so the controller's failure handling can be tested
/// without reaching Google (CS2).
abstract interface class ClassroomSession {
  Future<AuthClient> connect();
  Future<AuthClient?> silentClient();
  Future<void> disconnect();
}

class GoogleClassroomSession implements ClassroomSession {
  static bool _initialized = false;
  final GoogleSignIn signIn;
  GoogleClassroomSession({GoogleSignIn? signIn})
    : signIn = signIn ?? GoogleSignIn.instance;

  Future<void> initialize() async {
    if (_initialized) return;
    if (ClassroomConfig.serverClientId.isEmpty) {
      throw const FormatException(
        'Google Classroom is not configured. Please check your Google Cloud setup.',
      );
    }
    await signIn.initialize(serverClientId: ClassroomConfig.serverClientId);
    _initialized = true;
  }

  @override
  Future<AuthClient> connect() async {
    await initialize();
    final account = await signIn.authenticate(
      scopeHint: ClassroomConfig.scopes,
    );
    final authorization =
        await account.authorizationClient.authorizationForScopes(
          ClassroomConfig.scopes,
        ) ??
        await account.authorizationClient.authorizeScopes(
          ClassroomConfig.scopes,
        );
    return authorization.authClient(scopes: ClassroomConfig.scopes);
  }

  @override
  Future<AuthClient?> silentClient() async {
    await initialize();
    final attempt = signIn.attemptLightweightAuthentication();
    if (attempt == null) return null;
    final account = await attempt;
    if (account == null) return null;
    final authorization = await account.authorizationClient
        .authorizationForScopes(ClassroomConfig.scopes);
    return authorization?.authClient(scopes: ClassroomConfig.scopes);
  }

  @override
  Future<void> disconnect() async {
    if (!_initialized && ClassroomConfig.serverClientId.isNotEmpty) {
      await initialize();
    }
    if (_initialized) await signIn.disconnect();
  }
}

class GoogleClassroomGateway implements ClassroomGateway {
  final classroom.ClassroomApi api;
  const GoogleClassroomGateway(this.api);

  @override
  Future<List<ClassroomCourse>> listActiveStudentCourses() async {
    final result = <ClassroomCourse>[];
    String? token;
    do {
      final page = await _request(
        () => api.courses.list(
          studentId: 'me',
          courseStates: const ['ACTIVE', 'ARCHIVED'],
          pageSize: 100,
          pageToken: token,
          $fields: 'courses(id,name,section,courseState),nextPageToken',
        ),
      );
      final rawCourses =
          (page.courses ?? const []).where((course) => course.id != null);
      final fetched = await Future.wait(
        rawCourses.map((course) async {
          String teacherName = '';
          try {
            final teacherRes = await api.courses.teachers.list(
              course.id!,
              pageSize: 1,
              $fields: 'teachers(profile(name(fullName)))',
            );
            final teachers = teacherRes.teachers;
            if (teachers != null && teachers.isNotEmpty) {
              teacherName =
                  teachers.first.profile?.name?.fullName?.trim() ?? '';
            }
          } catch (_) {}
          return ClassroomCourse(
            id: course.id!,
            name: (course.name ?? 'Untitled course').trim(),
            section: (course.section ?? '').trim(),
            teacherName: teacherName,
            courseState: (course.courseState ?? 'ACTIVE').trim().toUpperCase(),
          );
        }),
      );
      result.addAll(fetched);
      token = page.nextPageToken;
    } while (token != null && token.isNotEmpty);
    return result;
  }

  @override
  Future<List<RemoteAttachment>> listAttachments(String courseId) async {
    final result = <RemoteAttachment>[];
    String? token;
    do {
      final page = await _request(
        () => api.courses.courseWorkMaterials.list(
          courseId,
          courseWorkMaterialStates: const ['PUBLISHED'],
          pageSize: 100,
          pageToken: token,
          $fields:
              'courseWorkMaterial(id,title,updateTime,materials(driveFile(driveFile(id,title)))),nextPageToken',
        ),
      );
      for (final post in page.courseWorkMaterial ?? const []) {
        result.addAll(
          _attachments(
            courseId,
            post.id,
            post.title,
            post.updateTime,
            'Material',
            post.materials,
          ),
        );
      }
      token = page.nextPageToken;
    } while (token != null && token.isNotEmpty);

    token = null;
    do {
      final page = await _request(
        () => api.courses.courseWork.list(
          courseId,
          courseWorkStates: const ['PUBLISHED'],
          pageSize: 100,
          pageToken: token,
          $fields:
              'courseWork(id,title,updateTime,materials(driveFile(driveFile(id,title)))),nextPageToken',
        ),
      );
      for (final post in page.courseWork ?? const []) {
        result.addAll(
          _attachments(
            courseId,
            post.id,
            post.title,
            post.updateTime,
            'Classwork',
            post.materials,
          ),
        );
      }
      token = page.nextPageToken;
    } while (token != null && token.isNotEmpty);

    token = null;
    do {
      final page = await _request(
        () => api.courses.announcements.list(
          courseId,
          announcementStates: const ['PUBLISHED'],
          pageSize: 100,
          pageToken: token,
          $fields:
              'announcements(id,updateTime,materials(driveFile(driveFile(id,title)))),nextPageToken',
        ),
      );
      for (final post in page.announcements ?? const []) {
        result.addAll(
          _attachments(
            courseId,
            post.id,
            null,
            post.updateTime,
            'Announcement',
            post.materials,
          ),
        );
      }
      token = page.nextPageToken;
    } while (token != null && token.isNotEmpty);
    return result;
  }

  Iterable<RemoteAttachment> _attachments(
    String courseId,
    String? postId,
    String? postTitle,
    String? updateTime,
    String kind,
    List<classroom.Material>? materials,
  ) sync* {
    if (postId == null) return;
    for (final material in materials ?? const <classroom.Material>[]) {
      final file = material.driveFile?.driveFile;
      if (file?.id == null) continue;
      yield RemoteAttachment(
        remoteFileId: file!.id!,
        courseId: courseId,
        sourceItemId: postId,
        sourceKind: kind,
        title: (file.title ?? postTitle ?? 'Classroom file').trim(),
        mimeType: 'application/octet-stream',
        modifiedTime: DateTime.tryParse(updateTime ?? ''),
      );
    }
  }
}

class GoogleDriveGateway implements DriveGateway {
  final AuthClient client;
  final drive.DriveApi api;
  GoogleDriveGateway(this.client) : api = drive.DriveApi(client);

  @override
  Future<RemoteAttachment> hydrate(RemoteAttachment attachment) async {
    final metadata = await _request(
      () async =>
          await api.files.get(
                attachment.remoteFileId,
                supportsAllDrives: true,
                $fields:
                    'id,name,mimeType,size,md5Checksum,modifiedTime,capabilities(canDownload)',
              )
              as drive.File,
    );
    return RemoteAttachment(
      remoteFileId: attachment.remoteFileId,
      courseId: attachment.courseId,
      sourceItemId: attachment.sourceItemId,
      sourceKind: attachment.sourceKind,
      title: (metadata.name ?? attachment.title).trim(),
      mimeType: metadata.mimeType ?? 'application/octet-stream',
      modifiedTime: metadata.modifiedTime ?? attachment.modifiedTime,
      md5Checksum: metadata.md5Checksum,
      size: int.tryParse(metadata.size ?? ''),
      downloadable: metadata.capabilities?.canDownload != false,
    );
  }

  @override
  Future<void> download(
    RemoteAttachment attachment,
    String destinationPath,
  ) async {
    final uri = attachment.isGoogleDocument
        ? Uri.https(
            'www.googleapis.com',
            '/drive/v3/files/${Uri.encodeComponent(attachment.remoteFileId)}/export',
            {'mimeType': 'application/pdf'},
          )
        : Uri.https(
            'www.googleapis.com',
            '/drive/v3/files/${Uri.encodeComponent(attachment.remoteFileId)}',
            {'alt': 'media', 'supportsAllDrives': 'true'},
          );
    final response = await _request(
      () => client.send(http.Request('GET', uri)),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = await response.stream.bytesToString();
      throw SyncHttpFailure(message, statusCode: response.statusCode);
    }
    final output = File(destinationPath);
    final sink = output.openWrite();
    try {
      await sink.addStream(response.stream);
      await sink.flush();
    } finally {
      await sink.close();
    }
  }
}

Future<T> _request<T>(Future<T> Function() action) async {
  try {
    return await action();
  } catch (error) {
    final message = error.toString();
    final status = int.tryParse(
      RegExp(
            r'(?:status|code)[:= ]+(\d{3})',
            caseSensitive: false,
          ).firstMatch(message)?.group(1) ??
          '',
    );
    throw SyncHttpFailure(message, statusCode: status);
  }
}
