package app.studylibrary.study_library

import org.junit.Assert.*
import org.junit.Test
import java.io.ByteArrayOutputStream
import java.io.File

class DocumentInkTest {
    private fun gray(value: Int) = (255 shl 24) or (value shl 16) or (value shl 8) or value
    private fun black(bits: ByteArray, width: Int, x: Int, y: Int): Boolean =
        bits[y * ((width + 7) / 8) + x / 8].toInt() and (1 shl (7 - x % 8)) == 0

    @Test fun gradientPaperBecomesWhiteAndThinInkSurvives() {
        val w = 160; val h = 80
        val pixels = IntArray(w * h) { i -> gray(120 + (i % w) * 110 / w) }
        for (y in 12 until 68) pixels[y * w + 31] = gray(40)
        for (x in 12 until 148) pixels[40 * w + x] = gray(40)
        val bits = DocumentInk.binary(pixels, w, h)
        for (y in 0 until h) for (x in 0 until w) {
            assertEquals("($x,$y)", (x == 31 && y in 12 until 68) || (y == 40 && x in 12 until 148), black(bits, w, x, y))
        }
    }
    @Test fun uniformGrayAndTransparentPaperAreWhite() {
        for (color in listOf(gray(80), gray(180), gray(255), 0)) {
            val bits = DocumentInk.binary(IntArray(25) { color }, 5, 5)
            assertTrue(bits.all { it == 255.toByte() })
        }
    }
    @Test fun faintThinStrokeAndSolidBlackBorderAreRetained() {
        val w = 100; val h = 50
        val pixels = IntArray(w * h) { gray(210) }
        for (y in 0 until h) { pixels[y * w] = gray(0); pixels[y * w + 50] = gray(185) }
        val bits = DocumentInk.binary(pixels, w, h)
        for (y in 0 until h) { assertTrue(black(bits, w, 0, y)); assertTrue(black(bits, w, 50, y)); assertFalse(black(bits, w, 80, y)) }
    }
    @Test fun tinyImagesAndNonByteAlignedRowsHaveWhitePadding() {
        assertEquals(0x7f.toByte(), DocumentInk.binary(intArrayOf(gray(0)), 1, 1)[0])
        assertEquals(0xff.toByte(), DocumentInk.binary(intArrayOf(gray(255)), 1, 1)[0])
        try { DocumentInk.binary(IntArray(1), 0, 1); fail("Expected size validation") } catch (_: IllegalArgumentException) { }
    }
    @Test fun binaryPdfHasValidObjectOffsetsAndStreamsMultiplePageSizes() {
        val output = ByteArrayOutputStream()
        val writer = ScanBinaryPdf(output, 2)
        val pixels = IntArray(160 * 80) { i -> gray(if (i % 160 in 20..24 && i / 160 in 10..70) 0 else 220) }
        val bits = DocumentInk.binary(pixels, 160, 80)
        writer.page(160, 80, 400, 200, bits)
        writer.page(160, 80, 200, 400, bits)
        writer.finish()
        val data = output.toByteArray()
        val text = String(data, Charsets.ISO_8859_1)
        assertTrue(text.startsWith("%PDF-1.4")); assertTrue(text.contains("/BitsPerComponent 1")); assertTrue(text.contains("/Count 2"))
        val xref = text.substringAfter("startxref\n").substringBefore('\n').toInt()
        assertTrue(text.substring(xref).startsWith("xref\n0 9\n"))
        val rows = text.substring(xref).lines().drop(3).take(8)
        for ((index, row) in rows.withIndex()) {
            val offset = row.substring(0, 10).toInt()
            assertTrue(text.substring(offset).startsWith("${index + 1} 0 obj\n"))
        }
        File(System.getProperty("java.io.tmpdir"), "studli-bw-synthetic.pdf").writeBytes(data)
    }
    @Test fun incompletePdfCannotBeFinished() {
        val writer = ScanBinaryPdf(ByteArrayOutputStream(), 2)
        try { writer.finish(); fail("Expected missing pages") } catch (_: IllegalStateException) { }
    }
}
