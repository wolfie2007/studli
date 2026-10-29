import 'dart:ui';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:googleapis_auth/googleapis_auth.dart';
import 'package:workmanager/workmanager.dart';

import '../../core/library_store.dart';
import '../timetable/timetable_reminders.dart';
import 'classroom_config.dart';
import 'classroom_models.dart';
import 'sync_engine.dart';
import 'google_classroom_clients.dart';
import 'sync_service.dart';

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
  if (store.settings['classroomConnected'] != true) return true;
  session ??= GoogleClassroomSession(
    accountId: store.settings['classroomAccountId'] as String?,
    accountEmail: store.settings['classroomAccountEmail'] as String?,
  );
  AuthClient? client;
  ClassroomSyncService? service;
  var transientFailure = false;
  try {
    client = await session.silentClient();
    if (client == null) {
      await store.setSetting('classroomNeedsReconnect', true, notify: false);
      return true;
    }
    final identity = session is RenewingClassroomSession
        ? session as RenewingClassroomSession
        : null;
    if (identity != null &&
        identity.accountId != null &&
        store.settings['classroomAccountId'] != null &&
        store.settings['classroomAccountId'] != identity.accountId) {
      await store.setSetting('classroomNeedsReconnect', true, notify: false);
      return true;
    }
    service =
        serviceFactory?.call(store, client) ??
        ClassroomSyncService.google(
          store,
          client,
          authorizeConversion: () =>
              authorizeOfficeConversion(session!, interactive: false),
        );
    service.enableBackground(budget: budget, batchSize: batchSize);
    final remote = await service.listCourses();
    await service.repository.rememberCourses(remote);
    await store.setSetting('classroomNeedsReconnect', false, notify: false);
    final courses = await service.repository.courses();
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
      await store.setSetting(
        'classroomBackgroundLastCourse',
        course.course.id,
        notify: false,
      );
      try {
        final result = await service.syncCourse(course);
        continuation |= (await service.repository.backgroundCheckpoint(
          course.course.id,
        )).isNotEmpty;
        if (result.phase == ClassroomSyncPhase.partialFailure) {
          final rows = await service.repository.details(
            courseId: course.course.id,
          );
          transientFailure |= rows.any((row) => row['status'] == 'failed');
        }
      } catch (error) {
        if (error is SyncYielded || service.backgroundYielded) return false;
        if (isAuthFailure(error)) rethrow;
        transientFailure |=
            const RetryPolicy().retryable(error) || error is! SyncUnavailable;
      }
    }
    // Progress continuation is not a failed attempt. Keep advancing saved
    // batches even after the normal transient-error retry budget is exhausted.
    if (continuation) return false;
    return await _backgroundResult(store, retry: transientFailure);
  } catch (error) {
    if (error is SyncYielded || service?.backgroundYielded == true) {
      return false;
    }
    if (isAuthFailure(error)) {
      await store.setSetting('classroomNeedsReconnect', true, notify: false);
      if (session is RenewingClassroomSession) {
        await (session as RenewingClassroomSession).invalidateAuthorization();
      }
      return true;
    }
    await store.setSetting(
      'classroomLastBackgroundError',
      'Background sync did not finish. Try again when connected.',
      notify: false,
    );
    return await _backgroundResult(store, retry: true);
  } finally {
    await service?.close();
    client?.close();
  }
}

Future<bool> _backgroundResult(
  LibraryStore store, {
  required bool retry,
}) async {
  final attempts =
      (store.settings['classroomBackgroundRetryCount'] as num?)?.toInt() ?? 0;
  await store.setSetting(
    'classroomBackgroundRetryCount',
    retry ? attempts + 1 : 0,
    notify: false,
  );
  if (!retry) {
    await store.setSetting('classroomLastBackgroundError', null, notify: false);
  }
  // At most three consecutive backoff attempts. The next scheduled pass still
  // runs, but persistent item failures cannot keep a worker in a hot retry loop.
  return !retry || attempts >= 3;
}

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
