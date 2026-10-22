package app.studylibrary.study_library.widgets

import android.content.Context
import org.json.JSONObject

data class ExamEntry(
    val id: String,
    val subjectId: String?,
    val subject: String,
    val date: String,
    val time: String?,
    val room: String?,
)

data class ClassEntry(
    val subjectId: String?,
    val subject: String,
    val room: String,
    val weekday: Int,
    val start: String,
    val end: String,
    val date: String? = null,
    val id: String? = null,
)

data class ClassExceptionEntry(
    val date: String,
    val weekday: Int,
    val start: String,
    val cancelled: Boolean,
)

data class RecentEntry(
    val fileId: String,
    val subjectId: String?,
    val title: String,
    val subject: String,
    val page: Int,
    val total: Int,
    val colorId: String,
)

data class FavoriteEntry(
    val id: String,
    val type: String,
    val title: String,
    val count: Int,
    val colorId: String,
)

data class WidgetSnapshot(
    val v: Int,
    val locale: String,
    val labels: Map<String, String>,
    val exams: List<ExamEntry>,
    val classes: List<ClassEntry>,
    val classExceptions: List<ClassExceptionEntry>,
    val recent: List<RecentEntry>,
    val favorites: List<FavoriteEntry>,
    val validThrough: Long = Long.MAX_VALUE,
) {
    fun label(key: String, fallback: String): String = labels[key] ?: fallback

    companion object {
        const val KEY_SNAPSHOT = "widget_snapshot_v1"
        const val PREFS_NAME = "HomeWidgetPreferences"

        val EMPTY = WidgetSnapshot(
            v = 1,
            locale = "en",
            labels = emptyMap(),
            exams = emptyList(),
            classes = emptyList(),
            classExceptions = emptyList(),
            recent = emptyList(),
            favorites = emptyList(),
        )

        fun read(context: Context): WidgetSnapshot {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val jsonStr = prefs.getString(KEY_SNAPSHOT, null) ?: return EMPTY
            return parse(jsonStr)
        }

        fun parse(jsonStr: String): WidgetSnapshot {
            return try {
                val root = JSONObject(jsonStr)
                val version = root.optInt("v", 1)
                if (version > 2) {
                    return EMPTY
                }
                val locale = root.optString("locale", "en")
                val labelsMap = mutableMapOf<String, String>()
                val labelsObj = root.optJSONObject("labels")
                if (labelsObj != null) {
                    for (k in labelsObj.keys()) {
                        labelsMap[k] = labelsObj.optString(k, "")
                    }
                }

                val examsList = mutableListOf<ExamEntry>()
                val examsArr = root.optJSONArray("exams")
                if (examsArr != null) {
                    for (i in 0 until examsArr.length()) {
                        val item = examsArr.optJSONObject(i) ?: continue
                        examsList.add(
                            ExamEntry(
                                id = item.optString("id", ""),
                                subjectId = if (item.has("subjectId")) item.optString("subjectId") else null,
                                subject = item.optString("subject", ""),
                                date = item.optString("date", ""),
                                time = if (item.has("time")) item.optString("time") else null,
                                room = if (item.has("room")) item.optString("room") else null,
                            )
                        )
                    }
                }

                val classesList = mutableListOf<ClassEntry>()
                val classesArr = root.optJSONArray(if (version >= 2) "occurrences" else "classes")
                if (classesArr != null) {
                    for (i in 0 until classesArr.length()) {
                        val item = classesArr.optJSONObject(i) ?: continue
                        classesList.add(
                            ClassEntry(
                                subjectId = if (item.has("subjectId")) item.optString("subjectId") else null,
                                subject = item.optString("subject", ""),
                                room = item.optString("room", ""),
                                weekday = item.optInt("weekday", 1),
                                start = item.optString("start", ""),
                                end = item.optString("end", ""),
                                date = if (version >= 2) item.optString("date", "") else null,
                                id = if (version >= 2) item.optString("id", "") else null,
                            )
                        )
                    }
                }

                val exceptionsList = mutableListOf<ClassExceptionEntry>()
                val exceptionsArr = root.optJSONArray("classExceptions")
                if (exceptionsArr != null) {
                    for (i in 0 until exceptionsArr.length()) {
                        val item = exceptionsArr.optJSONObject(i) ?: continue
                        exceptionsList.add(
                            ClassExceptionEntry(
                                date = item.optString("date", ""),
                                weekday = item.optInt("weekday", 1),
                                start = item.optString("start", ""),
                                cancelled = item.optBoolean("cancelled", false),
                            )
                        )
                    }
                }

                val recentList = mutableListOf<RecentEntry>()
                val recentArr = root.optJSONArray("recent")
                if (recentArr != null) {
                    for (i in 0 until recentArr.length()) {
                        val item = recentArr.optJSONObject(i) ?: continue
                        recentList.add(
                            RecentEntry(
                                fileId = item.optString("fileId", ""),
                                subjectId = if (item.has("subjectId")) item.optString("subjectId") else null,
                                title = item.optString("title", ""),
                                subject = item.optString("subject", ""),
                                page = item.optInt("page", 1),
                                total = item.optInt("total", 1),
                                colorId = item.optString("colorId", "charcoal"),
                            )
                        )
                    }
                }

                val favoritesList = mutableListOf<FavoriteEntry>()
                val favoritesArr = root.optJSONArray("favorites")
                if (favoritesArr != null) {
                    for (i in 0 until favoritesArr.length()) {
                        val item = favoritesArr.optJSONObject(i) ?: continue
                        favoritesList.add(
                            FavoriteEntry(
                                id = item.optString("id", ""),
                                type = item.optString("type", "subject"),
                                title = item.optString("title", ""),
                                count = item.optInt("count", 0),
                                colorId = item.optString("colorId", "charcoal"),
                            )
                        )
                    }
                }

                WidgetSnapshot(
                    v = version,
                    locale = locale,
                    labels = labelsMap,
                    exams = examsList,
                    classes = classesList,
                    classExceptions = exceptionsList,
                    recent = recentList,
                    favorites = favoritesList,
                    validThrough = root.optLong("validThrough", Long.MAX_VALUE),
                )
            } catch (t: Throwable) {
                EMPTY
            }
        }
    }
}
