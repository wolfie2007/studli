package app.studylibrary.study_library.widgets

import java.time.LocalDate
import java.time.ZoneId
import java.time.ZonedDateTime

interface WidgetClock {
    fun now(): ZonedDateTime
    fun today(): LocalDate = now().toLocalDate()
    fun zone(): ZoneId = now().zone

    companion object {
        var override: WidgetClock? = null

        fun now(): ZonedDateTime = override?.now() ?: ZonedDateTime.now()
        fun today(): LocalDate = override?.today() ?: LocalDate.now()
        fun zone(): ZoneId = override?.zone() ?: ZoneId.systemDefault()
    }
}
