package app.studylibrary.study_library.widgets

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.util.Log

object WidgetUpdater {
    val providers = listOf(
        ExamCountdownProvider::class.java,
        NextClassProvider::class.java,
        ContinueReadingProvider::class.java,
        SearchQuickAddProvider::class.java,
        FavoritesShelfProvider::class.java,
    )

    fun updateAll(ctx: Context) = providers.forEach { update(ctx, it, null) }

    fun update(ctx: Context, cls: Class<*>, ids: IntArray?) {
        val mgr = AppWidgetManager.getInstance(ctx) ?: return
        val targets = ids ?: mgr.getAppWidgetIds(ComponentName(ctx, cls))
        if (targets.isEmpty()) return
        val snap = runCatching { WidgetSnapshot.read(ctx) }.getOrDefault(WidgetSnapshot.EMPTY)
        val now = WidgetClock.now()
        for (id in targets) {
            val views = try {
                Renderers.forProvider(cls).render(ctx, id, mgr.getAppWidgetOptions(id), snap, now)
            } catch (t: Throwable) {
                Log.w("StudliWidget", "render failed for $cls", t)
                Renderers.forProvider(cls).empty(ctx, mgr.getAppWidgetOptions(id), snap)
            }
            mgr.updateAppWidget(id, views)
        }
    }
}
