import '../../core/library_store.dart';
import '../../core/platform_bridge.dart';
import 'timetable_repository.dart';

/// Pushes the current reminder plan to the native scheduler. Studli computes
/// the upcoming class times here; the platform side only places alarms, so the
/// background stays simple. Safe to call anywhere — hosts without the Android
/// bridge (tests, desktop) fail silently.
Future<void> syncTimetableReminders(LibraryStore store) async {
  final repository = TimetableRepository(store);
  try {
    await PlatformBridge.timetableReminders(
      enabled: repository.remindersEnabled,
      leadMinutes: repository.leadMinutes,
      reminders: await repository.reminderPayload(),
    );
  } catch (_) {
    /* No native bridge on this host. */
  }
}
