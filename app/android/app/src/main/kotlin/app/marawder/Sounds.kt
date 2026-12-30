package app.marawder

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.SoundPool
import io.flutter.FlutterInjector

/** Paper, wax and pen, made by tool/sounds.py. Silent as soon as the phone is. */
class Sounds(private val context: Context) {
    private val audio = context.getSystemService(AudioManager::class.java)
    private val pool = SoundPool.Builder().setMaxStreams(4).setAudioAttributes(
        AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
    ).build()
    private val loaded = mutableMapOf<String, Int>()
    private val waiting = mutableMapOf<Int, Float>()

    init {
        // The first time, it is played as soon as it is read.
        pool.setOnLoadCompleteListener { _, id, status ->
            val rate = waiting.remove(id)
            if (status == 0 && rate != null) pool.play(id, 1f, 1f, 1, 0, rate)
        }
    }

    fun play(name: String, rate: Float) {
        if (audio.ringerMode != AudioManager.RINGER_MODE_NORMAL) return
        val id = loaded[name]
        if (id != null) {
            pool.play(id, 1f, 1f, 1, 0, rate)
            return
        }
        val key = FlutterInjector.instance().flutterLoader().getLookupKeyForAsset("assets/sounds/$name.ogg")
        context.assets.openFd(key).use {
            val new = pool.load(it, 1)
            loaded[name] = new
            waiting[new] = rate
        }
    }

    fun release() = pool.release()
}
