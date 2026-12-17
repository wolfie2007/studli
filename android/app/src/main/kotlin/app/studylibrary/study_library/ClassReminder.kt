package app.studylibrary.study_library

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.ContentResolver
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.net.Uri
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.edit
import org.json.JSONArray
import org.json.JSONObject

/**
 * Places one alarm per upcoming class and shows a heads-up reminder when it
 * fires. Studli's Dart side expands the timetable into dated occurrences and
 * hands them over as absolute times, so this receiver only schedules and shows
 * — it never repeats the week, parity or override maths.
 */
class ClassReminder : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            ACTION_SNOOZE -> {
                val id = intent.getStringExtra("id") ?: return
                NotificationManagerCompat.from(context).cancel(id.hashCode())
                snooze(context, id)
            }
            ACTION_SKIP -> {
                val id = intent.getStringExtra("id") ?: return
                NotificationManagerCompat.from(context).cancel(id.hashCode())
            }
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED,
            AlarmManager.ACTION_SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED -> restore(context)
            else -> show(context, intent)
        }
    }

    data class Reminder(
        val id: String,
        val at: Long,
        val start: Long,
        val title: String,
        val room: String,
        val lead: Int,
        /**
         * Wall-clock fields: the calendar-day index and the minutes past local
         * midnight. They let the receiver re-resolve the same local time after
         * a timezone or clock change, without waiting for the app to run (TR1).
         */
        val day: Long = -1L,
        val startMin: Int = -1,
        val end: Long = start + 5 * 60_000L,
        val endMin: Int = -1,
        val snoozed: Boolean = false,
    ) {
        /** The same local time, resolved in the phone's current timezone. */
        fun rebased(): Reminder {
            if (day < 0L || startMin < 0) return this
            val millis = wallClockMillis(day, startMin)
            if (millis <= 0L) return this
            val endMillis = if (endMin >= 0) wallClockMillis(day, endMin) else millis + (end - start)
            return copy(at = if (snoozed) millis else millis - lead * 60_000L,
                start = millis, end = endMillis)
        }
    }

    companion object {
        private const val ACTION_FIRE = "app.studylibrary.study_library.CLASS_FIRE"
        private const val ACTION_SNOOZE = "app.studylibrary.study_library.CLASS_SNOOZE"
        private const val ACTION_SKIP = "app.studylibrary.study_library.CLASS_SKIP"
        private const val CHANNEL = "classes-v2"
        private const val PREFS = "studli-classes"
        private const val TEST_ID = 9001

        fun fromMap(item: Map<String, Any>): Reminder? {
            val id = item["id"] as? String ?: return null
            val start = (item["start"] as? Number)?.toLong() ?: return null
            return Reminder(id, (item["at"] as? Number)?.toLong() ?: start, start,
                item["title"] as? String ?: "Class", item["room"] as? String ?: "",
                (item["lead"] as? Number)?.toInt() ?: 15,
                (item["day"] as? Number)?.toLong() ?: -1L,
                (item["startMin"] as? Number)?.toInt() ?: -1,
                (item["end"] as? Number)?.toLong() ?: start + 5 * 60_000L,
                (item["endMin"] as? Number)?.toInt() ?: -1)
        }

        /** Pure reconciliation shared by foreground/headless scheduling. */
        fun reconcile(old: List<Reminder>, incoming: List<Reminder>, now: Long): List<Reminder> =
            incoming.filter { it.end > now }.map { next ->
                val snooze = old.firstOrNull { it.id == next.id && it.snoozed &&
                    it.start == next.start && it.start > now }
                if (snooze != null) next.copy(at = next.start, lead = 0, snoozed = true) else next
            }

        @Synchronized
        private fun snooze(context: Context, id: String) {
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            if (!prefs.getBoolean("enabled", false)) return
            val plan = parse(prefs.getString("reminders", "[]") ?: "[]")
            val original = plan.firstOrNull { it.id == id } ?: return
            if (original.start <= System.currentTimeMillis()) return
            val updated = original.copy(at = original.start, lead = 0, snoozed = true)
            prefs.edit(commit = true) { putString("reminders", encode(plan.map { if (it.id == id) updated else it })) }
            cancelAlarm(context, id)
            schedule(context, updated)
        }

        /** Replaces every planned reminder with [reminders]. */
        @Synchronized
        fun sync(context: Context, enabled: Boolean, lead: Int, reminders: List<Reminder>) {
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val oldReminders = parse(prefs.getString("reminders", "[]") ?: "[]")
            val plan = if (enabled) reconcile(oldReminders, reminders, System.currentTimeMillis()) else emptyList()
            val newIds = plan.map { it.id }.toSet()
            if (!enabled) {
                oldReminders.forEach {
                    cancelAlarm(context, it.id)
                    NotificationManagerCompat.from(context).cancel(it.id.hashCode())
                }
            } else {
                // Cancel pending alarms for removed classes without clearing active status bar notifications.
                oldReminders.filter { it.id !in newIds }.forEach { cancelAlarm(context, it.id) }
            }
            prefs.edit(commit = true) {
                putBoolean("enabled", enabled)
                putInt("lead", lead)
                putString("reminders", encode(plan))
            }
            if (!enabled) return
            channel(context)
            val now = System.currentTimeMillis()
            val failures = plan.count { it.at > now && !schedule(context, it) }
            check(failures == 0) { "Could not schedule $failures class reminders" }
        }

        /**
         * Re-arms the stored plan after a reboot, time change, or app update.
         *
         * The stored times are wall-clock, so a timezone change keeps the class
         * at the same local time instead of keeping the old absolute instant
         * (TR1).
         */
        @Synchronized
        private fun restore(context: Context) {
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            if (!prefs.getBoolean("enabled", false)) return
            val reminders = parse(prefs.getString("reminders", "[]") ?: "[]")
            val now = System.currentTimeMillis()
            reminders.forEach { cancelAlarm(context, it.id) }
            val rebased = reminders.map { it.rebased() }.filter { it.end > now }
            prefs.edit(commit = true) { putString("reminders", encode(rebased)) }
            rebased.filter { it.at > now }.forEach { schedule(context, it) }
        }

        /** The epoch for a calendar day and minute in the phone's current timezone. */
        private fun wallClockMillis(day: Long, startMin: Int): Long = try {
            val local = java.time.LocalDate.ofEpochDay(day)
                .atStartOfDay().plusMinutes(startMin.toLong())
            local.atZone(java.time.ZoneId.systemDefault()).toInstant().toEpochMilli()
        } catch (_: Exception) {
            0L
        }

        /** Plays the reminder chime and heads-up once so the owner can check it. Returns true if delivered. */
        fun test(context: Context): Boolean {
            if (!notificationsEnabled(context)) return false
            channel(context)
            val open = PendingIntent.getActivity(
                context, TEST_ID, Intent(context, MainActivity::class.java),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            val build = NotificationCompat.Builder(context, CHANNEL)
                .setSmallIcon(R.drawable.studli_notification)
                .setContentTitle("Test reminder")
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
                .setCategory(NotificationCompat.CATEGORY_EVENT)
                .setContentIntent(open)
                .setAutoCancel(true)
            return try {
                NotificationManagerCompat.from(context).notify(TEST_ID, build.build())
                true
            } catch (_: SecurityException) {
                false
            } catch (_: Exception) {
                false
            }
        }

        fun notificationsEnabled(context: Context): Boolean {
            channel(context)
            val manager = context.getSystemService(NotificationManager::class.java) ?: return false
            return NotificationManagerCompat.from(context).areNotificationsEnabled() &&
                manager.getNotificationChannel(CHANNEL)?.importance != NotificationManager.IMPORTANCE_NONE
        }

        fun timingText(start: Long, end: Long, now: Long): String? {
            if (now >= end || start <= 0L) return null
            val remaining = start - now
            return if (remaining > 0) "Starts in ${(remaining + 59_999L) / 60_000L} min"
                else if (-remaining < 60_000L) "Starting now"
                else "Started ${-remaining / 60_000L} min ago"
        }

        private fun schedule(context: Context, reminder: Reminder): Boolean {
            val alarm = context.getSystemService(AlarmManager::class.java) ?: return false
            val pending = fire(context, reminder)
            try {
                if (Build.VERSION.SDK_INT >= 31 && !alarm.canScheduleExactAlarms()) {
                    alarm.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, reminder.at, pending)
                } else {
                    alarm.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, reminder.at, pending)
                }
            } catch (_: SecurityException) {
                try {
                    alarm.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, reminder.at, pending)
                } catch (_: Exception) { return false }
            } catch (_: Exception) { return false }
            return true
        }

        private fun cancelAlarm(context: Context, id: String) {
            val alarm = context.getSystemService(AlarmManager::class.java) ?: return
            val pending = PendingIntent.getBroadcast(
                context, id.hashCode(),
                Intent(context, ClassReminder::class.java).setAction(ACTION_FIRE).putExtra("id", id),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            alarm.cancel(pending)
            pending.cancel()
        }

        private fun show(context: Context, intent: Intent) {
            val id = intent.getStringExtra("id") ?: return
            if (!notificationsEnabled(context)) return
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            if (!prefs.getBoolean("enabled", false)) return
            val reminder = parse(prefs.getString("reminders", "[]") ?: "[]").firstOrNull { it.id == id } ?: return
            val now = System.currentTimeMillis()
            val title = reminder.title
            val room = reminder.room
            val start = reminder.start
            channel(context)
            val whenText = timingText(start, reminder.end, now) ?: return
            val text = if (room.isBlank()) whenText else "$whenText · $room"
            val open = PendingIntent.getActivity(
                context, id.hashCode() + 3, Intent(context, MainActivity::class.java),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            val snooze = PendingIntent.getBroadcast(
                context, id.hashCode() + 1,
                Intent(context, ClassReminder::class.java).setAction(ACTION_SNOOZE)
                    .putExtra("id", id).putExtra("start", start)
                    .putExtra("title", title).putExtra("room", room),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            val skip = PendingIntent.getBroadcast(
                context, id.hashCode() + 2,
                Intent(context, ClassReminder::class.java).setAction(ACTION_SKIP).putExtra("id", id),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            val build = NotificationCompat.Builder(context, CHANNEL)
                .setSmallIcon(R.drawable.studli_notification)
                .setContentTitle(title)
                .setContentText(text)
                .setStyle(NotificationCompat.BigTextStyle().bigText(text))
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
                .setCategory(NotificationCompat.CATEGORY_EVENT)
                .setContentIntent(open)
                .addAction(0, "Skip", skip)
                .setAutoCancel(true)
            if (start > now) build.addAction(0, "Remind at start", snooze)
            try {
                NotificationManagerCompat.from(context).notify(id.hashCode(), build.build())
            } catch (_: SecurityException) {
            } catch (_: Exception) {
            }
        }

        private fun fire(context: Context, reminder: Reminder) = PendingIntent.getBroadcast(
            context, reminder.id.hashCode(),
            Intent(context, ClassReminder::class.java)
                .setAction(ACTION_FIRE)
                .putExtra("id", reminder.id)
                .putExtra("title", reminder.title)
                .putExtra("room", reminder.room)
                .putExtra("lead", reminder.lead)
                .putExtra("start", reminder.start),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        private fun channel(context: Context) {
            val manager = context.getSystemService(NotificationManager::class.java) ?: return
            try {
                // Remove legacy channel if present to clean up user notification preferences
                if (manager.getNotificationChannel("classes-v1") != null) {
                    manager.deleteNotificationChannel("classes-v1")
                }
            } catch (_: Exception) {}
            if (manager.getNotificationChannel(CHANNEL) != null) return
            val channel = NotificationChannel(CHANNEL, "Class reminders", NotificationManager.IMPORTANCE_HIGH).apply {
                description = "A heads-up a few minutes before each class."
                val soundUri = Uri.parse("${ContentResolver.SCHEME_ANDROID_RESOURCE}://${context.packageName}/raw/studli_chime")
                setSound(
                    soundUri,
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_NOTIFICATION_EVENT)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build(),
                )
                enableVibration(true)
                setShowBadge(true)
                lockscreenVisibility = NotificationCompat.VISIBILITY_PUBLIC
            }
            manager.createNotificationChannel(channel)
        }

        private fun encode(reminders: List<Reminder>): String {
            val array = JSONArray()
            reminders.forEach { reminder ->
                array.put(
                    JSONObject()
                        .put("id", reminder.id)
                        .put("at", reminder.at)
                        .put("start", reminder.start)
                        .put("day", reminder.day)
                        .put("startMin", reminder.startMin)
                        .put("end", reminder.end)
                        .put("endMin", reminder.endMin)
                        .put("snoozed", reminder.snoozed)
                        .put("title", reminder.title)
                        .put("room", reminder.room)
                        .put("lead", reminder.lead),
                )
            }
            return array.toString()
        }

        private fun parse(json: String): List<Reminder> = try {
            val array = JSONArray(json)
            (0 until array.length()).mapNotNull { index ->
                val item = array.optJSONObject(index) ?: return@mapNotNull null
                val id = item.optString("id")
                if (id.isEmpty()) return@mapNotNull null
                Reminder(
                    id = id,
                    at = item.optLong("at"),
                    start = item.optLong("start"),
                    title = item.optString("title"),
                    room = item.optString("room"),
                    lead = item.optInt("lead"),
                    day = item.optLong("day", -1L),
                    startMin = item.optInt("startMin", -1),
                    end = item.optLong("end", item.optLong("start") + 5 * 60_000L),
                    endMin = item.optInt("endMin", -1),
                    snoozed = item.optBoolean("snoozed", false),
                )
            }
        } catch (_: Exception) {
            emptyList()
        }
    }
}
