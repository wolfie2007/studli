package app.studylibrary.study_library.widgets

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.Uri
import app.studylibrary.study_library.MainActivity

object DeepLinks {
    const val NEW_NOTE = "studli://app/note/new"
    const val IMPORT = "studli://app/import"
    const val NEW_EXAM = "studli://app/exam/new"
    fun tap(ctx: Context, uri: String): PendingIntent {
        val intent = Intent(Intent.ACTION_VIEW, Uri.parse(uri)).apply {
            setClass(ctx, MainActivity::class.java)
            addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_CLEAR_TOP or
                Intent.FLAG_ACTIVITY_SINGLE_TOP
            )
        }
        return PendingIntent.getActivity(
            ctx,
            uri.hashCode(),
            intent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
    }
}
