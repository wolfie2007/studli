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
  const LinkedClassroomCourse({
    required this.course,
    this.subjectId,
    this.enabled = false,
    this.firstSyncConfirmed = false,
    this.lastSync,
    this.status = 'upToDate',
    this.error,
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
  });

  bool get isGoogleDocument =>
      mimeType == 'application/vnd.google-apps.document' ||
      mimeType == 'application/vnd.google-apps.presentation';
  bool get supported =>
      mimeType == 'application/pdf' ||
      const {'image/png', 'image/jpeg', 'image/webp'}.contains(mimeType) ||
      isGoogleDocument;
  String get localType => mimeType.startsWith('image/') ? 'image' : 'pdf';
  String get filename {
    final safe = title.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_').trim();
    final base = safe.isEmpty ? 'Classroom file' : safe;
    if (isGoogleDocument || mimeType == 'application/pdf') {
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
      message.contains('401') ||
      message.contains('invalid credentials') ||
      message.contains('token expired') ||
      message.contains('token has been expired') ||
      message.contains('revoked') ||
      message.contains('reconnect') ||
      message.contains('auth');
}

class StoredRemoteItem {  final String remoteFileId;
  final String courseId;
  final String? localDocId;
  final RemoteItemStatus status;
  final bool deletedByUser;
  final String? md5Checksum;
  const StoredRemoteItem({
    required this.remoteFileId,
    required this.courseId,
    this.localDocId,
    required this.status,
    this.deletedByUser = false,
    this.md5Checksum,
  });
}

class SyncPlan {
  final List<RemoteAttachment> downloads;
  final List<RemoteAttachment> unsupported;
  final List<RemoteAttachment> unavailable;
  final List<RemoteAttachment> tombstoned;
  final List<RemoteAttachment> alreadyKnown;
  final Map<String, ContentDuplicate> contentDuplicates;

  const SyncPlan({
    this.downloads = const [],
    this.unsupported = const [],
    this.unavailable = const [],
    this.tombstoned = const [],
    this.alreadyKnown = const [],
    this.contentDuplicates = const {},
  });

  int get fileCount => downloads.length + contentDuplicates.length;
  int get knownBytes =>
      downloads.fold(0, (sum, item) => sum + (item.size ?? 0));
  int get unknownSizeCount =>
      downloads.where((item) => item.size == null).length;
}

class SyncProgress {
  final ClassroomSyncPhase phase;
  final int completed;
  final int total;
  final int failed;
  final String? currentTitle;
  const SyncProgress(
    this.phase, {
    this.completed = 0,
    this.total = 0,
    this.failed = 0,
    this.currentTitle,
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

class SyncHttpFailure implements Exception {
  final int? statusCode;
  final String message;
  const SyncHttpFailure(this.message, {this.statusCode});
  @override
  String toString() => message;
}
