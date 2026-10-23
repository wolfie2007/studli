package app.studylibrary.study_library.widgets

import android.appwidget.AppWidgetManager
import android.content.Context
import android.os.Build
import android.os.Bundle
import android.util.SizeF
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import androidx.core.content.ContextCompat
import app.studylibrary.study_library.R
import java.time.ZonedDateTime

object ContinueReadingRenderer : WidgetRenderer {

    override fun render(
        ctx: Context,
        appWidgetId: Int,
        options: Bundle,
        snap: WidgetSnapshot,
        now: ZonedDateTime,
    ): RemoteViews {
        if (snap.recent.isEmpty()) {
            return empty(ctx, snap)
        }

        val primary = snap.recent.first()
        val secondary = snap.recent.getOrNull(1)

        fun spineDrawable(colorId: String): Int {
            return when (colorId.lowercase()) {
                "orange" -> R.drawable.widget_book_spine_orange
                "charcoal", "ink" -> R.drawable.widget_book_spine_charcoal
                else -> R.drawable.widget_book_spine_white
            }
        }

        fun spineTextColor(colorId: String): Int {
            return when (colorId.lowercase()) {
                "charcoal", "ink" -> ContextCompat.getColor(ctx, R.color.widget_book_dark_text)
                else -> ContextCompat.getColor(ctx, R.color.widget_book_light_text)
            }
        }

        fun build4x1(): RemoteViews {
            val views = RemoteViews(ctx.packageName, R.layout.widget_reading_4x1)
            val libPi = DeepLinks.tap(ctx, "studli://app/library")
            views.setOnClickPendingIntent(android.R.id.background, libPi)

            views.setTextViewText(R.id.widget_reading_subject, primary.subject.ifBlank { "CONTINUE READING" })
            views.setTextViewText(R.id.widget_reading_title, primary.title)

            val progressText = if (primary.total > 0) "p. ${primary.page} / ${primary.total}" else "p. ${primary.page}"
            views.setTextViewText(R.id.widget_reading_progress_text, progressText)

            val spineRes = spineDrawable(primary.colorId)
            val textColor = spineTextColor(primary.colorId)
            views.setInt(R.id.widget_reading_book, "setBackgroundResource", spineRes)
            views.setTextColor(R.id.widget_reading_title, textColor)
            views.setTextColor(R.id.widget_reading_progress_text, textColor)

            val pi = DeepLinks.tap(ctx, "studli://app/file/${primary.fileId}?page=${primary.page}")
            views.setOnClickPendingIntent(R.id.widget_reading_book, pi)

            val progress = WidgetLogic.bookmarkProgress(primary.page, primary.total)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val marginDp = 20f + (progress * 180f)
                views.setViewLayoutMargin(R.id.widget_reading_bookmark, RemoteViews.MARGIN_LEFT, marginDp, TypedValue.COMPLEX_UNIT_DIP)
            }

            return views
        }

        fun build4x2(): RemoteViews {
            val views = RemoteViews(ctx.packageName, R.layout.widget_reading_4x2)
            val libPi = DeepLinks.tap(ctx, "studli://app/library")
            views.setOnClickPendingIntent(android.R.id.background, libPi)

            // Book 1
            views.setTextViewText(R.id.widget_reading_subject1, primary.subject.ifBlank { "CONTINUE READING" })
            views.setTextViewText(R.id.widget_reading_title1, primary.title)
            val progressText1 = if (primary.total > 0) "p. ${primary.page} / ${primary.total}" else "p. ${primary.page}"
            views.setTextViewText(R.id.widget_reading_progress_text1, progressText1)

            val spineRes1 = spineDrawable(primary.colorId)
            val textColor1 = spineTextColor(primary.colorId)
            views.setInt(R.id.widget_reading_book1, "setBackgroundResource", spineRes1)
            views.setTextColor(R.id.widget_reading_title1, textColor1)
            views.setTextColor(R.id.widget_reading_progress_text1, textColor1)

            val pi1 = DeepLinks.tap(ctx, "studli://app/file/${primary.fileId}?page=${primary.page}")
            views.setOnClickPendingIntent(R.id.widget_reading_book1, pi1)

            val progress1 = WidgetLogic.bookmarkProgress(primary.page, primary.total)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val marginDp1 = 20f + (progress1 * 180f)
                views.setViewLayoutMargin(R.id.widget_reading_bookmark1, RemoteViews.MARGIN_LEFT, marginDp1, TypedValue.COMPLEX_UNIT_DIP)
            }

            // Book 2 (if present)
            if (secondary != null) {
                views.setViewVisibility(R.id.widget_reading_entry2, View.VISIBLE)
                views.setTextViewText(R.id.widget_reading_subject2, secondary.subject)
                views.setTextViewText(R.id.widget_reading_title2, secondary.title)
                val progressText2 = if (secondary.total > 0) "p. ${secondary.page} / ${secondary.total}" else "p. ${secondary.page}"
                views.setTextViewText(R.id.widget_reading_progress_text2, progressText2)

                val spineRes2 = spineDrawable(secondary.colorId)
                val textColor2 = spineTextColor(secondary.colorId)
                views.setInt(R.id.widget_reading_book2, "setBackgroundResource", spineRes2)
                views.setTextColor(R.id.widget_reading_title2, textColor2)
                views.setTextColor(R.id.widget_reading_progress_text2, textColor2)

                val pi2 = DeepLinks.tap(ctx, "studli://app/file/${secondary.fileId}?page=${secondary.page}")
                views.setOnClickPendingIntent(R.id.widget_reading_book2, pi2)

                val progress2 = WidgetLogic.bookmarkProgress(secondary.page, secondary.total)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    val marginDp2 = 20f + (progress2 * 180f)
                    views.setViewLayoutMargin(R.id.widget_reading_bookmark2, RemoteViews.MARGIN_LEFT, marginDp2, TypedValue.COMPLEX_UNIT_DIP)
                }
            } else {
                views.setViewVisibility(R.id.widget_reading_entry2, View.GONE)
            }

            return views
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            return RemoteViews(
                mapOf(
                    SizeF(250f, 60f) to build4x1(),
                    SizeF(250f, 130f) to build4x2(),
                )
            )
        }

        val minHeight = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 0)
        return if (minHeight >= 110) build4x2() else build4x1()
    }

    override fun empty(ctx: Context, snap: WidgetSnapshot): RemoteViews {
        val libraryPi = DeepLinks.tap(ctx, "studli://app/library")
        return RemoteViews(ctx.packageName, R.layout.widget_reading_empty).apply {
            setOnClickPendingIntent(android.R.id.background, libraryPi)
        }
    }
}
