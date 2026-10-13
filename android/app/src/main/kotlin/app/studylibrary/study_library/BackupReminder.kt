package app.studylibrary.study_library

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.edit

class BackupReminder : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val rhythm = context.getSharedPreferences("studli-reminder", Context.MODE_PRIVATE).getString("rhythm", "off") ?: "off"
        if (rhythm == "off") return
        if (intent.action != Intent.ACTION_BOOT_COMPLETED && NotificationManagerCompat.from(context).areNotificationsEnabled()) {
            val manager = context.getSystemService(NotificationManager::class.java)
            manager.createNotificationChannel(NotificationChannel("backup", "Local backup reminders", NotificationManager.IMPORTANCE_DEFAULT))
            val open = PendingIntent.getActivity(context, 81, Intent(context, MainActivity::class.java).putExtra("backupReminder", true), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            try {
                manager.notify(81, NotificationCompat.Builder(context, "backup")
                    .setSmallIcon(R.drawable.studli_notification).setContentTitle("Studli · Backup reminder")
                    .setContentText("Make a fresh local copy of your study shelf when you have a moment.")
                    .setStyle(NotificationCompat.BigTextStyle().bigText("Make a fresh local copy of your study shelf when you have a moment."))
                    .setContentIntent(open).setAutoCancel(true).build())
            } catch (_: SecurityException) { }
        }
        schedule(context, rhythm)
    }
    companion object {
        fun schedule(context: Context, rhythm: String) {
            context.getSharedPreferences("studli-reminder", Context.MODE_PRIVATE).edit { putString("rhythm", rhythm) }
            val alarm = context.getSystemService(AlarmManager::class.java)
            val pending = PendingIntent.getBroadcast(context, 81, Intent(context, BackupReminder::class.java), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            alarm.cancel(pending)
            if (rhythm == "off") return
            val days = if (rhythm == "weekly") 7L else 30L
            alarm.set(AlarmManager.RTC, System.currentTimeMillis() + days * 86400000, pending)
        }
    }
}
