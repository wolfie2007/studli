package app.studylibrary.study_library.widgets

import android.appwidget.AppWidgetManager
import android.content.Context
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import app.studylibrary.study_library.R
import java.time.ZonedDateTime

object NextClassRenderer : WidgetRenderer {

    private const val COMPACT_MAX_HEIGHT_DP = 109

    override fun render(
        ctx: Context,
        appWidgetId: Int,
        options: Bundle,
        snap: WidgetSnapshot,
        now: ZonedDateTime,
    ): RemoteViews {
        val state = WidgetLogic.resolveClassState(if (now.toInstant().toEpochMilli() > snap.validThrough) emptyList() else snap.classes, snap.classExceptions, now)
        val compact = isCompact(options)
        if (state is ClassState.NoTimetable) {
            return empty(ctx, options, snap)
        }

        val timetablePi = DeepLinks.tap(ctx, "studli://app/timetable")
        val layout = if (compact) R.layout.widget_class_4x1 else R.layout.widget_class_4x2
        val views = RemoteViews(ctx.packageName, layout)
        views.setOnClickPendingIntent(android.R.id.background, timetablePi)

        when (state) {
            is ClassState.InProgress -> {
                views.setViewVisibility(R.id.widget_class_check_circle, View.GONE)
                views.setViewVisibility(R.id.widget_class_progress, View.VISIBLE)
                views.setViewVisibility(R.id.widget_class_center_text, View.VISIBLE)

                // Ink ring during class
                views.setProgressBar(R.id.widget_class_progress, 100, 100, false)
                views.setTextViewText(R.id.widget_class_ring_numeral, state.minutesRemaining.toString())
                views.setTextViewText(R.id.widget_class_ring_unit, snap.labels["min"] ?: ctx.getString(R.string.widget_min))

                val nowLabel = snap.labels["now"] ?: ctx.getString(R.string.widget_now)
                views.setTextViewText(R.id.widget_class_status, nowLabel)
                views.setTextViewText(R.id.widget_class_title, state.entry.subject)

                val roomPart = if (state.entry.room.isNotBlank()) "${state.entry.room} · " else ""
                views.setTextViewText(R.id.widget_class_meta, "${roomPart}until ${state.entry.end}")

                if (state.nextAfter != null) {
                    val thenLabel = snap.labels["then"] ?: ctx.getString(R.string.widget_then)
                    setBanner(views, compact, "$thenLabel  ${state.nextAfter.subject} · ${state.nextAfter.start}")
                } else {
                    setBanner(views, compact, snap.labels["last_class_today"] ?: ctx.getString(R.string.widget_last_class_today))
                }
            }

            is ClassState.Upcoming -> {
                views.setViewVisibility(R.id.widget_class_check_circle, View.GONE)
                views.setViewVisibility(R.id.widget_class_progress, View.VISIBLE)
                views.setViewVisibility(R.id.widget_class_center_text, View.VISIBLE)

                val mins = state.minutesUntil
                if (mins <= 60) {
                    // Active countdown window: filling ring
                    val progressPercent = ((60 - mins).toFloat() / 60f * 100f).toInt().coerceIn(0, 100)
                    views.setProgressBar(R.id.widget_class_progress, 100, progressPercent, false)
                    views.setTextViewText(R.id.widget_class_ring_numeral, mins.toString())
                    views.setTextViewText(R.id.widget_class_ring_unit, snap.labels["min"] ?: ctx.getString(R.string.widget_min))
                } else {
                    // > 60 min: empty ring
                    views.setProgressBar(R.id.widget_class_progress, 100, 0, false)
                    val hours = mins / 60
                    if (hours > 0) {
                        views.setTextViewText(R.id.widget_class_ring_numeral, hours.toString())
                        val hUnit = if (hours == 1L) {
                            snap.labels["hour"] ?: ctx.getString(R.string.widget_hour)
                        } else {
                            snap.labels["hours"] ?: ctx.getString(R.string.widget_hours)
                        }
                        views.setTextViewText(R.id.widget_class_ring_unit, hUnit)
                    } else {
                        views.setTextViewText(R.id.widget_class_ring_numeral, mins.toString())
                        views.setTextViewText(R.id.widget_class_ring_unit, snap.labels["min"] ?: ctx.getString(R.string.widget_min))
                    }
                }

                val statusText = if (state.isToday) {
                    snap.labels["next_class"] ?: ctx.getString(R.string.widget_next_class)
                } else {
                    snap.labels["tomorrow"] ?: ctx.getString(R.string.widget_tomorrow)
                }
                views.setTextViewText(R.id.widget_class_status, statusText)
                views.setTextViewText(R.id.widget_class_title, state.entry.subject)

                val roomPart = if (state.entry.room.isNotBlank()) "${state.entry.room} · " else ""
                views.setTextViewText(R.id.widget_class_meta, "$roomPart${state.entry.start} – ${state.entry.end}")

                if (state.nextAfter != null) {
                    val thenLabel = snap.labels["then"] ?: ctx.getString(R.string.widget_then)
                    setBanner(views, compact, "$thenLabel  ${state.nextAfter.subject} · ${state.nextAfter.start}")
                } else {
                    setBanner(views, compact, snap.labels["last_class_today"] ?: ctx.getString(R.string.widget_last_class_today))
                }
            }

            is ClassState.DoneForToday -> {
                views.setViewVisibility(R.id.widget_class_check_circle, View.VISIBLE)
                views.setViewVisibility(R.id.widget_class_progress, View.GONE)
                views.setViewVisibility(R.id.widget_class_center_text, View.GONE)
                val doneLabel = snap.labels["done_for_today"] ?: ctx.getString(R.string.widget_done_for_today)

                if (state.nextClass != null) {
                    val tomorrowLabel = state.nextClassDate?.dayOfWeek?.getDisplayName(java.time.format.TextStyle.FULL, java.util.Locale.getDefault()) ?: "Next class"
                    views.setTextViewText(R.id.widget_class_status, tomorrowLabel)
                    views.setTextViewText(R.id.widget_class_title, state.nextClass.subject)

                    val roomPart = if (state.nextClass.room.isNotBlank()) "${state.nextClass.room} · " else ""
                    views.setTextViewText(R.id.widget_class_meta, "$roomPart${state.nextClass.start} – ${state.nextClass.end}")
                    setBanner(views, compact, doneLabel)
                } else if (compact) {
                    views.setTextViewText(R.id.widget_class_status, "")
                    views.setTextViewText(R.id.widget_class_title, doneLabel)
                    views.setTextViewText(R.id.widget_class_meta, "")
                } else {
                    views.setTextViewText(R.id.widget_class_status, doneLabel)
                    views.setTextViewText(R.id.widget_class_title, doneLabel)
                    views.setTextViewText(R.id.widget_class_meta, "")
                    views.setTextViewText(R.id.widget_class_banner_text, "")
                }
            }

            ClassState.NoTimetable -> {}
        }

        return views
    }

    private fun setBanner(views: RemoteViews, compact: Boolean, text: String) {
        if (!compact) {
            views.setTextViewText(R.id.widget_class_banner_text, text)
        }
    }

    private fun isCompact(options: Bundle): Boolean {
        val minHeight = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 0)
        return minHeight in 1..COMPACT_MAX_HEIGHT_DP
    }

    override fun empty(ctx: Context, snap: WidgetSnapshot): RemoteViews = empty(ctx, Bundle(), snap)

    override fun empty(ctx: Context, options: Bundle, snap: WidgetSnapshot): RemoteViews {
        val emptyPi = DeepLinks.tap(ctx, "studli://app/timetable")
        val layout = if (isCompact(options)) R.layout.widget_class_empty_4x1 else R.layout.widget_class_empty
        return RemoteViews(ctx.packageName, layout).apply {
            setOnClickPendingIntent(android.R.id.background, emptyPi)
        }
    }
}
