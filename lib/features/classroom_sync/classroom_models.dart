import 'dart:async';
import 'dart:io';

import 'classroom_config.dart';

String classroomError(Object error) {
  if (error is FormatException) return error.message;
  if (error is SyncUnavailable) return error.message;
  if (error is SocketException || error is TimeoutException) {
    return 'The connection did not finish. Check your network and try again.';
  }
  if (error is SyncHttpFailure) {
    if (isAuthFailure(error)) {
      return 'Reconnect your Google account to continue.';
    }
    if (error.statusCode == 403) {
      return 'Google did not allow this request. Check the account permissions or your school’s app policy.';
    }
    return 'Google could not finish this check. Your saved files are safe. Try again.';
  }
  return 'This could not finish. Files already saved are safe. Try again.';
}

enum RemoteItemStatus {
  pending,
  downloading,
  done,
  failed,
  unavailable,
  unsupported,
}

enum ClassroomSyncPhase {
  notConnected,
  connecting,
  enumerating,
  awaitingConfirmation,
  syncing,
  upToDate,
  waitingForWifi,
  needsReconnect,
  partialFailure,
  storageLow,
  noCourses,
}

class ClassroomCourse {
  final String id;
  final String name;
  final String section;
  final String teacherName;
  final String courseState;
  const ClassroomCourse({
    required this.id,
    required this.name,
    this.section = '',
    this.teacherName = '',
    this.courseState = 'ACTIVE',
  });
}

class LinkedClassroomCourse {
  final ClassroomCourse course;
  final String? subjectId;
  final bool enabled;
  final bool firstSyncConfirmed;
  final int? lastSync;
  final String status;
  final String? error;
  final bool autoSave;
  final String? accountId;
  const LinkedClassroomCourse({
    required this.course,
    this.subjectId,
    this.enabled = false,
    this.firstSyncConfirmed = false,
    this.lastSync,
    this.status = 'upToDate',
    this.error,
    this.autoSave = false,
    this.accountId,
  });
}

class RemoteAttachment {
  final String remoteFileId;
  final String courseId;
  final String sourceItemId;
  final String sourceKind;
  final String title;
  final String mimeType;
  final DateTime? modifiedTime;
  final String? md5Checksum;
  final int? size;
  final bool downloadable;
  final String kind;
  final String? url;
  final String postTitle;
  final String postBody;
  final String? postUrl;
  final int? published;
  final String? dueDate;
  final String? topic;

  const RemoteAttachment({
    required this.remoteFileId,
    required this.courseId,
    required this.sourceItemId,
    required this.sourceKind,
    required this.title,
    required this.mimeType,
    this.modifiedTime,
    this.md5Checksum,
    this.size,
    this.downloadable = true,
    this.kind = 'drive',
    this.url,
    this.postTitle = '',
    this.postBody = '',
    this.postUrl,
    this.published,
    this.dueDate,
    this.topic,
  });

  bool get exceedsSizeLimit =>
      !exportsPdf && size != null && size! > ClassroomConfig.maxFileBytes;
  bool get isFile => kind == 'drive';
  String get versionKey =>
      md5Checksum ?? modifiedTime?.toUtc().toIso8601String() ?? '';
  Map<String, Object?> toMap() => {
    'remoteFileId': remoteFileId,
    'courseId': courseId,
    'sourceItemId': sourceItemId,
    'sourceKind': sourceKind,
    'title': title,
    'mimeType': mimeType,
    'modifiedTime': modifiedTime?.millisecondsSinceEpoch,
    'md5Checksum': md5Checksum,
    'size': size,
    'downloadable': downloadable,
    'kind': kind,
    'url': url,
    'postTitle': postTitle,
    'postBody': postBody,
    'postUrl': postUrl,
    'published': published,
    'dueDate': dueDate,
    'topic': topic,
  };
  factory RemoteAttachment.fromMap(Map<String, Object?> m) => RemoteAttachment(
    remoteFileId: m['remoteFileId'] as String,
    courseId: m['courseId'] as String,
    sourceItemId: m['sourceItemId'] as String,
    sourceKind: m['sourceKind'] as String,
    title: m['title'] as String,
    mimeType: m['mimeType'] as String,
    modifiedTime: m['modifiedTime'] == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(m['modifiedTime'] as int),
    md5Checksum: m['md5Checksum'] as String?,
    size: m['size'] as int?,
    downloadable: m['downloadable'] != false,
    kind: m['kind'] as String? ?? 'drive',
    url: m['url'] as String?,
    postTitle: m['postTitle'] as String? ?? '',
    postBody: m['postBody'] as String? ?? '',
    postUrl: m['postUrl'] as String?,
    published: m['published'] as int?,
    dueDate: m['dueDate'] as String?,
    topic: m['topic'] as String?,
  );
  RemoteAttachment withMetadata({
    required String title,
    required String mimeType,
    DateTime? modifiedTime,
    String? md5Checksum,
    int? size,
    bool downloadable = true,
  }) => RemoteAttachment.fromMap({
    ...toMap(),
    'title': title,
    'mimeType': mimeType,
    'modifiedTime': modifiedTime?.millisecondsSinceEpoch,
    'md5Checksum': md5Checksum,
    'size': size,
    'downloadable': downloadable,
  });

  bool get isGoogleDocument =>
      mimeType == 'application/vnd.google-apps.document' ||
      mimeType == 'application/vnd.google-apps.presentation';
  String? get officeImportMimeType => switch (mimeType) {
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document' =>
      'application/vnd.google-apps.document',
    'application/vnd.openxmlformats-officedocument.presentationml.presentation' =>
      'application/vnd.google-apps.presentation',
    _ => null,
  };
  bool get isOfficeDocument => officeImportMimeType != null;

  /// The saved PDF has its own size and checksum, separate from the source.
  bool get exportsPdf => isGoogleDocument || isOfficeDocument;
  bool get supported =>
      isFile &&
      (mimeType == 'application/pdf' ||
          const {'image/png', 'image/jpeg', 'image/webp'}.contains(mimeType) ||
          exportsPdf);
  String get localType => mimeType.startsWith('image/') ? 'image' : 'pdf';
  String get filename {
    final safe = title.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_').trim();
    final base = safe.isEmpty ? 'Classroom file' : safe;
    if (isOfficeDocument) {
      final stem = base.replaceFirst(
        RegExp(r'\.(pptx|docx)$', caseSensitive: false),
        '',
      );
      return '${stem.isEmpty ? 'Classroom file' : stem}.pdf';
    }
    if (exportsPdf || mimeType == 'application/pdf') {
      return base.toLowerCase().endsWith('.pdf') ? base : '$base.pdf';
    }
    final extension = switch (mimeType) {
      'image/png' => '.png',
      'image/webp' => '.webp',
      _ => '.jpg',
    };
    return base.toLowerCase().endsWith(extension) ? base : '$base$extension';
  }
}

/// A remote file whose bytes are already in the library.
///
/// The file still has to reach the course subject, so a duplicate is not
/// "handled" until the course has its own copy (CS1).
class ContentDuplicate {
  final RemoteAttachment attachment;
  final String localMaterialId;
  const ContentDuplicate(this.attachment, this.localMaterialId);
}

/// A remote file the preview is looking for.
///
/// The size narrows the local search: a candidate whose size cannot match is
/// never read from disk (CS3).
class Md5Candidate {
  final String md5;
  final int? size;
  const Md5Candidate(this.md5, [this.size]);
}

/// Whether a failure means the Google connection has to be renewed.
///
/// A revoked or expired refresh token surfaces as `invalid_grant` or a 401.
/// Neither contains "auth", so these used to be shown as an ordinary file
/// error while the page sat in "Connecting" (CS2).
bool isAuthFailure(Object error) {
  if (error is SyncHttpFailure && error.statusCode == 401) return true;
  final message = error.toString().toLowerCase();
  return message.contains('invalid_grant') ||
      message.contains('unauthorized') ||
      message.contains('invalid credentials') ||
      message.contains('token expired') ||
      message.contains('token has been expired') ||
      message.contains('revoked') ||
      message.contains('reconnect');
}

class StoredRemoteItem {
  final String remoteFileId;
  final String courseId;
  final String? localDocId;
  final RemoteItemStatus status;
  final bool deletedByUser;
  final String? md5Checksum;
  final DateTime? modifiedTime;
  final String? acknowledgedVersion;
  const StoredRemoteItem({
    required this.remoteFileId,
    required this.courseId,
    this.localDocId,
    required this.status,
    this.deletedByUser = false,
    this.md5Checksum,
    this.modifiedTime,
    this.acknowledgedVersion,
  });
}

class HydrationFailure {
  final RemoteAttachment attachment;
  final Object error;
  const HydrationFailure(this.attachment, this.error);
}

class SyncPlan {
  final List<RemoteAttachment> inventory;
  final List<RemoteAttachment> downloads;
  final List<RemoteAttachment> unsupported;
  final List<RemoteAttachment> unavailable;
  final List<RemoteAttachment> tombstoned;
  final List<RemoteAttachment> alreadyKnown;
  final List<RemoteAttachment> changedSnapshots;
  final List<HydrationFailure> hydrationFailures;
  final Map<String, ContentDuplicate> contentDuplicates;

  const SyncPlan({
    this.inventory = const [],
    this.downloads = const [],
    this.unsupported = const [],
    this.unavailable = const [],
    this.tombstoned = const [],
    this.alreadyKnown = const [],
    this.changedSnapshots = const [],
    this.hydrationFailures = const [],
    this.contentDuplicates = const {},
  });

  int get fileCount => downloads.length + contentDuplicates.length;
  int get knownBytes => downloads.fold(
    0,
    (sum, item) => sum + (item.exportsPdf ? 0 : item.size ?? 0),
  );
  int get unknownSizeCount =>
      downloads.where((item) => item.size == null || item.exportsPdf).length;
  String get fingerprint =>
      (downloads
              .map((i) => '${i.remoteFileId}:${i.versionKey}:${i.size}')
              .followedBy(
                contentDuplicates.values.map((value) {
                  final item = value.attachment;
                  return 'duplicate:${item.remoteFileId}:${item.versionKey}:${item.size}';
                }),
              )
              .toList()
            ..sort())
          .join('|');
}

class SyncProgress {
  final ClassroomSyncPhase phase;
  final int completed;
  final int total;
  final int failed;
  final String? currentTitle;
  final String? courseId;
  final int skipped;
  final int bytes;
  final int saved;
  const SyncProgress(
    this.phase, {
    this.completed = 0,
    this.total = 0,
    this.failed = 0,
    this.currentTitle,
    this.courseId,
    this.skipped = 0,
    this.bytes = 0,
    this.saved = 0,
  });
}

class SyncCanceled implements Exception {
  const SyncCanceled();
}

class SyncUnavailable implements Exception {
  final String message;
  const SyncUnavailable(this.message);
  @override
  String toString() => message;
}

/// Base Classroom access still works; only a foreground Office save can grant
/// this additional permission. A background retry cannot resolve it.
class OfficeConversionConsentRequired extends SyncUnavailable {
  const OfficeConversionConsentRequired()
    : super('Open Classroom and save this file to allow PDF conversion.');
}

class SyncHttpFailure implements Exception {
  final int? statusCode;
  final String message;
  final bool transient;
  const SyncHttpFailure(
    this.message, {
    this.statusCode,
    this.transient = false,
  });
  @override
  String toString() => message;
}

/// A permanent local policy refusal, never a network retry.
class SyncFileTooLarge implements Exception {
  const SyncFileTooLarge();
  @override
  String toString() => 'This file exceeds the 250 MB library limit.';
}

/// A checkpointed worker reached its cooperative time or batch limit.
class SyncYielded implements Exception {
  const SyncYielded();
}
