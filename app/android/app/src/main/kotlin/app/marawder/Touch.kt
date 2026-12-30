package app.marawder

import android.content.Context
import android.os.Build
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.VibrationEffect.Composition
import android.os.Vibrator
import android.os.VibratorManager

/**
 * What the hand feels: see touch.dart. Good motors play composed effects, the others a
 * waveform, and the simplest ones a click. The system setting for touch vibrations applies.
 */
class Touch(context: Context) {
    private val vibrator: Vibrator = if (Build.VERSION.SDK_INT >= 31) {
        context.getSystemService(VibratorManager::class.java).defaultVibrator
    } else {
        @Suppress("DEPRECATION")
        context.getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
    }

    /** A primitive, how strong, and how long after the one before. */
    private class Note(val primitive: Int, val force: Float, val after: Int = 0)

    private val rich = Build.VERSION.SDK_INT >= 31 && vibrator.areAllPrimitivesSupported(
        Composition.PRIMITIVE_CLICK,
        Composition.PRIMITIVE_TICK,
        Composition.PRIMITIVE_LOW_TICK,
        Composition.PRIMITIVE_THUD,
        Composition.PRIMITIVE_QUICK_RISE,
        Composition.PRIMITIVE_QUICK_FALL,
    )

    fun play(what: String, force: Float) {
        if (!vibrator.hasVibrator()) return
        val f = force.coerceIn(0.05f, 5f)
        val effect = when {
            rich -> composed(what, f)
            vibrator.hasAmplitudeControl() -> waveform(what, f)
            else -> simple(what)
        } ?: return
        if (Build.VERSION.SDK_INT >= 33) {
            vibrator.vibrate(effect, VibrationAttributes.createForUsage(VibrationAttributes.USAGE_TOUCH))
        } else {
            vibrator.vibrate(effect)
        }
    }

    private fun composed(what: String, f: Float): VibrationEffect? {
        if (Build.VERSION.SDK_INT < 31) return null
        val click = Composition.PRIMITIVE_CLICK
        val tick = Composition.PRIMITIVE_TICK
        val low = Composition.PRIMITIVE_LOW_TICK
        val thud = Composition.PRIMITIVE_THUD
        val notes = when (what) {
            "tick" -> listOf(Note(tick, 0.7f))
            "pull" -> listOf(Note(low, 0.25f + 0.6f * f.coerceAtMost(1f)))
            "armed" -> listOf(Note(click, 0.85f))
            "eased" -> listOf(Note(low, 0.5f))
            "stamp" -> listOf(Note(thud, 1f), Note(tick, 0.5f, 40))
            "strike" -> listOf(Note(Composition.PRIMITIVE_QUICK_FALL, 0.8f), Note(click, 1f, 30))
            "stars" -> List(f.toInt().coerceIn(1, 5)) { Note(tick, 0.45f + 0.13f * it, if (it == 0) 0 else 55) }
            "undo" -> listOf(Note(Composition.PRIMITIVE_QUICK_RISE, 0.6f), Note(tick, 0.6f))
            "unfold" -> listOf(Note(low, 0.6f, 120), Note(thud, 0.35f, 330), Note(low, 0.6f, 40), Note(thud, 0.5f, 120))
            "arrive" -> listOf(
                Note(thud, 1f, 60),
                Note(tick, 0.7f, 90), Note(tick, 0.45f, 90), Note(tick, 0.25f, 90),
            )
            else -> return null
        }
        val composition = VibrationEffect.startComposition()
        for (n in notes) composition.addPrimitive(n.primitive, n.force, n.after)
        return composition.compose()
    }

    /** Silence, then vibration, and so on; strengths from 0 to 255. */
    private fun waveform(what: String, f: Float): VibrationEffect? {
        val (times, forces) = when (what) {
            "tick" -> longArrayOf(12) to intArrayOf(90)
            "pull" -> longArrayOf(9) to intArrayOf((35 + 75 * f.coerceAtMost(1f)).toInt())
            "armed" -> longArrayOf(20) to intArrayOf(190)
            "eased" -> longArrayOf(10) to intArrayOf(60)
            "stamp" -> longArrayOf(34, 40, 12) to intArrayOf(255, 0, 90)
            "strike" -> longArrayOf(16, 60, 24) to intArrayOf(150, 0, 230)
            "stars" -> {
                val n = f.toInt().coerceIn(1, 5)
                LongArray(n * 2) { if (it % 2 == 0) 12L else 55L } to
                    IntArray(n * 2) { if (it % 2 == 0) 80 + it * 18 else 0 }
            }
            "undo" -> longArrayOf(10, 40, 14) to intArrayOf(60, 0, 120)
            "unfold" -> longArrayOf(120, 14, 330, 22, 160, 26) to intArrayOf(0, 60, 0, 110, 0, 150)
            "arrive" -> longArrayOf(60, 40, 80, 14, 90, 12) to intArrayOf(0, 255, 0, 130, 0, 80)
            else -> return null
        }
        return VibrationEffect.createWaveform(times, forces, -1)
    }

    private fun simple(what: String): VibrationEffect? = when (what) {
        "pull", "eased" -> null
        "tick", "undo", "stars", "unfold" -> VibrationEffect.EFFECT_TICK
        "armed" -> VibrationEffect.EFFECT_CLICK
        "strike" -> VibrationEffect.EFFECT_DOUBLE_CLICK
        else -> VibrationEffect.EFFECT_HEAVY_CLICK
    }?.let(VibrationEffect::createPredefined)
}
