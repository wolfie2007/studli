import 'dart:async';
import 'dart:io';
import 'dart:convert';

import 'package:google_sign_in/google_sign_in.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart'
    as native;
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

abstract interface class RenewingClassroomSession {
  String? get accountId;
  Future<void> invalidateAuthorization();
}

abstract interface class IdentifiedClassroomSession {
  String? get accountEmail;
}

/// Native authorization owns token renewal; each operation obtains a new client.
/// The returned wrapper exclusively owns and closes its HTTP transport.
class GoogleClassroomSession
    implements
        ClassroomSession,
        RenewingClassroomSession,
        IdentifiedClassroomSession {
  static bool _initialized = false;
  final GoogleSignIn signIn;
  final http.Client Function() transportFactory;
  GoogleSignInAccount? _account;
  String? _accessToken;
  String? _boundId;
  String? _boundEmail;
  @override
  String? get accountId => _account?.id ?? _boundId;
  @override
  String? get accountEmail => _account?.email ?? _boundEmail;

  AuthClient _ownedClient(String token) {
    _accessToken = token;
    return authenticatedClient(
      transportFactory(),
      AccessCredentials(
        // Native authorization does not expose expiry or a refresh token.
        // This wrapper is operation-scoped, never a long-lived token cache.
        AccessToken(
          'Bearer',
          token,
          DateTime.now().toUtc().add(const Duration(hours: 1)),
        ),
        null,
        ClassroomConfig.scopes,
      ),
      closeUnderlyingClient: true,
    );
  }

  @override
  Future<void> invalidateAuthorization() async {
    final token = _accessToken;
    if (token != null) {
      await native.GoogleSignInPlatform.instance.clearAuthorizationToken(
        native.ClearAuthorizationTokenParams(accessToken: token),
      );
      _accessToken = null;
    }
  }

  GoogleClassroomSession({
    GoogleSignIn? signIn,
    String? accountId,
    String? accountEmail,
    this.transportFactory = http.Client.new,
  }) : signIn = signIn ?? GoogleSignIn.instance,
       _boundId = accountId,
       _boundEmail = accountEmail;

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
    try {
      final account = await signIn.authenticate(
        scopeHint: ClassroomConfig.scopes,
      );
      _account = account;
      _boundId = account.id;
      _boundEmail = account.email;
      final authorization =
          await account.authorizationClient.authorizationForScopes(
            ClassroomConfig.scopes,
          ) ??
          await account.authorizationClient.authorizeScopes(
            ClassroomConfig.scopes,
          );
      return _ownedClient(authorization.accessToken);
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled) {
        throw const SyncCanceled();
      }
      rethrow;
    }
  }

  @override
  Future<AuthClient?> silentClient() async {
    await initialize();
    // Authorization for an explicitly bound account works without an Activity.
    // Never invoke CredentialManager authentication from a headless worker.
    if (accountId == null || accountEmail == null) return null;
    final native.ClientAuthorizationTokenData? authorization;
    try {
      authorization = await native.GoogleSignInPlatform.instance
          .clientAuthorizationTokensForScopes(
            native.ClientAuthorizationTokensForScopesParameters(
              request: native.AuthorizationRequestDetails(
                scopes: ClassroomConfig.scopes,
                userId: accountId,
                email: accountEmail,
                promptIfUnauthorized: false,
              ),
            ),
          );
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.uiUnavailable ||
          error.code == GoogleSignInExceptionCode.userMismatch) {
        return null; // New scopes need explicit foreground consent.
      }
      rethrow;
    }
    if (authorization == null) return null;
    final client = _ownedClient(authorization.accessToken);
    try {
      final profile = await _request(
        () => classroom.ClassroomApi(
          client,
        ).userProfiles.get('me', $fields: 'id'),
      );
      if (profile.id != accountId) {
        throw const SyncUnavailable(
          'Reconnect Google Classroom to confirm this account.',
        );
      }
      return client;
    } catch (_) {
      client.close();
      rethrow;
    }
  }

  @override
  Future<void> disconnect() async {
    if (!_initialized && ClassroomConfig.serverClientId.isNotEmpty) {
      await initialize();
    }
    if (_initialized) {
      // Populate the plugin's revocation ownership after a fresh process too.
      if (accountEmail != null) {
        await native.GoogleSignInPlatform.instance
            .clientAuthorizationTokensForScopes(
              native.ClientAuthorizationTokensForScopesParameters(
                request: native.AuthorizationRequestDetails(
                  scopes: const ['openid'],
                  userId: accountId,
                  email: accountEmail,
                  promptIfUnauthorized: false,
                ),
              ),
            );
      }
      await signIn.disconnect();
    }
    _account = null;
    _accessToken = null;
    _boundId = null;
    _boundEmail = null;
  }
}

class GoogleClassroomGateway
    implements ClassroomGateway, ResumableClassroomGateway {
  final classroom.ClassroomApi api;
  bool fetchTeacherNames = true;
  Map<String, Object?> courseCheckpoint = {};
  Future<void> Function(Map<String, Object?>)? saveCoursePage;
  bool Function()? shouldYieldCourses;
  GoogleClassroomGateway(this.api);

  @override
  Future<List<ClassroomCourse>> listActiveStudentCourses() async {
    final result = [
      for (final row in courseCheckpoint['courses'] as List? ?? const [])
        ClassroomCourse(
          id: (row as Map)['id'] as String,
          name: row['name'] as String,
          section: row['section'] as String,
          courseState: row['courseState'] as String,
        ),
    ];
    String? token = courseCheckpoint['token'] as String?;
    if (courseCheckpoint['complete'] == true) return result;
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
      final rawCourses = (page.courses ?? const [])
          .where((course) => course.id != null)
          .toList();
      for (var start = 0; start < rawCourses.length; start += 4) {
        final fetched = await Future.wait(
          rawCourses.skip(start).take(4).map((course) async {
            String teacherName = '';
            if (fetchTeacherNames) {
              try {
                final teacherRes = await _request(
                  () => api.courses.teachers.list(
                    course.id!,
                    pageSize: 1,
                    $fields: 'teachers(profile(name(fullName)))',
                  ),
                );
                final teachers = teacherRes.teachers;
                if (teachers != null && teachers.isNotEmpty) {
                  teacherName =
                      teachers.first.profile?.name?.fullName?.trim() ?? '';
                }
              } catch (_) {}
            }
            return ClassroomCourse(
              id: course.id!,
              name: (course.name ?? 'Untitled course').trim(),
              section: (course.section ?? '').trim(),
              teacherName: teacherName,
              courseState: (course.courseState ?? 'ACTIVE')
                  .trim()
                  .toUpperCase(),
            );
          }),
        );
        result.addAll(fetched);
      }
      token = page.nextPageToken;
      await saveCoursePage?.call({
        'courses': [
          for (final course in result)
            {
              'id': course.id,
              'name': course.name,
              'section': course.section,
              'courseState': course.courseState,
            },
        ],
        'token': token,
        'complete': token == null || token.isEmpty,
      });
      if (shouldYieldCourses?.call() == true) throw const SyncYielded();
    } while (token != null && token.isNotEmpty);
    return result;
  }

  @override
  Future<List<RemoteAttachment>> listAttachments(String courseId) =>
      resumeAttachments(
        courseId,
        checkpoint: {},
        save: (_) async {},
        shouldYield: () => false,
      );

  @override
  Future<List<RemoteAttachment>> resumeAttachments(
    String courseId, {
    required Map<String, Object?> checkpoint,
    required Future<void> Function(Map<String, Object?> state) save,
    required bool Function() shouldYield,
  }) async {
    final result = [
      for (final value in checkpoint['items'] as List? ?? const [])
        RemoteAttachment.fromMap(Map<String, Object?>.from(value as Map)),
    ];
    final topics = Map<String, String>.from(checkpoint['topics'] as Map? ?? {});
    var phase = (checkpoint['phase'] as num?)?.toInt() ?? 0;
    String? token = checkpoint['token'] as String?;
    Future<void> commit(int nextPhase, String? nextToken) async {
      phase = nextPhase;
      token = nextToken;
      await save({
        'phase': phase,
        'token': token,
        'topics': topics,
        'items': result.map((item) => item.toMap()).toList(),
      });
      if (shouldYield()) throw const SyncYielded();
    }

    String? topicToken = phase == 0 ? token : null;
    if (phase == 0) {
      try {
        do {
          final page = await _request(
            () => api.courses.topics.list(
              courseId,
              pageSize: 100,
              pageToken: topicToken,
              $fields: 'topic(topicId,name),nextPageToken',
            ),
          );
          for (final topic in page.topic ?? const <classroom.Topic>[]) {
            if (topic.topicId != null && topic.name != null) {
              topics[topic.topicId!] = topic.name!;
            }
          }
          topicToken = page.nextPageToken;
          await commit(
            topicToken == null || topicToken.isEmpty ? 1 : 0,
            topicToken,
          );
        } while (topicToken != null && topicToken.isNotEmpty);
      } catch (error) {
        if (error is SyncYielded || isAuthFailure(error)) rethrow;
        // A missing topic label must not hide otherwise readable materials.
        await commit(1, null);
      }
    }
    if (phase == 1) {
      do {
        final page = await _request(
          () => api.courses.courseWorkMaterials.list(
            courseId,
            courseWorkMaterialStates: const ['PUBLISHED'],
            pageSize: 100,
            pageToken: token,
            $fields:
                'courseWorkMaterial(id,title,description,alternateLink,creationTime,topicId,updateTime,materials),nextPageToken',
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
              body: post.description,
              postUrl: post.alternateLink,
              published: post.creationTime,
              topic: topics[post.topicId],
            ),
          );
        }
        final next = page.nextPageToken;
        await commit(next == null || next.isEmpty ? 2 : 1, next);
      } while (phase == 1);
    }

    if (phase == 2) {
      do {
        final page = await _request(
          () => api.courses.courseWork.list(
            courseId,
            courseWorkStates: const ['PUBLISHED'],
            pageSize: 100,
            pageToken: token,
            $fields:
                'courseWork(id,title,description,alternateLink,creationTime,topicId,dueDate,updateTime,materials),nextPageToken',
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
              body: post.description,
              postUrl: post.alternateLink,
              published: post.creationTime,
              topic: topics[post.topicId],
              dueDate: post.dueDate == null
                  ? null
                  : '${post.dueDate!.year}-${post.dueDate!.month.toString().padLeft(2, '0')}-${post.dueDate!.day.toString().padLeft(2, '0')}',
            ),
          );
        }
        final next = page.nextPageToken;
        await commit(next == null || next.isEmpty ? 3 : 2, next);
      } while (phase == 2);
    }

    if (phase == 3) {
      do {
        final page = await _request(
          () => api.courses.announcements.list(
            courseId,
            announcementStates: const ['PUBLISHED'],
            pageSize: 100,
            pageToken: token,
            $fields:
                'announcements(id,text,alternateLink,creationTime,updateTime,materials),nextPageToken',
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
              body: post.text,
              postUrl: post.alternateLink,
              published: post.creationTime,
            ),
          );
        }
        final next = page.nextPageToken;
        await commit(next == null || next.isEmpty ? 4 : 3, next);
      } while (phase == 3);
    }
    return result;
  }

  Iterable<RemoteAttachment> _attachments(
    String courseId,
    String? postId,
    String? postTitle,
    String? updateTime,
    String kind,
    List<classroom.Material>? materials, {
    String? body,
    String? postUrl,
    String? published,
    String? dueDate,
    String? topic,
  }) sync* {
    if (postId == null) return;
    final entries = materials ?? const <classroom.Material>[];
    RemoteAttachment entry(
      String id,
      String title,
      String entryKind,
      String? url,
    ) => RemoteAttachment(
      remoteFileId: id,
      courseId: courseId,
      sourceItemId: postId,
      sourceKind: kind,
      title: title,
      mimeType: entryKind == 'drive'
          ? 'application/octet-stream'
          : 'text/$entryKind',
      kind: entryKind,
      url: url,
      postTitle:
          postTitle ??
          (kind == 'Announcement' ? 'Announcement' : 'Classroom post'),
      postBody: body ?? '',
      postUrl: postUrl,
      published: DateTime.tryParse(published ?? '')?.millisecondsSinceEpoch,
      dueDate: dueDate,
      topic: topic,
      modifiedTime: DateTime.tryParse(updateTime ?? ''),
    );
    if (entries.isEmpty) {
      yield entry(
        'post:$kind:$postId',
        postTitle ?? 'Announcement',
        'post',
        postUrl,
      );
    }
    for (var index = 0; index < entries.length; index++) {
      final material = entries[index];
      final file = material.driveFile?.driveFile;
      if (file?.id != null) {
        yield entry(
          file!.id!,
          (file.title ?? postTitle ?? 'Classroom file').trim(),
          'drive',
          file.alternateLink ??
              'https://drive.google.com/file/d/${Uri.encodeComponent(file.id!)}/view',
        );
      } else if (material.link != null) {
        yield entry(
          'link:$postId:$index',
          material.link!.title ?? 'Reading link',
          'link',
          material.link!.url,
        );
      } else if (material.youtubeVideo != null) {
        yield entry(
          'video:$postId:$index',
          material.youtubeVideo!.title ?? 'Video',
          'video',
          material.youtubeVideo!.alternateLink,
        );
      } else if (material.form != null) {
        yield entry(
          'form:$postId:$index',
          material.form!.title ?? 'Form',
          'form',
          material.form!.formUrl,
        );
      } else {
        yield entry(
          'other:$postId:$index',
          'Classroom attachment',
          'link',
          postUrl,
        );
      }
    }
  }
}

class GoogleDriveGateway implements DriveGateway, CancelableDriveGateway {
  final AuthClient client;
  final drive.DriveApi api;
  GoogleDriveGateway(this.client) : api = drive.DriveApi(client);
  final _aborts = <Completer<void>>{};
  void Function(RemoteAttachment, int)? onProgress;
  @override
  void cancel() {
    for (final abort in _aborts.toList()) {
      if (!abort.isCompleted) abort.complete();
    }
  }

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
    return attachment.withMetadata(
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
    if (attachment.exceedsSizeLimit) throw const SyncFileTooLarge();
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
    final abort = Completer<void>();
    _aborts.add(abort);
    try {
      final response = await _request(
        () => client.send(
          http.AbortableRequest('GET', uri, abortTrigger: abort.future),
        ),
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final bytes = <int>[];
        await for (final chunk in response.stream.timeout(
          const Duration(seconds: 30),
        )) {
          bytes.addAll(chunk.take(64 * 1024 - bytes.length));
          if (bytes.length >= 64 * 1024) break;
        }
        final message = String.fromCharCodes(bytes);
        throw SyncHttpFailure(message, statusCode: response.statusCode);
      }
      final output = File(destinationPath);
      final sink = output.openWrite();
      try {
        var bytes = 0;
        await sink.addStream(
          response.stream.timeout(const Duration(seconds: 30)).map((chunk) {
            bytes += chunk.length;
            if (bytes > ClassroomConfig.maxFileBytes) {
              throw const SyncFileTooLarge();
            }
            onProgress?.call(attachment, bytes);
            return chunk;
          }),
        );
        await sink.flush();
      } finally {
        await sink.close();
      }
    } finally {
      if (!abort.isCompleted) abort.complete();
      _aborts.remove(abort);
    }
  }
}

Future<T> _request<T>(Future<T> Function() action) async {
  try {
    return await action().timeout(const Duration(seconds: 30));
  } catch (error) {
    final message = error is classroom.DetailedApiRequestError
        ? jsonEncode(error.jsonResponse ?? {'error': error.message})
        : error.toString();
    final status = error is classroom.DetailedApiRequestError
        ? error.status
        : int.tryParse(
            RegExp(
                  r'(?:status|code)[:= ]+(\d{3})',
                  caseSensitive: false,
                ).firstMatch(message)?.group(1) ??
                '',
          );
    throw SyncHttpFailure(
      message,
      statusCode: status,
      transient: error is SocketException || error is TimeoutException,
    );
  }
}
