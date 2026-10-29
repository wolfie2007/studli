package app.studylibrary.study_library

import android.content.SharedPreferences
import org.junit.Assert.*
import org.junit.Test
import java.io.File
import java.nio.file.Files

class ScanStoreTest {
    private fun withStore(action: (File, ScanStore, MemoryPreferences) -> Unit) {
        val root = Files.createTempDirectory("studli-scan-receipt").toFile()
        try { val prefs = MemoryPreferences(); action(root, ScanStore(root, prefs), prefs) }
        finally { root.deleteRecursively() }
    }
    private fun pdf(root: File, id: String) = File(root, "scan-$id.pdf").apply { writeText("%PDF-$id-original-bytes") }

    @Test fun filterRetainsOriginalTitleAndSourceTimeAndRestoresExactBytes() = withStore { root, store, _ ->
        val original = pdf(root, "a"); val bytes = original.readBytes()
        store.retain(original, 3); store.name(original.path, "Lecture")
        val time = store.latest()!!["createdAt"]
        val filtered = pdf(root, "b")
        store.publishFilter(original.path, original, filtered)
        val receipt = store.latest()!!
        assertEquals(filtered.path, receipt["path"]); assertEquals("bw", receipt["filter"])
        assertEquals("Lecture", receipt["title"]); assertEquals(3, receipt["pages"]); assertEquals(time, receipt["createdAt"])
        assertArrayEquals(bytes, original.readBytes())
        store.restoreOriginal(filtered.path)
        assertEquals(original.path, store.latest()!!["path"]); assertEquals("original", store.latest()!!["filter"])
        assertFalse(filtered.exists()); assertArrayEquals(bytes, original.readBytes())
    }
    @Test fun failedCommitRestoresEveryInMemoryReceiptValue() = withStore { root, store, prefs ->
        val original = pdf(root, "a"); store.retain(original, 1); store.name(original.path, "Keep this title")
        val before = prefs.all
        prefs.failNextCommit = true
        try { store.publishFilter(original.path, original, pdf(root, "b")); fail("Expected commit failure") } catch (_: IllegalStateException) { }
        assertEquals(before, prefs.all); assertTrue(original.exists()); assertEquals(original.path, store.latest()!!["path"])
    }
    @Test fun staleFilterCannotReplaceANewerScan() = withStore { root, store, _ ->
        val old = pdf(root, "a"); store.retain(old, 1)
        val filtered = pdf(root, "b")
        val newer = pdf(root, "c"); store.retain(newer, 2)
        try { store.publishFilter(old.path, old, filtered); fail("Expected stale receipt rejection") } catch (_: IllegalArgumentException) { }
        assertEquals(newer.path, store.latest()!!["path"]); assertEquals(2, store.latest()!!["pages"])
        assertTrue(newer.exists())
    }
    @Test fun cleanupProtectsOriginalAndVariantButDeletesOldOrphans() = withStore { root, store, _ ->
        val original = pdf(root, "a"); store.retain(original, 1)
        val filtered = pdf(root, "b"); store.publishFilter(original.path, original, filtered)
        val orphan = pdf(root, "c")
        val old = System.currentTimeMillis() - 172_800_000L
        for (file in listOf(original, filtered, orphan)) assertTrue(file.setLastModified(old))
        store.latest()
        assertTrue(original.exists()); assertTrue(filtered.exists()); assertFalse(orphan.exists())
    }
    @Test fun discardRemovesBothOwnedVersions() = withStore { root, store, _ ->
        val original = pdf(root, "a"); store.retain(original, 1)
        val filtered = pdf(root, "b"); store.publishFilter(original.path, original, filtered)
        store.discard(filtered.path)
        assertNull(store.latest()); assertFalse(original.exists()); assertFalse(filtered.exists())
    }
    @Test fun legacyReceiptCanBeFilteredAndRestored() = withStore { root, store, prefs ->
        val original = pdf(root, "a")
        prefs.edit().putString("path", original.path).putInt("pages", 1).commit()
        assertEquals("original", store.latest()!!["filter"])
        val filtered = pdf(root, "b"); store.publishFilter(original.path, original, filtered)
        store.restoreOriginal(filtered.path)
        assertEquals(original.path, store.latest()!!["path"]); assertTrue(original.exists())
    }

    class MemoryPreferences : SharedPreferences {
        private var values = mutableMapOf<String, Any?>()
        var failNextCommit = false
        override fun getAll(): MutableMap<String, *> = values.toMutableMap()
        override fun getString(key: String?, defValue: String?) = values[key] as String? ?: defValue
        @Suppress("UNCHECKED_CAST")
        override fun getStringSet(key: String?, defValues: MutableSet<String>?) = (values[key] as Set<String>?)?.toMutableSet() ?: defValues
        override fun getInt(key: String?, defValue: Int) = values[key] as Int? ?: defValue
        override fun getLong(key: String?, defValue: Long) = values[key] as Long? ?: defValue
        override fun getFloat(key: String?, defValue: Float) = values[key] as Float? ?: defValue
        override fun getBoolean(key: String?, defValue: Boolean) = values[key] as Boolean? ?: defValue
        override fun contains(key: String?) = values.containsKey(key)
        override fun registerOnSharedPreferenceChangeListener(listener: SharedPreferences.OnSharedPreferenceChangeListener?) {}
        override fun unregisterOnSharedPreferenceChangeListener(listener: SharedPreferences.OnSharedPreferenceChangeListener?) {}
        override fun edit(): SharedPreferences.Editor = object : SharedPreferences.Editor {
            val patch = mutableMapOf<String, Any?>(); var cleared = false
            override fun putString(key: String?, value: String?) = apply { patch[key!!] = value }
            override fun putStringSet(key: String?, values: MutableSet<String>?) = apply { patch[key!!] = values?.toSet() }
            override fun putInt(key: String?, value: Int) = apply { patch[key!!] = value }
            override fun putLong(key: String?, value: Long) = apply { patch[key!!] = value }
            override fun putFloat(key: String?, value: Float) = apply { patch[key!!] = value }
            override fun putBoolean(key: String?, value: Boolean) = apply { patch[key!!] = value }
            override fun remove(key: String?) = apply { patch[key!!] = null }
            override fun clear() = apply { cleared = true }
            override fun commit(): Boolean {
                if (cleared) values.clear()
                for ((key, value) in patch) { if (value == null) values.remove(key) else values[key] = value }
                if (failNextCommit) { failNextCommit = false; return false }
                return true
            }
            override fun apply() { commit() }
        }
    }
}
