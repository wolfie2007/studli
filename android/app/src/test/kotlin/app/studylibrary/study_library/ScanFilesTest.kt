package app.studylibrary.study_library

import org.junit.Assert.*
import org.junit.Test
import java.io.ByteArrayInputStream
import java.io.File
import java.io.IOException
import java.io.InputStream
import java.nio.file.Files

class ScanFilesTest {
    @Test fun titlesAllowUnicodeAndRejectFilenameControlCharacters() {
        ScanFiles.validateTitle("Lecture 3")
        ScanFiles.validateTitle("👨‍👩‍👧‍👦".repeat(20))
        for (title in listOf("", "   ", "folder/file", "folder\\file", "title\nname", "a".repeat(1025))) {
            try { ScanFiles.validateTitle(title); fail("Expected invalid title") }
            catch (_: IllegalArgumentException) { }
        }
    }
    @Test fun pdfMimeDoesNotChangeExistingBackupOrImageExports() {
        assertEquals("application/pdf", ScanFiles.saveMime(false, "Scan.pdf", "application/pdf"))
        assertEquals("application/zip", ScanFiles.saveMime(false, "backup.zip", null))
        assertEquals("application/zip", ScanFiles.saveMime(false, "backup.studli", null))
        assertEquals("image/png", ScanFiles.saveMime(true, "drawing.PNG", null))
        assertEquals("image/webp", ScanFiles.saveMime(true, "drawing.webp", null))
        assertEquals("image/jpeg", ScanFiles.saveMime(true, "drawing.jpg", null))
        assertEquals("application/zip", ScanFiles.saveMime(false, "backup.zip", "text/plain"))
    }

    @Test fun copiesStreamWithoutChangingSourceOrOtherFiles() {
        val root = Files.createTempDirectory("studli-scan-test").toFile()
        try {
            val unrelated = File(root, "owner-reference.pdf").apply { writeText("reference") }
            val bytes = "%PDF-1.7\nscan\n%%EOF".toByteArray()
            val scan = ScanFiles.copy(root, ByteArrayInputStream(bytes))
            assertArrayEquals(bytes, scan.readBytes())
            assertEquals(scan, ScanFiles.owned(root, scan.path))
            assertEquals("reference", unrelated.readText())
            assertFalse(root.listFiles()!!.any { it.extension == "part" })
        } finally { root.deleteRecursively() }
    }

    @Test fun interruptedCopyRemovesOnlyItsOwnPartial() {
        val root = Files.createTempDirectory("studli-scan-test").toFile()
        try {
            val previous = File(root, "scan-abc.pdf").apply { writeText("%PDF-previous") }
            val input = object : InputStream() {
                override fun read(): Int = throw IOException("storage interrupted")
            }
            try { ScanFiles.copy(root, input); fail("Expected interrupted copy") } catch (_: IOException) { }
            assertEquals(listOf(previous), root.listFiles()!!.toList())
        } finally { root.deleteRecursively() }
    }

    @Test fun corruptOutputAndPathEscapeAreRejected() {
        val root = Files.createTempDirectory("studli-scan-test").toFile()
        try {
            try {
                ScanFiles.copy(root, ByteArrayInputStream("not a pdf".toByteArray()))
                fail("Expected corrupt output rejection")
            } catch (_: IllegalStateException) { }
            assertEquals(0, root.listFiles()!!.size)
            for (path in listOf(File(root.parentFile, "scan-abc.pdf").path,
                File(root, "../scan-abc.pdf").path, File(root, "reference.pdf").path)) {
                try { ScanFiles.owned(root, path); fail("Expected ownership rejection") }
                catch (_: IllegalArgumentException) { }
            }
        } finally { root.deleteRecursively() }
    }
}
