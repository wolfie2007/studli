import 'package:workmanager/workmanager.dart';
import '../../services/widget_sync.dart';
import '../classroom_sync/classroom_scheduler.dart';
import '../../core/library_store.dart';
import '../../core/platform_bridge.dart';
import 'timetable_repository.dart';

/// Pushes the current reminder plan to the native scheduler. Studli computes
/// the upcoming class times here; the platform side only places alarms, so the
/// background stays simple. Safe to call anywhere — hosts without the Android
/// bridge (tests, desktop) fail silently.
Future<void> syncTimetableReminders(LibraryStore store) async {
  try {
    await refreshTimetableReminders(store);
    await TimetableReminderScheduler.register();
  } catch (_) {
    // Foreground hosts without Android have no native scheduler. The worker
    // calls the throwing entry point below so WorkManager can retry failures.
  }
}

/// Replenishes independently of foreground launches, with a rolling bounded
/// safety horizon for delayed OS work. WorkManager persists this registration at boot.
class TimetableReminderScheduler {
  static const task = 'studli.timetable.refresh';
  static Future<void> register() async {
    await ClassroomScheduler.ensureInitialized();
    await Workmanager().registerPeriodicTask(
      task,
      task,
      frequency: const Duration(hours: 12),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
      backoffPolicy: BackoffPolicy.exponential,
      backoffPolicyDelay: const Duration(minutes: 15),
    );
  }
}

Future<void> refreshTimetableReminders(
  LibraryStore store, {
  bool refreshWidgets = false,
}) async {
  await store.lock.synchronized(() async {
    final repository = TimetableRepository(store);
    await PlatformBridge.timetableReminders(
      enabled: repository.remindersEnabled,
      leadMinutes: repository.leadMinutes,
      reminders: await repository.reminderPayload(),
    );
  });
  if (refreshWidgets) {
    WidgetSync.bind(store);
    try {
      await WidgetSync.flush();
    } finally {
      WidgetSync.unbind(store);
    }
  }
}
