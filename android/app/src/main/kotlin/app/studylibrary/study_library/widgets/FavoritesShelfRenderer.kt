package app.studylibrary.study_library.widgets

import android.appwidget.AppWidgetManager
import android.content.Context
import android.net.Uri
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import androidx.core.content.ContextCompat
import app.studylibrary.study_library.R
import java.time.ZonedDateTime

object FavoritesShelfRenderer : WidgetRenderer {

    private const val COMPACT_MAX_HEIGHT_DP = 109

    override fun render(
        ctx: Context,
        appWidgetId: Int,
        options: Bundle,
        snap: WidgetSnapshot,
        now: ZonedDateTime,
    ): RemoteViews {
        val compact = isCompact(options)
        if (snap.favorites.isEmpty()) {
            return empty(ctx, options, snap)
        }

        val libraryPi = DeepLinks.tap(ctx, "studli://app/library")
        if (compact) {
            val views = RemoteViews(ctx.packageName, R.layout.widget_favorites_4x1)
            views.setOnClickPendingIntent(android.R.id.background, libraryPi)

            val fav = snap.favorites.first()
            bindBook(ctx, views, fav, R.id.widget_fav_book1, R.id.widget_fav_book1_title, R.id.widget_fav_book1_count)
            return views
        }

        val views = RemoteViews(ctx.packageName, R.layout.widget_favorites_4x2)
        views.setOnClickPendingIntent(android.R.id.background, libraryPi)

        views.setViewVisibility(R.id.widget_fav_empty, View.GONE)
        views.setViewVisibility(R.id.widget_fav_stack, View.VISIBLE)

        val items = snap.favorites.take(3)
        val bookIds = listOf(R.id.widget_fav_book1, R.id.widget_fav_book2, R.id.widget_fav_book3)
        val titleIds = listOf(R.id.widget_fav_book1_title, R.id.widget_fav_book2_title, R.id.widget_fav_book3_title)
        val countIds = listOf(R.id.widget_fav_book1_count, R.id.widget_fav_book2_count, R.id.widget_fav_book3_count)

        for (i in 0 until 3) {
            if (i < items.size) {
                val fav = items[i]
                views.setViewVisibility(bookIds[i], View.VISIBLE)
                bindBook(ctx, views, fav, bookIds[i], titleIds[i], countIds[i])
            } else {
                views.setViewVisibility(bookIds[i], View.GONE)
            }
        }

        return views
    }

    private fun bindBook(
        ctx: Context,
        views: RemoteViews,
        fav: FavoriteEntry,
        bookId: Int,
        titleId: Int,
        countId: Int,
    ) {
        views.setTextViewText(titleId, fav.title)
        views.setTextViewText(countId, fav.count.toString())

        val textColor = when (fav.colorId.lowercase()) {
            "charcoal", "ink" -> ContextCompat.getColor(ctx, R.color.widget_book_dark_text)
            else -> ContextCompat.getColor(ctx, R.color.widget_book_light_text)
        }
        val spine = when (fav.colorId.lowercase()) {
            "orange" -> R.drawable.widget_book_spine_orange
            "charcoal", "ink" -> R.drawable.widget_book_spine_charcoal
            else -> R.drawable.widget_book_spine_white
        }
        views.setInt(bookId, "setBackgroundResource", spine)
        views.setTextColor(titleId, textColor)
        views.setTextColor(countId, textColor)
        views.setOnClickPendingIntent(bookId, DeepLinks.tap(ctx, favoriteDeepLink(fav)))
    }

    private fun favoriteDeepLink(fav: FavoriteEntry): String {
        val kind = if (fav.type == "material") "file" else "subject"
        return "studli://app/$kind/${Uri.encode(fav.id)}"
    }

    private fun isCompact(options: Bundle): Boolean {
        val minHeight = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 0)
        return minHeight in 1..COMPACT_MAX_HEIGHT_DP
    }

    override fun empty(ctx: Context, snap: WidgetSnapshot): RemoteViews = empty(ctx, Bundle(), snap)

    override fun empty(ctx: Context, options: Bundle, snap: WidgetSnapshot): RemoteViews {
        val libraryPi = DeepLinks.tap(ctx, "studli://app/library")
        val layout = if (isCompact(options)) R.layout.widget_favorites_empty_4x1 else R.layout.widget_favorites_empty
        return RemoteViews(ctx.packageName, layout).apply {
            setOnClickPendingIntent(android.R.id.background, libraryPi)
        }
    }
}
