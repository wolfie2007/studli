package app.studylibrary.study_library.widgets

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.os.Bundle

abstract class StudliWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, mgr: AppWidgetManager, ids: IntArray) {
        WidgetUpdater.update(context, javaClass, ids)
        BoundaryScheduler.reschedule(context)
    }

    override fun onAppWidgetOptionsChanged(context: Context, mgr: AppWidgetManager, id: Int, newOptions: Bundle) {
        WidgetUpdater.update(context, javaClass, intArrayOf(id))
    }

    override fun onEnabled(context: Context) {
        BoundaryScheduler.reschedule(context)
    }

    override fun onDisabled(context: Context) {
        BoundaryScheduler.rescheduleOrCancel(context)
    }

    override fun onRestored(context: Context, oldIds: IntArray, newIds: IntArray) {
        WidgetUpdater.update(context, javaClass, newIds)
    }
}

class ExamCountdownProvider : StudliWidgetProvider()
class NextClassProvider : StudliWidgetProvider()
class ContinueReadingProvider : StudliWidgetProvider()
class SearchQuickAddProvider : StudliWidgetProvider()
class FavoritesShelfProvider : StudliWidgetProvider()
