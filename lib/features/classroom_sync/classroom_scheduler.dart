import 'dart:ui';

import 'package:flutter/widgets.dart';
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
    LibraryStore? store;
    try {
      store = await LibraryStore.open();
      if (store.settings['classroomConnected'] != true) return true;
      final session = GoogleClassroomSession();
      final client = await session.silentClient();
      if (client == null) {
        await store.setSetting('classroomNeedsReconnect', true, notify: false);
        return true;
      }
      final service = ClassroomSyncService.google(store, client);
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
        client.close();
      }
      return true;
    } catch (_) {
      // WorkManager should not hot-loop on an auth/configuration failure.
      if (store != null) {
        await store.setSetting('classroomNeedsReconnect', true, notify: false);
      }
      return true;
    } finally {
      await store?.db.close();
    }
  });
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
