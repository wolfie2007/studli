package app.studylibrary.study_library

import app.studylibrary.study_library.widgets.*
import java.time.ZoneId
import java.time.ZonedDateTime
import org.junit.Assert.*
import org.junit.Test

class WidgetContractTest {
    @Test fun datedProducerFixtureDoesNotInventWeeklyClasses() {
        val json = javaClass.getResourceAsStream("/widget_occurrences_v2.json")!!.bufferedReader().use { it.readText() }
        val snapshot = WidgetSnapshot.parse(json)
        assertEquals(2, snapshot.v)
        assertEquals(2, snapshot.classes.size)
        val zone = ZoneId.of("Europe/Berlin")
        val now = ZonedDateTime.of(2026, 10, 21, 9, 0, 0, 0, zone)
        val upcoming = WidgetLogic.resolveClassState(snapshot.classes, snapshot.classExceptions, now)
        assertTrue(upcoming is ClassState.Upcoming)
        assertEquals(32L, (upcoming as ClassState.Upcoming).minutesUntil)
        val next = WidgetLogic.resolveClassState(snapshot.classes, snapshot.classExceptions, now.plusDays(1))
        assertTrue(next is ClassState.DoneForToday)
        assertEquals("2026-10-28", (next as ClassState.DoneForToday).nextClassDate.toString())
        val expired = WidgetLogic.resolveClassState(snapshot.classes, snapshot.classExceptions, now.plusDays(8))
        assertTrue(expired is ClassState.DoneForToday)
        assertNull((expired as ClassState.DoneForToday).nextClass)
        assertEquals("material", snapshot.favorites.single().type)
        assertEquals("oldest-material", snapshot.recent.single().fileId)
    }

    @Test fun nativeQuickActionsAgreeWithSharedDartGrammarFixture() {
        val lines = javaClass.getResourceAsStream("/widget_routes.properties")!!.bufferedReader().use { it.readLines() }
        val routes = lines.filter { it.contains('=') }.associate { it.substringBefore('=') to it.substringAfter('=') }
        assertEquals("/note/new", routes[DeepLinks.NEW_NOTE])
        assertEquals("/import", routes[DeepLinks.IMPORT])
        assertEquals("/exam/new", routes[DeepLinks.NEW_EXAM])
    }

    @Test fun unsupportedOrMalformedPayloadDoesNotCrashLauncher() {
        assertEquals(WidgetSnapshot.EMPTY, WidgetSnapshot.parse("{bad"))
        assertEquals(WidgetSnapshot.EMPTY, WidgetSnapshot.parse("{\"v\":999}"))
    }
}
