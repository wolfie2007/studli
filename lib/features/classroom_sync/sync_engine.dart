import 'dart:async';
import 'dart:math' as math;

import 'classroom_models.dart';
import 'drive_failures.dart';

abstract interface class ClassroomGateway {
  Future<List<ClassroomCourse>> listActiveStudentCourses();
  Future<List<RemoteAttachment>> listAttachments(String courseId);
}

abstract interface class DriveGateway {
  Future<RemoteAttachment> hydrate(RemoteAttachment attachment);
  Future<void> download(RemoteAttachment attachment, String destinationPath);
}

abstract interface class SyncLocalGateway {
  Future<List<StoredRemoteItem>> remoteItems(String courseId);
  Future<Map<String, String>> localDocumentsByMd5(
    Iterable<Md5Candidate> candidates,
  );
}

class ClassroomDiffEngine {
  const ClassroomDiffEngine();

  SyncPlan diff({
    required List<RemoteAttachment> remote,
    required List<StoredRemoteItem> stored,
    required Map<String, String> localDocumentsByMd5,
  }) {
    final known = <String, StoredRemoteItem>{
      for (final item in stored) item.remoteFileId: item,
    };
    final downloads = <RemoteAttachment>[];
    final unsupported = <RemoteAttachment>[];
    final unavailable = <RemoteAttachment>[];
    final tombstoned = <RemoteAttachment>[];
    final alreadyKnown = <RemoteAttachment>[];
    final duplicates = <String, ContentDuplicate>{};
    final seen = <String>{};

    for (final item in remote) {
      if (!seen.add(item.remoteFileId)) continue;
      final local = known[item.remoteFileId];
      if (local?.deletedByUser == true) {
        tombstoned.add(item);
      } else if (local?.status == RemoteItemStatus.done &&
          local?.localDocId != null) {
        alreadyKnown.add(item);
      } else if (!item.supported) {
        unsupported.add(item);
      } else if (!item.downloadable) {
        unavailable.add(item);
      } else if (item.md5Checksum != null &&
          localDocumentsByMd5.containsKey(item.md5Checksum)) {
        duplicates[item.remoteFileId] = ContentDuplicate(
          item,
          localDocumentsByMd5[item.md5Checksum]!,
        );
      } else {
        downloads.add(item);
      }
    }
    return SyncPlan(
      downloads: downloads,
      unsupported: unsupported,
      unavailable: unavailable,
      tombstoned: tombstoned,
      alreadyKnown: alreadyKnown,
      contentDuplicates: duplicates,
    );
  }
}

class RetryPolicy {
  final int maxAttempts;
  final Duration initialDelay;
  final double multiplier;
  const RetryPolicy({
    this.maxAttempts = 4,
    this.initialDelay = const Duration(seconds: 1),
    this.multiplier = 2,
  });

  bool retryable(Object error) {
    if (error is! SyncHttpFailure) return false;
    // A 403 is only worth retrying when it is a rate limit. An admin block or
    // a missing permission will say the same thing next time (CS4).
    return driveFailureRetryable(error);
  }

  Duration delayForAttempt(int attempt) => Duration(
    milliseconds: (initialDelay.inMilliseconds * math.pow(multiplier, attempt))
        .round(),
  );

  Future<T> run<T>(
    Future<T> Function() action, {
    Future<void> Function(Duration delay)? wait,
    bool Function()? canceled,
  }) async {
    Object? last;
    for (var attempt = 0; attempt < maxAttempts; attempt++) {
      if (canceled?.call() == true) throw const SyncCanceled();
      try {
        return await action();
      } catch (error) {
        last = error;
        if (!retryable(error) || attempt == maxAttempts - 1) rethrow;
        final delay = delayForAttempt(attempt);
        await (wait?.call(delay) ?? Future<void>.delayed(delay));
      }
    }
    throw last!;
  }
}

class ClassroomSyncStateMachine {
  ClassroomSyncPhase _phase;
  ClassroomSyncStateMachine([this._phase = ClassroomSyncPhase.notConnected]);
  ClassroomSyncPhase get phase => _phase;

  bool moveTo(ClassroomSyncPhase next) {
    final valid = switch (_phase) {
      ClassroomSyncPhase.notConnected => {ClassroomSyncPhase.connecting},
      ClassroomSyncPhase.connecting => {
        ClassroomSyncPhase.noCourses,
        ClassroomSyncPhase.enumerating,
        ClassroomSyncPhase.needsReconnect,
        ClassroomSyncPhase.notConnected,
      },
      ClassroomSyncPhase.enumerating => {
        ClassroomSyncPhase.awaitingConfirmation,
        ClassroomSyncPhase.syncing,
        ClassroomSyncPhase.partialFailure,
        ClassroomSyncPhase.storageLow,
        ClassroomSyncPhase.needsReconnect,
      },
      ClassroomSyncPhase.awaitingConfirmation => {
        ClassroomSyncPhase.syncing,
        ClassroomSyncPhase.notConnected,
      },
      ClassroomSyncPhase.syncing => {
        ClassroomSyncPhase.upToDate,
        ClassroomSyncPhase.partialFailure,
        ClassroomSyncPhase.storageLow,
        ClassroomSyncPhase.needsReconnect,
        ClassroomSyncPhase.waitingForWifi,
      },
      ClassroomSyncPhase.upToDate ||
      ClassroomSyncPhase.partialFailure ||
      ClassroomSyncPhase.storageLow ||
      ClassroomSyncPhase.waitingForWifi ||
      ClassroomSyncPhase.noCourses => {
        ClassroomSyncPhase.enumerating,
        ClassroomSyncPhase.syncing,
        ClassroomSyncPhase.connecting,
        ClassroomSyncPhase.notConnected,
        ClassroomSyncPhase.needsReconnect,
      },
      ClassroomSyncPhase.needsReconnect => {
        ClassroomSyncPhase.connecting,
        ClassroomSyncPhase.notConnected,
      },
    };
    if (!valid.contains(next)) return false;
    _phase = next;
    return true;
  }
}
