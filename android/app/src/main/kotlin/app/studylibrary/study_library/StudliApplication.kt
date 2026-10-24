package app.studylibrary.study_library

import android.app.Application
import android.os.Handler
import android.os.Looper
import android.os.StatFs
import app.studli.runtime.StudliRuntimePlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.ThreadPoolExecutor
import java.util.concurrent.TimeUnit

/** Owns only context-safe work. Dialogs and pickers remain in MainActivity. */
class StudliApplication : Application(), StudliRuntimePlugin.Host {
    private val main = Handler(Looper.getMainLooper())
    private val runtimeWorker = ThreadPoolExecutor(
        0, 1, 30L, TimeUnit.SECONDS, LinkedBlockingQueue<Runnable>(),
    )

    override fun onRuntimeCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method !in setOf("freeSpace", "timetableReminders")) {
            result.notImplemented()
            return
        }
        runtimeWorker.execute {
            try {
                val value: Any? = when (call.method) {
                    "freeSpace" -> StatFs(filesDir.path).availableBytes
                    else -> {
                        val reminders = call.argument<List<Map<String, Any>>>("reminders").orEmpty()
                            .mapNotNull { ClassReminder.fromMap(it) }
                        ClassReminder.sync(this, call.argument<Boolean>("enabled") == true,
                            call.argument<Int>("lead") ?: 15, reminders)
                        null
                    }
                }
                main.post { result.success(value) }
            } catch (error: Exception) {
                main.post { result.error("runtime", "Android scheduling or storage check failed.", error.javaClass.simpleName) }
            }
        }
    }
}
