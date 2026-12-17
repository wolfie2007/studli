import 'package:flutter/foundation.dart';
import 'package:workmanager/workmanager.dart';
import '../../services/widget_sync.dart';
import '../classroom_sync/classroom_scheduler.dart';
import '../../core/library_store.dart';
import '../../core/platform_bridge.dart';
import 'timetable_repository.dart';

enum ReminderStatus { unknown, updating, scheduled, failed, refreshFailed }

final _statuses = Expando<ValueNotifier<ReminderStatus>>();
final _requests = Expando<Object>();
ValueListenable<ReminderStatus> reminderStatus(LibraryStore store) =>
    _statuses[store] ??= ValueNotifier(ReminderStatus.unknown);

Future<void> syncTimetableReminders(LibraryStore store) async {
  final status = _statuses[store] ??= ValueNotifier(ReminderStatus.unknown);
  final request = Object();
  _requests[store] = request;
  status.value = ReminderStatus.updating;
  var published = false;
  try {
    await refreshTimetableReminders(store);
    published = true;
    await TimetableReminderScheduler.register();
    if (_requests[store] == request) status.value = ReminderStatus.scheduled;
  } catch (_) {
    if (_requests[store] == request) {
      status.value = published
          ? ReminderStatus.refreshFailed
          : ReminderStatus.failed;
    }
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
    // A foreground/background engine can retain older in-memory preferences.
    // Read the plan's settings under the same ownership as its publication.
    final settings = Map<String, Object?>.unmodifiable(
      await store.value('settings') as Map? ?? {},
    );
    final repository = TimetableRepository(store, reminderSettings: settings);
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
