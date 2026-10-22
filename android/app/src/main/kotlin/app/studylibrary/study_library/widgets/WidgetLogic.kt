package app.studylibrary.study_library.widgets

import java.time.LocalDate
import java.time.LocalTime
import java.time.ZonedDateTime
import java.time.temporal.ChronoUnit

sealed class ClassState {
    object NoTimetable : ClassState()
    data class DoneForToday(val nextClass: ClassEntry?, val nextClassDate: LocalDate?) : ClassState()
    data class Upcoming(
        val entry: ClassEntry,
        val startDateTime: ZonedDateTime,
        val endDateTime: ZonedDateTime,
        val minutesUntil: Long,
        val nextAfter: ClassEntry?,
        val isToday: Boolean,
    ) : ClassState()
    data class InProgress(
        val entry: ClassEntry,
        val startDateTime: ZonedDateTime,
        val endDateTime: ZonedDateTime,
        val minutesRemaining: Long,
        val nextAfter: ClassEntry?,
    ) : ClassState()
}

object WidgetLogic {

    fun daysBetween(today: LocalDate, examDate: LocalDate): Long {
        return ChronoUnit.DAYS.between(today, examDate)
    }

    fun parseLocalDate(dateStr: String): LocalDate? {
        return try {
            LocalDate.parse(dateStr)
        } catch (_: Exception) {
            null
        }
    }

    fun parseLocalTime(timeStr: String?): LocalTime? {
        if (timeStr.isNullOrBlank()) return null
        return try {
            LocalTime.parse(timeStr)
        } catch (_: Exception) {
            null
        }
    }

    fun upcomingExams(exams: List<ExamEntry>, today: LocalDate): List<ExamEntry> {
        return exams.mapNotNull { exam ->
            val d = parseLocalDate(exam.date) ?: return@mapNotNull null
            if (d.isBefore(today)) null else (d to exam)
        }.sortedWith(Comparator { a, b ->
            val dateCmp = a.first.compareTo(b.first)
            if (dateCmp != 0) return@Comparator dateCmp
            val tA = parseLocalTime(a.second.time) ?: LocalTime.MAX
            val tB = parseLocalTime(b.second.time) ?: LocalTime.MAX
            tA.compareTo(tB)
        }).map { it.second }
    }

    fun isLastThreeDays(days: Long): Boolean = days in 0..3

    fun isExamToday(days: Long): Boolean = days == 0L

    fun resolveClassState(
        classes: List<ClassEntry>,
        exceptions: List<ClassExceptionEntry>,
        now: ZonedDateTime,
    ): ClassState {
        if (classes.isEmpty()) return ClassState.NoTimetable

        val todayDate = now.toLocalDate()
        val currentWeekday = todayDate.dayOfWeek.value // 1 (Mon) .. 7 (Sun)
        val currentTime = now.toLocalTime()

        // Helper to check if a class occurrence is cancelled
        fun isCancelled(date: LocalDate, start: String): Boolean {
            val dateStr = date.toString()
            return exceptions.any { it.date == dateStr && it.start == start && it.cancelled }
        }

        // Today's active classes sorted by start time
        val todayClasses = classes
            .filter { (if (it.date != null) it.date == todayDate.toString() else it.weekday == currentWeekday) && !isCancelled(todayDate, it.start) }
            .sortedBy { parseLocalTime(it.start) ?: LocalTime.MIN }

        for (i in todayClasses.indices) {
            val c = todayClasses[i]
            val startTime = parseLocalTime(c.start) ?: continue
            val endTime = parseLocalTime(c.end) ?: continue
            val startZdt = ZonedDateTime.of(todayDate, startTime, now.zone)
            val endZdt = ZonedDateTime.of(todayDate, endTime, now.zone)

            // In progress
            if (!now.isBefore(startZdt) && now.isBefore(endZdt)) {
                val remaining = ChronoUnit.MINUTES.between(now, endZdt).coerceAtLeast(0)
                val nextAfter = todayClasses.getOrNull(i + 1)
                return ClassState.InProgress(
                    entry = c,
                    startDateTime = startZdt,
                    endDateTime = endZdt,
                    minutesRemaining = remaining,
                    nextAfter = nextAfter,
                )
            }

            // Upcoming today
            if (now.isBefore(startZdt)) {
                val until = ChronoUnit.MINUTES.between(now, startZdt).coerceAtLeast(0)
                val nextAfter = todayClasses.getOrNull(i + 1)
                return ClassState.Upcoming(
                    entry = c,
                    startDateTime = startZdt,
                    endDateTime = endZdt,
                    minutesUntil = until,
                    nextAfter = nextAfter,
                    isToday = true,
                )
            }
        }

        // No more classes today. Find the next class day in the next 7 days.
        for (dayOffset in 1..32) {
            val targetDate = todayDate.plusDays(dayOffset.toLong())
            val targetWeekday = targetDate.dayOfWeek.value
            val targetClasses = classes
                .filter { (if (it.date != null) it.date == targetDate.toString() else it.weekday == targetWeekday) && !isCancelled(targetDate, it.start) }
                .sortedBy { parseLocalTime(it.start) ?: LocalTime.MIN }

            if (targetClasses.isNotEmpty()) {
                val firstClass = targetClasses.first()
                val startTime = parseLocalTime(firstClass.start) ?: continue
                val endTime = parseLocalTime(firstClass.end) ?: continue
                val startZdt = ZonedDateTime.of(targetDate, startTime, now.zone)
                val endZdt = ZonedDateTime.of(targetDate, endTime, now.zone)
                val until = ChronoUnit.MINUTES.between(now, startZdt).coerceAtLeast(0)

                return if (dayOffset == 1) {
                    ClassState.Upcoming(
                        entry = firstClass,
                        startDateTime = startZdt,
                        endDateTime = endZdt,
                        minutesUntil = until,
                        nextAfter = targetClasses.getOrNull(1),
                        isToday = false,
                    )
                } else {
                    ClassState.DoneForToday(
                        nextClass = firstClass,
                        nextClassDate = targetDate,
                    )
                }
            }
        }

        return ClassState.DoneForToday(null, null)
    }

    fun ringProgress(state: ClassState): Int {
        return when (state) {
            is ClassState.Upcoming -> {
                if (!state.isToday || state.minutesUntil > 60) {
                    0
                } else {
                    val progress = ((60 - state.minutesUntil).toFloat() / 60f) * 100f
                    progress.toInt().coerceIn(0, 100)
                }
            }
            is ClassState.InProgress -> {
                val totalDuration = ChronoUnit.MINUTES.between(state.startDateTime, state.endDateTime).coerceAtLeast(1)
                val remaining = state.minutesRemaining
                val progress = ((remaining.toFloat() / totalDuration.toFloat()) * 100f)
                progress.toInt().coerceIn(0, 100)
            }
            else -> 0
        }
    }

    fun roundMinutesToStep(minutes: Long): Long {
        if (minutes <= 2) return 1
        return ((minutes + 2) / 5) * 5
    }

    fun bookmarkProgress(page: Int, total: Int): Float {
        if (total <= 1) return 0f
        return ((page - 1).toFloat() / (total - 1).toFloat()).coerceIn(0f, 1f)
    }

    fun nextBoundary(snapshot: WidgetSnapshot, now: ZonedDateTime): ZonedDateTime? {
        val candidates = mutableListOf<ZonedDateTime>()
        if (snapshot.validThrough != Long.MAX_VALUE) {
            candidates.add(java.time.Instant.ofEpochMilli(snapshot.validThrough).atZone(now.zone))
        }

        // 1. Midnight boundary
        val midnight = now.toLocalDate().plusDays(1).atStartOfDay(now.zone).plusSeconds(5)
        candidates.add(midnight)

        // 2. Class boundaries if timetable exists
        val classState = resolveClassState(snapshot.classes, snapshot.classExceptions, now)
        when (classState) {
            is ClassState.Upcoming -> {
                if (classState.isToday) {
                    // Next 5-minute step if within 60 minutes
                    if (classState.minutesUntil <= 60) {
                        val minuteMod = now.minute % 5
                        val addMinutes = if (minuteMod == 0) 5 else 5 - minuteMod
                        val nextFiveMin = now.plusMinutes(addMinutes.toLong()).withSecond(0).withNano(0)
                        if (nextFiveMin.isBefore(classState.startDateTime)) {
                            candidates.add(nextFiveMin)
                        }
                    }
                    candidates.add(classState.startDateTime.minusMinutes(60))
                    candidates.add(classState.startDateTime)
                }
            }
            is ClassState.InProgress -> {
                // In progress: every 15 minutes or class end
                val minuteMod = now.minute % 15
                val addMinutes = if (minuteMod == 0) 15 else 15 - minuteMod
                val nextFifteenMin = now.plusMinutes(addMinutes.toLong()).withSecond(0).withNano(0)
                if (nextFifteenMin.isBefore(classState.endDateTime)) {
                    candidates.add(nextFifteenMin)
                }
                candidates.add(classState.endDateTime)
            }
            else -> {}
        }

        return candidates.filter { it.isAfter(now) }.minOrNull()
    }
}
