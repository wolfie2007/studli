package app.studylibrary.study_library

import java.io.ByteArrayOutputStream
import java.io.OutputStream
import java.util.Locale
import java.util.zip.DeflaterOutputStream

/** Streams one compressed 1-bit page at a time; finished page bitmaps are not
 * retained by an Android PdfDocument across a long scan. Does not close output. */
internal class ScanBinaryPdf(private val output: OutputStream, private val pages: Int) {
    private val offsets = LongArray(3 + pages * 3)
    private var position = 0L
    private var written = 0
    init {
        require(pages in 1..200)
        text("%PDF-1.4\n%Studli\n")
        obj(1); text("<< /Type /Catalog /Pages 2 0 R >>\nendobj\n")
    }
    private fun bytes(data: ByteArray) { output.write(data); position += data.size }
    private fun text(value: String) = bytes(value.toByteArray(Charsets.US_ASCII))
    private fun obj(id: Int) { offsets[id] = position; text("$id 0 obj\n") }
    fun page(width: Int, height: Int, pointsWidth: Int, pointsHeight: Int, binary: ByteArray) {
        require(written < pages && width > 0 && height > 0 && pointsWidth > 0 && pointsHeight > 0)
        require(binary.size == ((width + 7) / 8) * height)
        val compressed = ByteArrayOutputStream().also { buffer -> DeflaterOutputStream(buffer).use { it.write(binary) } }.toByteArray()
        val id = 3 + written * 3
        obj(id)
        text("<< /Type /Page /Parent 2 0 R /MediaBox [0 0 $pointsWidth $pointsHeight] /Resources << /XObject << /Ink ${id + 1} 0 R >> >> /Contents ${id + 2} 0 R >>\nendobj\n")
        obj(id + 1)
        text("<< /Type /XObject /Subtype /Image /Width $width /Height $height /ColorSpace /DeviceGray /BitsPerComponent 1 /Filter /FlateDecode /Length ${compressed.size} >>\nstream\n")
        bytes(compressed); text("\nendstream\nendobj\n")
        val content = "q $pointsWidth 0 0 $pointsHeight 0 0 cm /Ink Do Q\n"
        obj(id + 2); text("<< /Length ${content.length} >>\nstream\n$content" + "endstream\nendobj\n")
        written++
    }
    fun finish() {
        check(written == pages) { "Missing filtered pages" }
        obj(2); text("<< /Type /Pages /Count $pages /Kids [")
        for (i in 0 until pages) text("${3 + i * 3} 0 R ")
        text("] >>\nendobj\n")
        val xref = position
        text("xref\n0 ${offsets.size}\n0000000000 65535 f \n")
        for (id in 1 until offsets.size) text(String.format(Locale.US, "%010d 00000 n \n", offsets[id]))
        text("trailer\n<< /Size ${offsets.size} /Root 1 0 R >>\nstartxref\n$xref\n%%EOF\n")
    }
}
