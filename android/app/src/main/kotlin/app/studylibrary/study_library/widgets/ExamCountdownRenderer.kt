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
import java.time.LocalDate
import java.time.ZonedDateTime

object ExamCountdownRenderer : WidgetRenderer {

    override fun render(
        ctx: Context,
        appWidgetId: Int,
        options: Bundle,
        snap: WidgetSnapshot,
        now: ZonedDateTime,
    ): RemoteViews {
        val today = now.toLocalDate()
        val upcoming = WidgetLogic.upcomingExams(snap.exams, today)
        val primary = upcoming.firstOrNull() ?: return empty(ctx, snap)
        val primaryDate = WidgetLogic.parseLocalDate(primary.date) ?: return empty(ctx, snap)
        val daysLeft = WidgetLogic.daysBetween(today, primaryDate)

        val accentColor = ContextCompat.getColor(ctx, R.color.widget_accent)
        val inkColor = ContextCompat.getColor(ctx, R.color.widget_ink)
        val primaryPi = DeepLinks.tap(ctx, "studli://app/exam/${primary.id}")

        fun formatExamDateTime(date: LocalDate, time: String?, room: String?): String {
            val dayOfWeek = date.dayOfWeek.name.take(3).lowercase().replaceFirstChar { it.uppercase() }
            val month = date.month.name.take(3).lowercase().replaceFirstChar { it.uppercase() }
            val dayNum = date.dayOfMonth
            val timePart = if (!time.isNullOrBlank()) " · $time" else ""
            val roomPart = if (!room.isNullOrBlank()) " · $room" else ""
            return "$dayOfWeek $dayNum $month$timePart$roomPart"
        }

        fun populatePrimaryViews(views: RemoteViews, isWide: Boolean) {
            views.setOnClickPendingIntent(R.id.widget_exam_primary_col, primaryPi)
            views.setTextViewText(R.id.widget_exam_title, primary.subject)

            val dateText = formatExamDateTime(primaryDate, primary.time, primary.room)
            views.setTextViewText(R.id.widget_exam_time, dateText)

            if (daysLeft == 0L) {
                val todayLabel = snap.labels["today"] ?: ctx.getString(R.string.widget_today)
                views.setTextViewText(R.id.widget_exam_numeral, todayLabel)
                views.setTextColor(R.id.widget_exam_numeral, accentColor)
                views.setTextViewTextSize(R.id.widget_exam_numeral, TypedValue.COMPLEX_UNIT_SP, if (isWide) 34f else 36f)
                views.setViewVisibility(R.id.widget_exam_unit, View.GONE)
            } else {
                views.setViewVisibility(R.id.widget_exam_unit, View.VISIBLE)
                views.setTextViewText(R.id.widget_exam_numeral, daysLeft.toString())
                val unitLabel = if (daysLeft == 1L) {
                    snap.labels["day"] ?: ctx.getString(R.string.widget_day)
                } else {
                    snap.labels["days"] ?: ctx.getString(R.string.widget_days)
                }
                views.setTextViewText(R.id.widget_exam_unit, unitLabel)

                if (daysLeft <= 3) {
                    views.setTextColor(R.id.widget_exam_numeral, accentColor)
                } else {
                    views.setTextColor(R.id.widget_exam_numeral, inkColor)
                }
                views.setTextViewTextSize(R.id.widget_exam_numeral, TypedValue.COMPLEX_UNIT_SP, if (isWide) 48f else 50f)
            }
        }

        fun build2x2(): RemoteViews {
            return RemoteViews(ctx.packageName, R.layout.widget_exam_2x2).apply {
                setOnClickPendingIntent(android.R.id.background, primaryPi)
                populatePrimaryViews(this, false)
            }
        }

        fun build4x2(): RemoteViews {
            return RemoteViews(ctx.packageName, R.layout.widget_exam_4x2).apply {
                setOnClickPendingIntent(android.R.id.background, primaryPi)
                populatePrimaryViews(this, true)

                val others = upcoming
                    .filter { it.id != primary.id }
                    .filter {
                        val d = WidgetLogic.parseLocalDate(it.date)
                        d != null && WidgetLogic.daysBetween(today, d) in 0..30
                    }
                    .take(3)

                if (others.isEmpty()) {
                    setViewVisibility(R.id.widget_exam_no_other, View.VISIBLE)
                    setViewVisibility(R.id.widget_exam_row1, View.GONE)
                    setViewVisibility(R.id.widget_exam_row2, View.GONE)
                    setViewVisibility(R.id.widget_exam_row3, View.GONE)
                } else {
                    setViewVisibility(R.id.widget_exam_no_other, View.GONE)
                    val rowIds = listOf(R.id.widget_exam_row1, R.id.widget_exam_row2, R.id.widget_exam_row3)
                    val titleIds = listOf(R.id.widget_exam_row1_title, R.id.widget_exam_row2_title, R.id.widget_exam_row3_title)
                    val daysIds = listOf(R.id.widget_exam_row1_days, R.id.widget_exam_row2_days, R.id.widget_exam_row3_days)
                    val dotIds = listOf(R.id.widget_exam_row1_dot, R.id.widget_exam_row2_dot, R.id.widget_exam_row3_dot)

                    for (i in 0 until 3) {
                        if (i < others.size) {
                            val item = others[i]
                            val itemDate = WidgetLogic.parseLocalDate(item.date)!!
                            val itemDays = WidgetLogic.daysBetween(today, itemDate)
                            setViewVisibility(rowIds[i], View.VISIBLE)
                            setTextViewText(titleIds[i], item.subject)
                            setTextViewText(daysIds[i], "${itemDays}d")

                            val isUrgent = itemDays <= 3
                            if (isUrgent) {
                                setTextColor(daysIds[i], accentColor)
                                setImageViewResource(dotIds[i], R.drawable.widget_dot_accent)
                            } else {
                                setTextColor(daysIds[i], inkColor)
                                setImageViewResource(dotIds[i], R.drawable.widget_dot_ink)
                            }

                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                                val percent = (itemDays.coerceIn(0L, 30L).toFloat() / 30f)
                                // Available track width is ~120dp
                                val marginDp = (percent * 120f).toInt()
                                setViewLayoutMargin(dotIds[i], RemoteViews.MARGIN_LEFT, marginDp.toFloat(), TypedValue.COMPLEX_UNIT_DIP)
                            }
                        } else {
                            setViewVisibility(rowIds[i], View.GONE)
                        }
                    }
                }
            }
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            return RemoteViews(
                mapOf(
                    SizeF(140f, 140f) to build2x2(),
                    SizeF(260f, 120f) to build4x2()
                )
            )
        }

        val minWidth = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 0)
        return if (minWidth >= 250) build4x2() else build2x2()
    }

    override fun empty(ctx: Context, snap: WidgetSnapshot): RemoteViews {
        val emptyPi = DeepLinks.tap(ctx, "studli://app/timetable")
        return RemoteViews(ctx.packageName, R.layout.widget_exam_empty).apply {
            setOnClickPendingIntent(android.R.id.background, emptyPi)
        }
    }
}
