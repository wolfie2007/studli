package app.studylibrary.study_library.widgets

import android.appwidget.AppWidgetManager
import android.content.Context
import android.os.Build
import android.os.Bundle
import android.util.SizeF
import android.widget.RemoteViews
import app.studylibrary.study_library.R
import java.time.ZonedDateTime

object SearchQuickAddRenderer : WidgetRenderer {

    override fun render(
        ctx: Context,
        appWidgetId: Int,
        options: Bundle,
        snap: WidgetSnapshot,
        now: ZonedDateTime,
    ): RemoteViews {
        val searchPi = DeepLinks.tap(ctx, "studli://app/search")
        val newNotePi = DeepLinks.tap(ctx, "studli://app/notes/new")
        val addFilesPi = DeepLinks.tap(ctx, "studli://app/files/add")
        val libraryPi = DeepLinks.tap(ctx, "studli://app/library")

        fun build4x1(): RemoteViews {
            return RemoteViews(ctx.packageName, R.layout.widget_search_4x1).apply {
                setOnClickPendingIntent(R.id.widget_search_bar, searchPi)
                setOnClickPendingIntent(R.id.widget_btn_new_note, newNotePi)
                setOnClickPendingIntent(R.id.widget_btn_add_files, addFilesPi)
                snap.labels["search_everything"]?.let {
                    setTextViewText(R.id.widget_search_text, it)
                }
            }
        }

        fun buildNarrow(): RemoteViews {
            return RemoteViews(ctx.packageName, R.layout.widget_search_narrow).apply {
                setOnClickPendingIntent(R.id.widget_search_bar, searchPi)
                setOnClickPendingIntent(R.id.widget_btn_new_note, newNotePi)
                setOnClickPendingIntent(R.id.widget_btn_add_files, addFilesPi)
                snap.labels["search"]?.let {
                    setTextViewText(R.id.widget_search_text, it)
                }
            }
        }

        fun build4x2(): RemoteViews {
            return RemoteViews(ctx.packageName, R.layout.widget_search_4x2).apply {
                setOnClickPendingIntent(R.id.widget_search_bar, searchPi)
                setOnClickPendingIntent(R.id.widget_tile_new_note, newNotePi)
                setOnClickPendingIntent(R.id.widget_tile_add_files, addFilesPi)
                setOnClickPendingIntent(R.id.widget_tile_library, libraryPi)
                snap.labels["search_everything"]?.let {
                    setTextViewText(R.id.widget_search_text, it)
                }
                snap.labels["new_note"]?.let {
                    setTextViewText(R.id.widget_label_new_note, it)
                }
                snap.labels["add_files"]?.let {
                    setTextViewText(R.id.widget_label_add_files, it)
                }
                snap.labels["library"]?.let {
                    setTextViewText(R.id.widget_label_library, it)
                }
            }
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val viewsMap = mapOf(
                SizeF(180f, 56f) to buildNarrow(),
                SizeF(270f, 56f) to build4x1(),
                SizeF(270f, 120f) to build4x2()
            )
            return RemoteViews(viewsMap)
        }

        val minHeight = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 0)
        val minWidth = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 0)
        return when {
            minHeight >= 110 -> build4x2()
            minWidth in 1..260 -> buildNarrow()
            else -> build4x1()
        }
    }

    override fun empty(ctx: Context, snap: WidgetSnapshot): RemoteViews {
        return RemoteViews(ctx.packageName, R.layout.widget_search_4x1).apply {
            setOnClickPendingIntent(R.id.widget_search_bar, DeepLinks.tap(ctx, "studli://app/search"))
            setOnClickPendingIntent(R.id.widget_btn_new_note, DeepLinks.tap(ctx, "studli://app/notes/new"))
            setOnClickPendingIntent(R.id.widget_btn_add_files, DeepLinks.tap(ctx, "studli://app/files/add"))
        }
    }
}
