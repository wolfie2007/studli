package app.studylibrary.study_library.widgets

import android.content.Context
import android.net.Uri
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import app.studylibrary.study_library.R
import java.time.ZonedDateTime

object FavoritesShelfRenderer : WidgetRenderer {

    override fun render(
        ctx: Context,
        appWidgetId: Int,
        options: Bundle,
        snap: WidgetSnapshot,
        now: ZonedDateTime,
    ): RemoteViews {
        if (snap.favorites.isEmpty()) {
            return empty(ctx, snap)
        }

        val views = RemoteViews(ctx.packageName, R.layout.widget_favorites_4x2)
        val libraryPi = DeepLinks.tap(ctx, "studli://app/library")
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
                views.setTextViewText(titleIds[i], fav.title)
                views.setTextViewText(countIds[i], fav.count.toString())

                val bookPi = DeepLinks.tap(ctx, "studli://app/${if (fav.type == "material") "file" else "subject"}/${Uri.encode(fav.id)}")
                views.setOnClickPendingIntent(bookIds[i], bookPi)
            } else {
                views.setViewVisibility(bookIds[i], View.GONE)
            }
        }

        return views
    }

    override fun empty(ctx: Context, snap: WidgetSnapshot): RemoteViews {
        val libraryPi = DeepLinks.tap(ctx, "studli://app/library")
        return RemoteViews(ctx.packageName, R.layout.widget_favorites_empty).apply {
            setOnClickPendingIntent(android.R.id.background, libraryPi)
        }
    }
}
