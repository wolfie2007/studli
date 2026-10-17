package app.studylibrary.study_library.widgets

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.util.Log

object BoundaryScheduler {
    private const val RC = 7001

    fun reschedule(ctx: Context) {
        val am = ctx.getSystemService(AlarmManager::class.java) ?: return
        val pi = pending(ctx)
        val snap = runCatching { WidgetSnapshot.read(ctx) }.getOrDefault(WidgetSnapshot.EMPTY)
        val next = WidgetLogic.nextBoundary(snap, WidgetClock.now())
        if (next == null || !anyWidgetPlaced(ctx)) {
            try {
                am.cancel(pi)
            } catch (_: Throwable) {}
            return
        }
        try {
            am.setAndAllowWhileIdle(AlarmManager.RTC, next.toInstant().toEpochMilli(), pi)
        } catch (t: Throwable) {
            Log.w("StudliWidget", "Could not set boundary alarm", t)
        }
    }

    fun rescheduleOrCancel(ctx: Context) = reschedule(ctx)

    private fun pending(ctx: Context): PendingIntent = PendingIntent.getBroadcast(
        ctx,
        RC,
        Intent(ctx, StudliWidgetRefreshReceiver::class.java).setAction(StudliWidgetRefreshReceiver.TICK),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )

    fun anyWidgetPlaced(ctx: Context): Boolean {
        val mgr = AppWidgetManager.getInstance(ctx)
        return WidgetUpdater.providers.any {
            mgr.getAppWidgetIds(ComponentName(ctx, it)).isNotEmpty()
        }
    }
}
