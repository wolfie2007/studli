package app.studylibrary.study_library.widgets

import android.content.Context
import android.os.Bundle
import android.widget.RemoteViews
import java.time.ZonedDateTime

interface WidgetRenderer {
    fun render(
        ctx: Context,
        appWidgetId: Int,
        options: Bundle,
        snap: WidgetSnapshot,
        now: ZonedDateTime,
    ): RemoteViews

    fun empty(ctx: Context, snap: WidgetSnapshot): RemoteViews

    fun empty(ctx: Context, options: Bundle, snap: WidgetSnapshot): RemoteViews = empty(ctx, snap)
}

object Renderers {
    var examRenderer: WidgetRenderer? = ExamCountdownRenderer
    var classRenderer: WidgetRenderer? = NextClassRenderer
    var readingRenderer: WidgetRenderer? = ContinueReadingRenderer
    var searchRenderer: WidgetRenderer? = SearchQuickAddRenderer
    var favoritesRenderer: WidgetRenderer? = FavoritesShelfRenderer

    private val fallbackRenderer = object : WidgetRenderer {
        override fun render(
            ctx: Context,
            appWidgetId: Int,
            options: Bundle,
            snap: WidgetSnapshot,
            now: ZonedDateTime,
        ): RemoteViews = empty(ctx, snap)

        override fun empty(ctx: Context, snap: WidgetSnapshot): RemoteViews {
            return RemoteViews(ctx.packageName, android.R.layout.simple_list_item_1)
        }
    }

    fun forProvider(cls: Class<*>): WidgetRenderer {
        return when (cls) {
            ExamCountdownProvider::class.java -> examRenderer ?: fallbackRenderer
            NextClassProvider::class.java -> classRenderer ?: fallbackRenderer
            ContinueReadingProvider::class.java -> readingRenderer ?: fallbackRenderer
            SearchQuickAddProvider::class.java -> searchRenderer ?: fallbackRenderer
            FavoritesShelfProvider::class.java -> favoritesRenderer ?: fallbackRenderer
            else -> fallbackRenderer
        }
    }
}
