import 'classroom_models.dart';

/// Why Drive refused a file, in the words a student can act on.
///
/// Drive answers with a machine reason - `exportSizeLimitExceeded`,
/// `insufficientPermissions`, a rate limit - and none of those say what to
/// do next. A large Google Slides deck and a school-wide download ban used to
/// arrive as the same grey row with no way forward (CS4); this names the case
/// and writes the sentence.
enum DriveFailureKind {
  /// The Google document is larger than Drive's PDF export allows.
  exportTooLarge,

  /// The workspace administrator blocks downloads from Drive.
  adminBlocked,

  /// This account may not download the file.
  noPermission,

  /// The file is no longer there.
  missing,

  /// Drive is asking us to slow down.
  rateLimited,

  /// The service or the network failed; trying again can work.
  transient,

  /// Something else went wrong.
  unknown,
}

/// The machine reason Drive gave, when it gave one.
String driveFailureReason(Object error) {
  final body = error is SyncHttpFailure ? error.message : error.toString();
  final match = RegExp(
    r'"reason"\s*:\s*"([A-Za-z]+)"',
  ).firstMatch(body);
  return match?.group(1) ?? '';
}

/// The status code Drive answered with, when there was one.
int? driveFailureStatus(Object error) =>
    error is SyncHttpFailure ? error.statusCode : null;

/// Names the failure.
DriveFailureKind classifyDriveFailure(Object error) {
  final status = driveFailureStatus(error);
  final reason = driveFailureReason(error);
  final text = (error is SyncHttpFailure ? error.message : error.toString())
      .toLowerCase();
  if (status == 404) return DriveFailureKind.missing;
  if (status == 429) return DriveFailureKind.rateLimited;
  if (status != null && status >= 500) return DriveFailureKind.transient;
  if (reason.contains('rateLimit')) return DriveFailureKind.rateLimited;
  if (reason.contains('exportSizeLimit') || reason.contains('export')) {
    return DriveFailureKind.exportTooLarge;
  }
  if (reason.contains('downloadRestriction') ||
      reason.contains('policy') ||
      reason.contains('quotaExceeded')) {
    return DriveFailureKind.adminBlocked;
  }
  if (reason.contains('insufficientPermissions') ||
      reason.contains('insufficientFilePermissions') ||
      reason.contains('fileNotReadable')) {
    return DriveFailureKind.noPermission;
  }
  if (status == 403) {
    if (text.contains('rate')) return DriveFailureKind.rateLimited;
    if (text.contains('export')) return DriveFailureKind.exportTooLarge;
    return DriveFailureKind.noPermission;
  }
  if (text.contains('rate')) return DriveFailureKind.rateLimited;
  if (text.contains('export')) return DriveFailureKind.exportTooLarge;
  return DriveFailureKind.unknown;
}

/// The sentence the student reads, and what to do about it.
String driveFailureMessage(DriveFailureKind kind, {String? title}) {
  final name = title == null || title.trim().isEmpty
      ? 'This file'
      : '“${title.trim()}”';
  return switch (kind) {
    DriveFailureKind.exportTooLarge =>
      '$name is too large for Google to export as a PDF. Ask for a PDF copy '
          'instead.',
    DriveFailureKind.adminBlocked =>
      'Your school blocks downloads from Google Drive, so $name cannot be '
          'saved here. Ask your teacher for a copy you can keep.',
    DriveFailureKind.noPermission =>
      'You cannot download $name from Drive. Ask the teacher who posted it '
          'for a copy you can keep.',
    DriveFailureKind.missing => '$name is no longer in Google Drive.',
    DriveFailureKind.rateLimited =>
      'Google Drive is busy right now. Try the sync again in a moment.',
    DriveFailureKind.transient =>
      'Google Drive did not answer. Try the sync again in a moment.',
    DriveFailureKind.unknown =>
      '$name could not be downloaded from Google Drive.',
  };
}

/// Whether trying again can change the answer.
///
/// Only a rate limit and a service failure are worth a second attempt: an
/// admin block or a missing permission will say exactly the same thing next
/// time (CS4).
bool driveFailureRetryable(Object error) {
  if (error is! SyncHttpFailure) return false;
  final status = error.statusCode;
  if (status == 429 || (status != null && status >= 500)) return true;
  return classifyDriveFailure(error) == DriveFailureKind.rateLimited;
}
