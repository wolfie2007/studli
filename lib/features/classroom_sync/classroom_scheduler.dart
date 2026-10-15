import 'dart:ui';

import 'package:flutter/widgets.dart';
import 'package:googleapis_auth/googleapis_auth.dart';
import 'package:workmanager/workmanager.dart';

import '../../core/library_store.dart';
import 'classroom_config.dart';
import 'google_classroom_clients.dart';
import 'sync_service.dart';

@pragma('vm:entry-point')
void classroomSyncCallbackDispatcher() {
  Workmanager().executeTask((taskName, inputData) async {
    if (taskName != ClassroomConfig.periodicTaskName) return true;
    WidgetsFlutterBinding.ensureInitialized();
    DartPluginRegistrant.ensureInitialized();
    try {
      final store = await LibraryStore.open(background: true);
      await runClassroomBackgroundSync(store);
    } catch (_) {
      // WorkManager must not hot-loop; the foreground app surfaces anything
      // that still needs the user.
    }
    return true;
  });
}

/// One background sync pass against an already connected library.
///
/// The library database is a single shared sqflite instance per process, so
/// this must never close it: closing it here would close it for the running
/// app as well and break the whole library until restart.
@visibleForTesting
Future<void> runClassroomBackgroundSync(
  LibraryStore store, {
  GoogleClassroomSession? session,
}) async {
  if (store.settings['classroomConnected'] != true) return;
  session ??= GoogleClassroomSession();
  AuthClient? client;
  try {
    client = await session.silentClient();
  } catch (_) {
    client = null;
  }
  if (client == null) {
    // Only a failed silent sign-in means Google needs the user again.
    await store.setSetting('classroomNeedsReconnect', true, notify: false);
    return;
  }
  final auth = client;
  final service = ClassroomSyncService.google(store, auth);
  try {
    final courses = await service.repository.courses();
    for (final course in courses.where(
      (course) => course.enabled && course.firstSyncConfirmed,
    )) {
      try {
        await service.syncCourse(course);
      } catch (_) {
        // A course failure is recorded locally and must not block the rest.
      }
    }
    await store.setSetting('classroomNeedsReconnect', false, notify: false);
  } finally {
    await service.close();
    auth.close();
  }
}

class ClassroomScheduler {
  static bool _initialized = false;

  static Future<void> schedule() async {
    if (!_initialized) {
      await Workmanager().initialize(classroomSyncCallbackDispatcher);
      _initialized = true;
    }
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

  static Future<void> cancel() =>
      Workmanager().cancelByUniqueName(ClassroomConfig.periodicTaskUniqueName);
}
