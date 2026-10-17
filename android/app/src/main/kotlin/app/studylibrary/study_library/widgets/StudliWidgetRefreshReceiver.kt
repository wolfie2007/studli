package app.studylibrary.study_library.widgets

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class StudliWidgetRefreshReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        val result = goAsync()
        Thread {
            try {
                WidgetUpdater.updateAll(ctx.applicationContext)
                BoundaryScheduler.reschedule(ctx.applicationContext)
            } finally {
                result.finish()
            }
        }.start()
    }

    companion object {
        const val TICK = "app.studylibrary.study_library.widgets.TICK"
    }
}
