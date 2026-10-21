import 'package:flutter_test/flutter_test.dart';
import 'package:study_library/features/classroom_sync/classroom_models.dart';
import 'package:study_library/features/classroom_sync/drive_failures.dart';
import 'package:study_library/features/classroom_sync/sync_engine.dart';

SyncHttpFailure _drive(Object body, {int? status}) =>
    SyncHttpFailure(body.toString(), statusCode: status);

void main() {
  group('drive failures', () {
    test('a document that is too big to export is named', () {
      final error = _drive(
        '{"error":{"errors":[{"reason":"exportSizeLimitExceeded"}],"code":403}}',
        status: 403,
      );
      expect(
        classifyDriveFailure(error),
        DriveFailureKind.exportTooLarge,
      );
      final message = driveFailureMessage(
        DriveFailureKind.exportTooLarge,
        title: 'Lecture slides',
      );
      expect(message, contains('Lecture slides'));
      expect(message.toLowerCase(), contains('too large'));
      expect(message.toLowerCase(), contains('pdf'));
    });

    test('a school that blocks downloads is named', () {
      final error = _drive(
        '{"error":{"errors":[{"reason":"downloadRestriction"}],"code":403}}',
        status: 403,
      );
      expect(classifyDriveFailure(error), DriveFailureKind.adminBlocked);
      final message = driveFailureMessage(
        DriveFailureKind.adminBlocked,
        title: 'Lecture slides',
      );
      expect(message.toLowerCase(), contains('school'));
      expect(message.toLowerCase(), contains('teacher'));
    });

    test('a missing permission is named', () {
      final error = _drive(
        '{"error":{"errors":[{"reason":"insufficientPermissions"}],"code":403}}',
        status: 403,
      );
      expect(classifyDriveFailure(error), DriveFailureKind.noPermission);
    });

    test('a file that is gone is named', () {
      expect(
        classifyDriveFailure(_drive('not found', status: 404)),
        DriveFailureKind.missing,
      );
    });

    test('a rate limit is told apart from a block', () {
      final limited = _drive(
        '{"error":{"errors":[{"reason":"rateLimitExceeded"}],"code":403}}',
        status: 403,
      );
      expect(classifyDriveFailure(limited), DriveFailureKind.rateLimited);
      expect(driveFailureRetryable(limited), isTrue);
      final blocked = _drive(
        '{"error":{"errors":[{"reason":"downloadRestriction"}],"code":403}}',
        status: 403,
      );
      expect(driveFailureRetryable(blocked), isFalse);
    });

    test('a service failure is worth another try', () {
      final failure = _drive('server error', status: 503);
      expect(classifyDriveFailure(failure), DriveFailureKind.transient);
      expect(driveFailureRetryable(failure), isTrue);
    });

    test('the retry policy agrees with the classifier', () {
      const policy = RetryPolicy();
      expect(
        policy.retryable(
          _drive('{"reason":"rateLimitExceeded"}', status: 403),
        ),
        isTrue,
      );
      expect(
        policy.retryable(
          _drive('{"reason":"downloadRestriction"}', status: 403),
        ),
        isFalse,
      );
      expect(policy.retryable(_drive('busy', status: 429)), isTrue);
      expect(policy.retryable(_drive('busy', status: 500)), isTrue);
    });

    test('every kind has a sentence that says what to do', () {
      for (final kind in DriveFailureKind.values) {
        final message = driveFailureMessage(kind, title: 'Lecture slides');
        expect(message, isNotEmpty);
        expect(message.trim(), endsWith('.'));
      }
      // The messages that talk about the file name it.
      expect(
        driveFailureMessage(
          DriveFailureKind.exportTooLarge,
          title: 'Lecture slides',
        ),
        contains('Lecture slides'),
      );
      expect(
        driveFailureMessage(
          DriveFailureKind.adminBlocked,
          title: 'Lecture slides',
        ),
        contains('Lecture slides'),
      );
      expect(
        driveFailureMessage(
          DriveFailureKind.noPermission,
          title: 'Lecture slides',
        ),
        contains('Lecture slides'),
      );
      expect(
        driveFailureMessage(DriveFailureKind.missing, title: 'Lecture slides'),
        contains('Lecture slides'),
      );
    });
  });
}
