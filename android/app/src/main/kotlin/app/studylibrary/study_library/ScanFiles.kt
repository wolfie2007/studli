package app.studylibrary.study_library

import java.io.File
import java.io.FileOutputStream
import java.io.InputStream
import java.util.UUID

/** Files exclusively owned by the scanner; library/import/export files never enter here. */
internal object ScanFiles {
    fun validateTitle(title: String) {
        require(title.isNotBlank() && title.length <= 1024 && title.none { it.code < 32 || it in "\\/:*?\"<>|" }) { "Invalid document title" }
    }
    fun owned(root: File, path: String): File {
        val file = File(path).canonicalFile
        require(file.parentFile == root.canonicalFile &&
            file.name.matches(Regex("scan-[a-f0-9-]+\\.pdf"))) { "Not a scanner file" }
        return file
    }

    fun copy(root: File, input: InputStream): File {
        check(root.isDirectory || root.mkdirs()) { "Could not prepare scan storage" }
        val id = UUID.randomUUID().toString()
        val partial = File(root, "scan-$id.part")
        val result = File(root, "scan-$id.pdf")
        try {
            FileOutputStream(partial).use { output ->
                val count = input.copyTo(output, 65536)
                check(count > 5) { "The scanner returned an empty file" }
                output.fd.sync()
            }
            partial.inputStream().use {
                val header = ByteArray(5)
                check(it.read(header) == 5 && header.contentEquals("%PDF-".toByteArray())) {
                    "The scanner did not return a PDF"
                }
            }
            check(partial.renameTo(result)) { "Could not retain this scan" }
            return result
        } catch (error: Exception) {
            partial.delete()
            result.delete()
            throw error
        }
    }

    fun saveMime(image: Boolean, name: String, requested: String?): String = when {
        requested == "application/pdf" -> "application/pdf"
        !image -> "application/zip"
        name.endsWith(".png", true) -> "image/png"
        name.endsWith(".webp", true) -> "image/webp"
        else -> "image/jpeg"
    }
}
