package app.studylibrary.study_library

import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.os.ParcelFileDescriptor
import java.io.File
import java.io.FileOutputStream
import java.util.UUID
import kotlin.math.roundToInt
import kotlin.math.sqrt

internal object ScanFilter {
    fun blackAndWhite(root: File, source: File): File {
        ScanFiles.owned(root, source.path)
        val id = UUID.randomUUID().toString()
        val partial = File(root, "scan-$id.part")
        val result = File(root, "scan-$id.pdf")
        try {
            ParcelFileDescriptor.open(source, ParcelFileDescriptor.MODE_READ_ONLY).use { descriptor ->
                PdfRenderer(descriptor).use { renderer ->
                    require(renderer.pageCount in 1..200) { "Use B&W on scans up to 200 pages." }
                    FileOutputStream(partial).use { output ->
                        val writer = ScanBinaryPdf(output, renderer.pageCount)
                        for (i in 0 until renderer.pageCount) {
                            renderer.openPage(i).use { page ->
                                val scale = minOf(3000.0 / maxOf(page.width, page.height), sqrt(6_000_000.0 / (page.width.toDouble() * page.height)))
                                val width = maxOf(1, (page.width * scale).roundToInt())
                                val height = maxOf(1, (page.height * scale).roundToInt())
                                val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
                                try {
                                    bitmap.eraseColor(Color.WHITE)
                                    page.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_PRINT)
                                    val pixels = IntArray(width * height)
                                    bitmap.getPixels(pixels, 0, width, 0, 0, width, height)
                                    writer.page(width, height, page.width, page.height, DocumentInk.binary(pixels, width, height))
                                } finally { bitmap.recycle() }
                            }
                            check(partial.length() <= 250L * 1024 * 1024) { "The filtered PDF is too large; use Original." }
                        }
                        writer.finish(); output.fd.sync()
                    }
                }
            }
            ParcelFileDescriptor.open(partial, ParcelFileDescriptor.MODE_READ_ONLY).use { descriptor ->
                PdfRenderer(descriptor).use { check(it.pageCount > 0) { "The filtered PDF has no pages" } }
            }
            check(partial.renameTo(result)) { "Could not keep the filtered PDF" }
            return result
        } catch (error: Throwable) {
            partial.delete(); result.delete(); throw error
        }
    }
}
