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
                val start = intent.getLongExtra("start", 0L)
                val title = intent.getStringExtra("title") ?: return
                val room = intent.getStringExtra("room").orEmpty()
                NotificationManagerCompat.from(context).cancel(id.hashCode())
                cancelAlarm(context, id)
                if (start > System.currentTimeMillis()) {
                    schedule(context, Reminder(id, start, start, title, room, 0))
                }
            }
            ACTION_SKIP -> {
                val id = intent.getStringExtra("id") ?: return
                NotificationManagerCompat.from(context).cancel(id.hashCode())
            }
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED -> restore(context)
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
    ) {
        /** The same local time, resolved in the phone's current timezone. */
        fun rebased(): Reminder {
            if (day < 0L || startMin < 0) return this
            val millis = wallClockMillis(day, startMin)
            if (millis <= 0L) return this
            return copy(at = millis - lead * 60_000L, start = millis)
        }
    }

    companion object {
        private const val ACTION_FIRE = "app.studylibrary.study_library.CLASS_FIRE"
        private const val ACTION_SNOOZE = "app.studylibrary.study_library.CLASS_SNOOZE"
        private const val ACTION_SKIP = "app.studylibrary.study_library.CLASS_SKIP"
        private const val CHANNEL = "classes-v2"
        private const val PREFS = "studli-classes"
        private const val TEST_ID = 9001

        /** Replaces every planned reminder with [reminders]. */
        @Synchronized
        fun sync(context: Context, enabled: Boolean, lead: Int, reminders: List<Reminder>) {
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val oldReminders = parse(prefs.getString("reminders", "[]") ?: "[]")
            val newIds = reminders.map { it.id }.toSet()
            if (!enabled) {
                oldReminders.forEach {
                    cancelAlarm(context, it.id)
                    NotificationManagerCompat.from(context).cancel(it.id.hashCode())
                }
            } else {
                // Cancel pending alarms for removed classes without clearing active status bar notifications.
                oldReminders.filter { it.id !in newIds }.forEach { cancelAlarm(context, it.id) }
            }
            prefs.edit {
                putBoolean("enabled", enabled)
                putInt("lead", lead)
                putString("reminders", encode(reminders))
            }
            if (!enabled) return
            channel(context)
            val now = System.currentTimeMillis()
            reminders.filter { it.at > now }.forEach { schedule(context, it) }
        }

        /**
         * Re-arms the stored plan after a reboot, time change, or app update.
         *
         * The stored times are wall-clock, so a timezone change keeps the class
         * at the same local time instead of keeping the old absolute instant
         * (TR1).
         */
        private fun restore(context: Context) {
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            if (!prefs.getBoolean("enabled", false)) return
            val reminders = parse(prefs.getString("reminders", "[]") ?: "[]")
            val now = System.currentTimeMillis()
            reminders.map { it.rebased() }.filter { it.at > now }.forEach { schedule(context, it) }
        }

        /** The epoch for a calendar day and minute in the phone's current timezone. */
        private fun wallClockMillis(day: Long, startMin: Int): Long = try {
            val local = java.time.LocalDate.ofEpochDay(day)
                .atTime(startMin / 60, startMin % 60)
            local.atZone(java.time.ZoneId.systemDefault()).toInstant().toEpochMilli()
        } catch (_: Exception) {
            0L
        }

        /** Plays the reminder chime and heads-up once so the owner can check it. Returns true if delivered. */
        fun test(context: Context): Boolean {
            if (!NotificationManagerCompat.from(context).areNotificationsEnabled()) return false
            channel(context)
            val open = PendingIntent.getActivity(
                context, TEST_ID, Intent(context, MainActivity::class.java),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            val build = NotificationCompat.Builder(context, CHANNEL)
                .setSmallIcon(R.drawable.studli_notification)
                .setContentTitle("Class reminders are on")
                .setContentText("You'll hear this chime a few minutes before each class.")
                .setStyle(NotificationCompat.BigTextStyle().bigText("You'll hear this chime a few minutes before each class."))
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

        private fun schedule(context: Context, reminder: Reminder) {
            val alarm = context.getSystemService(AlarmManager::class.java) ?: return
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
                } catch (_: Exception) {}
            } catch (_: Exception) {}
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
            if (!NotificationManagerCompat.from(context).areNotificationsEnabled()) return
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            if (!prefs.getBoolean("enabled", false) || parse(prefs.getString("reminders", "[]") ?: "[]").none { it.id == id }) return
            val title = intent.getStringExtra("title") ?: "Class"
            val room = intent.getStringExtra("room").orEmpty()
            val lead = intent.getIntExtra("lead", 0)
            val start = intent.getLongExtra("start", 0L)
            channel(context)
            val whenText = if (lead > 0) "Starts in $lead min" else "Starting now"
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
                .addAction(0, "Remind at start", snooze)
                .addAction(0, "Skip", skip)
                .setAutoCancel(true)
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
                )
            }
        } catch (_: Exception) {
            emptyList()
        }
    }
}
