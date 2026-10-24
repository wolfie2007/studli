package app.studylibrary.study_library

import java.io.File

object IncomingRetention {
    fun clean(folder: File, queuedPaths: Set<String>, now: Long) {
        val pinned = queuedPaths.map { File(it).canonicalPath }.toSet()
        folder.listFiles()?.filter {
            it.isFile && it.canonicalPath !in pinned && now - it.lastModified() > 7L * 86400000
        }?.forEach { it.delete() }
    }
}
