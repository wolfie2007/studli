package app.studylibrary.study_library

import android.content.Context
import android.content.SharedPreferences
import java.io.File

internal class ScanStore(val root: File, private val preferences: SharedPreferences) {
    constructor(context: Context) : this(File(context.filesDir, "tool-scans"), context.getSharedPreferences("tool-scans", Context.MODE_PRIVATE))
    companion object { private val receiptLock = Any() }

    // SharedPreferences mutates its in-memory map even if disk commit fails.
    // Restore the entire old receipt, including original/filter/title/time.
    private fun commit(values: Map<String, *>) {
        fun write(data: Map<String, *>): Boolean {
            val editor = preferences.edit().clear()
            for ((key, value) in data) when (value) {
                is String -> editor.putString(key, value)
                is Int -> editor.putInt(key, value)
                is Long -> editor.putLong(key, value)
                is Boolean -> editor.putBoolean(key, value)
                is Float -> editor.putFloat(key, value)
                is Set<*> -> editor.putStringSet(key, value.filterIsInstance<String>().toSet())
                null -> Unit
                else -> error("Unsupported scan receipt value")
            }
            return editor.commit()
        }
        val previous = preferences.all
        if (!write(values)) { write(previous); error("Could not save scan receipt") }
    }
    private fun ownedPaths(): Set<String> = listOfNotNull(
        preferences.getString("path", null), preferences.getString("originalPath", null)
    ).mapNotNull { path -> try { ScanFiles.owned(root, path).path } catch (_: Exception) { null } }.toSet()

    fun latest(): Map<String, Any>? = synchronized(receiptLock) {
        cleanup()
        val path = preferences.getString("path", null) ?: return@synchronized null
        val file = try { ScanFiles.owned(root, path) } catch (_: Exception) { return@synchronized null }
        val pages = preferences.getInt("pages", 0)
        if (!file.isFile || file.length() <= 5 || pages <= 0) return@synchronized null
        val original = preferences.getString("originalPath", path) ?: path
        val createdAt = preferences.getLong("createdAt", 0).takeIf { it > 0 }
            ?: try { ScanFiles.owned(root, original).lastModified() } catch (_: Exception) { file.lastModified() }
        buildMap {
            put("path", file.path); put("pages", pages); put("bytes", file.length())
            put("createdAt", createdAt)
            put("filter", preferences.getString("filter", "original") ?: "original")
            preferences.getString("title", null)?.let { put("title", it) }
        }
    }
    fun retain(file: File, pages: Int) = synchronized(receiptLock) {
        ScanFiles.owned(root, file.path)
        require(file.isFile && pages > 0)
        val old = ownedPaths()
        commit(mapOf("path" to file.path, "originalPath" to file.path, "pages" to pages,
            "createdAt" to file.lastModified(), "filter" to "original"))
        old.filter { it != file.path }.forEach { runCatching { ScanFiles.owned(root, it).delete() } }
        cleanup()
    }
    fun name(path: String, title: String) = synchronized(receiptLock) {
        val file = current(path)
        require(file.isFile) { "Scan changed; reopen it" }
        ScanFiles.validateTitle(title)
        commit(preferences.all.toMutableMap().apply { put("title", title) })
    }
    private fun current(expected: String): File {
        val file = ScanFiles.owned(root, expected)
        require(preferences.getString("path", null) == file.path) { "Scan changed; reopen it" }
        return file
    }
    fun originalSource(expected: String): File = synchronized(receiptLock) {
        current(expected)
        ScanFiles.owned(root, preferences.getString("originalPath", expected) ?: expected).also {
            check(it.isFile) { "The original scan is unavailable" }
        }
    }
    fun publishFilter(expected: String, original: File, filtered: File) = synchronized(receiptLock) {
        val previous = current(expected)
        require(originalSource(expected).path == original.path) { "Scan changed; reopen it" }
        ScanFiles.owned(root, filtered.path)
        require(filtered.isFile && filtered.path != original.path)
        commit(preferences.all.toMutableMap().apply {
            put("path", filtered.path); put("originalPath", original.path); put("filter", "bw")
            if (!containsKey("createdAt")) put("createdAt", original.lastModified())
        })
        if (previous.path != original.path && previous.path != filtered.path) runCatching { previous.delete() }
        cleanup()
    }
    fun restoreOriginal(expected: String) = synchronized(receiptLock) {
        val previous = current(expected)
        val original = originalSource(expected)
        commit(preferences.all.toMutableMap().apply {
            put("path", original.path); put("originalPath", original.path); put("filter", "original")
            if (!containsKey("createdAt")) put("createdAt", original.lastModified())
        })
        if (previous.path != original.path) runCatching { previous.delete() }
        cleanup()
    }
    fun discard(path: String) = synchronized(receiptLock) {
        current(path)
        for (owned in ownedPaths()) {
            val file = ScanFiles.owned(root, owned)
            check(!file.exists() || file.delete()) { "Could not remove this scan" }
        }
        commit(emptyMap<String, Any>())
    }
    private fun cleanup() {
      // Orphan cleanup is best effort. A housekeeping error after a successful
      // commit must never make a caller delete its now-published PDF.
      runCatching {
        val protected = ownedPaths()
        root.listFiles()?.filter { file ->
            file.path !in protected && file.name.matches(Regex("scan-[a-f0-9-]+\\.(part|pdf)")) &&
                System.currentTimeMillis() - file.lastModified() > 86_400_000
        }?.forEach { it.delete() }
      }
    }
}
