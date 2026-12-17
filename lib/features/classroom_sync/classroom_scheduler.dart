import 'dart:ui';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:googleapis_auth/googleapis_auth.dart';
import 'package:workmanager/workmanager.dart';

import '../../core/library_store.dart';
import '../../core/settings_repository.dart';
import '../timetable/timetable_reminders.dart';
import 'classroom_config.dart';
import 'classroom_models.dart';
import 'sync_engine.dart';
import 'google_classroom_clients.dart';
import 'sync_service.dart';
import 'sync_repository.dart';

@pragma('vm:entry-point')
void classroomSyncCallbackDispatcher() {
  Workmanager().executeTask((taskName, inputData) async {
    if (taskName != ClassroomConfig.periodicTaskName &&
        taskName != 'studli.timetable.refresh') {
      return true;
    }
    WidgetsFlutterBinding.ensureInitialized();
    DartPluginRegistrant.ensureInitialized();
    LibraryStore? store;
    try {
      store = await LibraryStore.open(background: true);
      if (taskName == 'studli.timetable.refresh') {
        await refreshTimetableReminders(store, refreshWidgets: true);
        return true;
      }
      return await runClassroomBackgroundSync(store);
    } catch (_) {
      return false; // WorkManager applies its configured exponential backoff.
    } finally {
      // This worker opened this store and owns its OS coordinator handle.
      await store?.close();
    }
  });
}

/// One background sync pass against an already connected library.
///
/// The caller retains ownership of the store supplied to this function. The
/// dispatcher closes only the independently opened background connection.
@visibleForTesting
Future<bool> runClassroomBackgroundSync(
  LibraryStore store, {
  ClassroomSession? session,
  ClassroomSyncService Function(LibraryStore store, AuthClient client)?
  serviceFactory,
  Duration budget = const Duration(minutes: 6),
  int batchSize = 3,
}) async {
  final connection = await ClassroomConnectionSnapshot.capture(store);
  if (!connection.connected) return true;
  session ??= GoogleClassroomSession(
    accountId: connection.accountId,
    accountEmail: connection.accountEmail,
  );
  AuthClient? client;
  ClassroomSyncService? service;
  var transientFailure = false;
  try {
    client = await session.silentClient();
    if (client == null) {
      await connection.update(store, {'classroomNeedsReconnect': true});
      return true;
    }
    final authorizedClient = client;
    final identity = session is RenewingClassroomSession
        ? session as RenewingClassroomSession
        : null;
    if (identity != null &&
        identity.accountId != null &&
        connection.accountId != null &&
        connection.accountId != identity.accountId) {
      await connection.update(store, {'classroomNeedsReconnect': true});
      return true;
    }
    final activeService = await connection.run<ClassroomSyncService>(
      store,
      () =>
          serviceFactory?.call(store, authorizedClient) ??
          ClassroomSyncService.google(
            store,
            authorizedClient,
            authorizeConversion: () =>
                authorizeOfficeConversion(session!, interactive: false),
          ),
    );
    service = activeService;
    activeService.enableBackground(budget: budget, batchSize: batchSize);
    final remote = await activeService.listCourses();
    await activeService.repository.rememberCourses(remote);
    await connection.update(store, {'classroomNeedsReconnect': false});
    final courses = await activeService.repository.courses();
    final eligible = courses
        .where(
          (course) =>
              course.enabled &&
              course.autoSave &&
              course.firstSyncConfirmed &&
              course.course.courseState == 'ACTIVE',
        )
        .toList();
    final previous = store.settings['classroomBackgroundLastCourse'];
    final lastIndex = eligible.indexWhere((c) => c.course.id == previous);
    final ordered = [
      ...eligible.skip(lastIndex + 1),
      ...eligible.take(lastIndex + 1),
    ];
    var continuation = false;
    for (final course in ordered) {
      await connection.update(store, {
        'classroomBackgroundLastCourse': course.course.id,
      });
      try {
        await activeService.syncCourse(course);
        continuation |= (await activeService.repository.backgroundCheckpoint(
          course.course.id,
        )).isNotEmpty;
        final outcome = await activeService.repository.courseOutcomes(
          course.course.id,
        );
        transientFailure |= outcome.retryable;
      } catch (error) {
        if (error is SyncYielded ||
            activeService.backgroundYielded ||
            error is SyncCanceled ||
            isAuthFailure(error)) {
          rethrow;
        }
        transientFailure |=
            const RetryPolicy().retryable(error) || error is! SyncUnavailable;
      }
    }
    // Progress continuation is not a failed attempt. Keep advancing saved
    // batches even after the normal transient-error retry budget is exhausted.
    if (continuation) return await connection.run(store, () => false);
    return await _backgroundResult(
      store,
      connection: connection,
      retry: transientFailure,
    );
  } catch (error) {
    try {
      // Obsolete workers finish quietly. In particular, never invalidate the
      // native credentials or publish a reconnect flag for a newer account.
      await connection.run(store, () {});
      if (error is SyncYielded || service?.backgroundYielded == true) {
        return false;
      }
      if (error is SyncCanceled) return true;
      if (isAuthFailure(error)) {
        await connection.update(store, {'classroomNeedsReconnect': true});
        if (session is RenewingClassroomSession) {
          await connection.run(
            store,
            () =>
                (session as RenewingClassroomSession).invalidateAuthorization(),
          );
        }
        return true;
      }
      await connection.update(store, {
        'classroomLastBackgroundError':
            'Background sync did not finish. Try again when connected.',
      });
      return await _backgroundResult(
        store,
        connection: connection,
        retry: true,
      );
    } on SyncCanceled {
      return true;
    }
  } finally {
    await service?.close();
    client?.close();
  }
}

Future<bool> _backgroundResult(
  LibraryStore store, {
  required ClassroomConnectionSnapshot connection,
  required bool retry,
}) => connection.run(store, () async {
  final attempts =
      (store.settings['classroomBackgroundRetryCount'] as num?)?.toInt() ?? 0;
  store.settings = await SettingsRepository(store.db).update({
    'classroomBackgroundRetryCount': retry ? attempts + 1 : 0,
    if (!retry) 'classroomLastBackgroundError': null,
  });
  // At most three consecutive backoff attempts. The next scheduled pass still
  // runs, but persistent item failures cannot keep a worker in a hot retry loop.
  return !retry || attempts >= 3;
});

class ClassroomScheduler {
  static bool _initialized = false;

  static Future<void> ensureInitialized() async {
    if (!_initialized) {
      await Workmanager().initialize(classroomSyncCallbackDispatcher);
      _initialized = true;
    }
  }

  static Future<void> schedule() async {
    if (!Platform.isAndroid) return;
    await ensureInitialized();
    await Workmanager().registerPeriodicTask(
      ClassroomConfig.periodicTaskUniqueName,
      ClassroomConfig.periodicTaskName,
      frequency: const Duration(hours: 6),
      constraints: Constraints(
        networkType: NetworkType.unmetered,
        requiresBatteryNotLow: true,
        requiresStorageNotLow: true,
      ),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
      backoffPolicy: BackoffPolicy.exponential,
      backoffPolicyDelay: const Duration(minutes: 10),
    );
  }

  static Future<void> cancel() async {
    if (!Platform.isAndroid) return;
    await Workmanager().cancelByUniqueName(
      ClassroomConfig.periodicTaskUniqueName,
    );
  }
}
