package app.studylibrary.study_library

import org.junit.Assert.*
import org.junit.Test
import java.nio.file.Files

class ReminderRegressionTest {
    @Test fun snoozeSurvivesPlanRefreshAndUsesUpdatedRoom() {
        val original = ClassReminder.Reminder("a", 1000, 2000, "Math", "R1", 15, end = 5000)
        val snoozed = original.copy(at = 2000, lead = 0, snoozed = true)
        val result = ClassReminder.reconcile(listOf(snoozed), listOf(original.copy(room = "R2")), 1500)
        assertEquals(2000L, result.single().at)
        assertEquals("R2", result.single().room)
        assertTrue(result.single().snoozed)
        assertTrue(ClassReminder.reconcile(listOf(snoozed), emptyList(), 1500).isEmpty())
        assertTrue(ClassReminder.reconcile(listOf(snoozed), listOf(original), 5000).isEmpty())
        assertFalse(ClassReminder.reconcile(listOf(snoozed), listOf(original.copy(start = 3000)), 1500).single().snoozed)
    }

    @Test fun delayedAlertsUseActualTimeAndExpire() {
        assertEquals("Starts in 2 min", ClassReminder.timingText(120_001, 240_000, 60_000))
        assertEquals("Starting now", ClassReminder.timingText(120_000, 240_000, 120_000))
        assertEquals("Started 1 min ago", ClassReminder.timingText(120_000, 240_000, 180_000))
        assertNull(ClassReminder.timingText(120_000, 240_000, 240_000))
    }

    @Test fun rebootDoesNotRestartBackupCadence() {
        assertEquals(500L, BackupReminder.nextDue(300, 500, true, "weekly", false))
        assertEquals(500L, BackupReminder.nextDue(700, 500, true, "weekly", false))
        assertEquals(700L + 7L * 86400000L, BackupReminder.nextDue(700, 500, true, "weekly", true))
        assertEquals(700L + 30L * 86400000L, BackupReminder.nextDue(700, 500, false, "monthly", false))
        assertEquals(0L, BackupReminder.nextDue(700, 500, true, "off", false))
    }

    @Test fun pendingIncomingFilesAreNeverExpired() {
        val folder = Files.createTempDirectory("incoming-regression").toFile()
        try {
            val pending = folder.resolve("pending").apply { writeText("pending"); setLastModified(1) }
            val abandoned = folder.resolve("abandoned").apply { writeText("old"); setLastModified(1) }
            val recent = folder.resolve("recent").apply { writeText("new") }
            IncomingRetention.clean(folder, setOf(pending.path), System.currentTimeMillis())
            assertTrue(pending.exists())
            assertFalse(abandoned.exists())
            assertTrue(recent.exists())
        } finally { folder.deleteRecursively() }
    }
}
