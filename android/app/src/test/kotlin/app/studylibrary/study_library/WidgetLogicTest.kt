package app.studylibrary.study_library

import app.studylibrary.study_library.widgets.*
import org.junit.Assert.*
import org.junit.Test
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZonedDateTime

class WidgetLogicTest {

    private val berlinZone = ZoneId.of("Europe/Berlin")

    @Test
    fun emittedActionsAppearInSharedRouteContract() {
        val fixture = java.io.File("../../test/fixtures/widget_routes.properties").readLines().map { it.substringBefore('=') }
        assertTrue(fixture.contains(DeepLinks.NEW_NOTE))
        assertTrue(fixture.contains(DeepLinks.IMPORT))
        assertTrue(fixture.contains(DeepLinks.NEW_EXAM))
    }

    @Test
    fun datedOccurrencesDoNotRepeatAndPreserveIdentity() {
        val friday = ZonedDateTime.of(2026, 10, 23, 12, 0, 0, 0, berlinZone)
        val monday = ClassEntry(null, "Real Monday", "Room", 5, "09:00", "10:00", "2026-10-26", "c#20752")
        val state = WidgetLogic.resolveClassState(listOf(monday), emptyList(), friday)
        assertTrue(state is ClassState.DoneForToday)
        assertEquals(LocalDate.of(2026, 10, 26), (state as ClassState.DoneForToday).nextClassDate)
        val after = WidgetLogic.resolveClassState(listOf(monday), emptyList(), friday.plusWeeks(1))
        assertEquals(null, (after as ClassState.DoneForToday).nextClass)
    }

    @Test
    fun countdownRepaintsAtSixtyMinuteThreshold() {
        val now = ZonedDateTime.of(2026, 10, 26, 7, 59, 0, 0, berlinZone)
        val entry = ClassEntry(null, "Class", "", 1, "09:00", "10:00", "2026-10-26", "c#20752")
        val snapshot = WidgetSnapshot.EMPTY.copy(v=2, classes=listOf(entry))
        assertEquals(now.plusMinutes(1), WidgetLogic.nextBoundary(snapshot, now))
    }

    @Test
    fun testDaysBetweenAcrossMonthEnd() {
        val today = LocalDate.of(2026, 10, 28)
        val examDate = LocalDate.of(2026, 11, 2)
        assertEquals(5L, WidgetLogic.daysBetween(today, examDate))
    }

    @Test
    fun testExamDayAndPastExamSkipped() {
        val today = LocalDate.of(2026, 11, 2)
        val past = ExamEntry("1", null, "Past Exam", "2026-11-01", "10:00", null)
        val todayExam = ExamEntry("2", null, "Today Exam", "2026-11-02", "14:00", "Hall A")
        val futureExam = ExamEntry("3", null, "Future Exam", "2026-11-15", "09:00", "Hall B")

        val upcoming = WidgetLogic.upcomingExams(listOf(past, todayExam, futureExam), today)
        assertEquals(2, upcoming.size)
        assertEquals("2", upcoming[0].id)
        assertEquals("3", upcoming[1].id)

        val daysForToday = WidgetLogic.daysBetween(today, LocalDate.parse(todayExam.date))
        assertTrue(WidgetLogic.isExamToday(daysForToday))
        assertTrue(WidgetLogic.isLastThreeDays(daysForToday))
    }

    @Test
    fun testSameDayExamSortingByTime() {
        val today = LocalDate.of(2026, 11, 2)
        val afternoon = ExamEntry("1", null, "Networks", "2026-11-02", "14:00", null)
        val morning = ExamEntry("2", null, "Databases", "2026-11-02", "09:30", null)
        val noTime = ExamEntry("3", null, "Operating Systems", "2026-11-02", null, null)

        val sorted = WidgetLogic.upcomingExams(listOf(afternoon, noTime, morning), today)
        assertEquals("Databases", sorted[0].subject)
        assertEquals("Networks", sorted[1].subject)
        assertEquals("Operating Systems", sorted[2].subject)
    }

    @Test
    fun testClassNowOrNext() {
        // Monday, 2026-10-19 10:15 in Berlin (dayOfWeek = 1)
        val now = ZonedDateTime.of(2026, 10, 19, 10, 15, 0, 0, berlinZone)

        val class1 = ClassEntry("s1", "Networks", "Room 204", 1, "10:00", "11:30")
        val class2 = ClassEntry("s2", "Databases", "Room 101", 1, "11:45", "13:00")

        val state = WidgetLogic.resolveClassState(listOf(class1, class2), emptyList(), now)
        assertTrue(state is ClassState.InProgress)
        val inProgress = state as ClassState.InProgress
        assertEquals("Networks", inProgress.entry.subject)
        assertEquals(75L, inProgress.minutesRemaining)
        assertEquals("Databases", inProgress.nextAfter?.subject)
    }

    @Test
    fun testWeekendRollOverToNextClassDay() {
        // Saturday, 2026-10-24 14:00 (dayOfWeek = 6)
        val now = ZonedDateTime.of(2026, 10, 24, 14, 0, 0, 0, berlinZone)

        // Class is on Monday (dayOfWeek = 1)
        val mondayClass = ClassEntry("s1", "Biology", "Lab 3", 1, "09:00", "10:30")

        val state = WidgetLogic.resolveClassState(listOf(mondayClass), emptyList(), now)
        assertTrue(state is ClassState.DoneForToday)
        val done = state as ClassState.DoneForToday
        assertEquals("Biology", done.nextClass?.subject)
        assertEquals(LocalDate.of(2026, 10, 26), done.nextClassDate)
    }

    @Test
    fun testExceptionCancelsClass() {
        val now = ZonedDateTime.of(2026, 10, 21, 8, 30, 0, 0, berlinZone) // Wednesday
        val wedClass = ClassEntry("s1", "Calculus", "Room 10", 3, "09:00", "10:30")
        val cancelException = ClassExceptionEntry("2026-10-21", 3, "09:00", true)

        val state = WidgetLogic.resolveClassState(listOf(wedClass), listOf(cancelException), now)
        assertFalse(state is ClassState.Upcoming && (state as ClassState.Upcoming).isToday)
    }

    @Test
    fun testRingProgressAndMinuteRounding() {
        // Class starts in 25 minutes
        val now = ZonedDateTime.of(2026, 10, 19, 9, 35, 0, 0, berlinZone)
        val upcomingClass = ClassEntry("s1", "Networks", "Room 204", 1, "10:00", "11:30")
        val state = WidgetLogic.resolveClassState(listOf(upcomingClass), emptyList(), now)

        val progress = WidgetLogic.ringProgress(state)
        // (60 - 25) / 60 * 100 = 35 / 60 * 100 = 58%
        assertEquals(58, progress)

        assertEquals(1L, WidgetLogic.roundMinutesToStep(1L))
        assertEquals(1L, WidgetLogic.roundMinutesToStep(2L))
        assertEquals(5L, WidgetLogic.roundMinutesToStep(3L))
        assertEquals(5L, WidgetLogic.roundMinutesToStep(6L))
        assertEquals(25L, WidgetLogic.roundMinutesToStep(24L))
    }

    @Test
    fun testBookmarkProgressClamp() {
        assertEquals(0f, WidgetLogic.bookmarkProgress(1, 1), 0.001f)
        assertEquals(0f, WidgetLogic.bookmarkProgress(1, 0), 0.001f)
        assertEquals(0f, WidgetLogic.bookmarkProgress(1, 60), 0.001f)
        assertEquals(1f, WidgetLogic.bookmarkProgress(60, 60), 0.001f)
        assertEquals(0.5f, WidgetLogic.bookmarkProgress(31, 61), 0.001f)
    }

    @Test
    fun testNextBoundaryCalculations() {
        val now = ZonedDateTime.of(2026, 10, 19, 9, 33, 0, 0, berlinZone) // Monday
        val upcomingClass = ClassEntry("s1", "Networks", "Room 204", 1, "10:00", "11:30")
        val snap = WidgetSnapshot(
            v = 1,
            locale = "en",
            labels = emptyMap(),
            exams = emptyList(),
            classes = listOf(upcomingClass),
            classExceptions = emptyList(),
            recent = emptyList(),
            favorites = emptyList(),
        )

        val boundary = WidgetLogic.nextBoundary(snap, now)
        assertNotNull(boundary)
        // Next 5-minute tick is 9:35
        assertEquals(ZonedDateTime.of(2026, 10, 19, 9, 35, 0, 0, berlinZone), boundary)
    }
}
