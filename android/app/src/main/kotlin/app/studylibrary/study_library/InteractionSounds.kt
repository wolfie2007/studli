package app.studylibrary.study_library

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.SoundPool
import android.os.SystemClock
import android.provider.Settings

/** Short, preloaded effects that respect Android's sound and ringer settings. */
class InteractionSounds(private val context: Context) {
    private val pool = SoundPool.Builder()
        .setMaxStreams(3)
        .setAudioAttributes(AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build())
        .build()
    private val loaded = mutableSetOf<Int>()
    private val tick: Int
    private val result: Int
    private var lastTick = 0L

    init {
        pool.setOnLoadCompleteListener { _, sample, status ->
            if (status == 0) loaded.add(sample)
        }
        tick = pool.load(context, R.raw.studli_tick, 1)
        result = pool.load(context, R.raw.studli_result, 1)
    }

    fun play(name: String) {
        val audio = context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager ?: return
        if (audio.ringerMode != AudioManager.RINGER_MODE_NORMAL) return
        if (Settings.System.getInt(context.contentResolver, Settings.System.SOUND_EFFECTS_ENABLED, 1) == 0) return
        val sample = when (name) {
            "tick" -> tick
            "result" -> result
            else -> return
        }
        if (!loaded.contains(sample)) return
        if (name == "tick") {
            val now = SystemClock.elapsedRealtime()
            if (now - lastTick < 80) return
            lastTick = now
        }
        pool.play(sample, 0.7f, 0.7f, 1, 0, 1f)
    }

    fun release() = pool.release()
}
