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

    private fun has(primitive: Int) = Build.VERSION.SDK_INT >= 30 && vibrator.areAllPrimitivesSupported(primitive)

    // Few motors play them all: the others stand in for those that are missing.
    private val click = Composition.PRIMITIVE_CLICK
    private val tick = Composition.PRIMITIVE_TICK
    private val rich = has(click) && has(tick)
    private val low = if (has(Composition.PRIMITIVE_LOW_TICK)) Composition.PRIMITIVE_LOW_TICK else tick
    private val thud = if (has(Composition.PRIMITIVE_THUD)) Composition.PRIMITIVE_THUD else click
    private val fall = if (has(Composition.PRIMITIVE_QUICK_FALL)) Composition.PRIMITIVE_QUICK_FALL else click
    private val rise = if (has(Composition.PRIMITIVE_QUICK_RISE)) Composition.PRIMITIVE_QUICK_RISE else tick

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
        if (Build.VERSION.SDK_INT < 30) return null
        val notes = when (what) {
            "tick" -> listOf(Note(click, 0.55f))
            "notch" -> listOf(Note(tick, 0.65f))
            "edge" -> listOf(Note(thud, 0.35f + 0.35f * f.coerceAtMost(1f)))
            "pull" -> listOf(Note(tick, 0.4f + 0.6f * f.coerceAtMost(1f)))
            "armed" -> listOf(Note(click, 1f))
            "eased" -> listOf(Note(low, 0.8f))
            "stamp" -> listOf(Note(thud, 1f), Note(click, 0.8f, 40))
            "strike" -> listOf(Note(fall, 1f), Note(click, 1f, 60))
            "stars" -> List(f.toInt().coerceIn(1, 5)) { Note(click, 0.4f + 0.15f * it, if (it == 0) 0 else 60) }
            "undo" -> listOf(Note(rise, 0.8f), Note(click, 0.7f, 20))
            "unfold" -> listOf(Note(tick, 0.8f, 120), Note(thud, 0.5f, 330), Note(tick, 0.8f, 40), Note(thud, 0.8f, 120))
            "arrive" -> listOf(Note(thud, 1f, 60), Note(click, 0.8f, 90), Note(click, 0.5f, 90), Note(tick, 0.5f, 90))
            else -> return null
        }
        val composition = VibrationEffect.startComposition()
        for (n in notes) composition.addPrimitive(n.primitive, n.force, n.after)
        return composition.compose()
    }

    /**
     * Strengths go from 0 to 255. Under some 15 ms most motors have not started to move, so
     * single taps are left to the effects the maker tuned.
     */
    private fun waveform(what: String, f: Float): VibrationEffect? {
        val (times, forces) = when (what) {
            "pull" -> longArrayOf(16) to intArrayOf((80 + 130 * f.coerceAtMost(1f)).toInt())
            "edge" -> longArrayOf(26) to intArrayOf((110 + 90 * f.coerceAtMost(1f)).toInt())
            "eased" -> longArrayOf(18) to intArrayOf(110)
            "stamp" -> longArrayOf(42, 45, 20) to intArrayOf(255, 0, 170)
            "strike" -> longArrayOf(24, 70, 34) to intArrayOf(200, 0, 255)
            "stars" -> {
                val n = f.toInt().coerceIn(1, 5)
                LongArray(n * 2) { if (it % 2 == 0) 18L else 60L } to
                    IntArray(n * 2) { if (it % 2 == 0) 130 + it * 15 else 0 }
            }
            "undo" -> longArrayOf(16, 40, 22) to intArrayOf(120, 0, 200)
            "unfold" -> longArrayOf(120, 20, 330, 30, 160, 36) to intArrayOf(0, 120, 0, 180, 0, 230)
            "arrive" -> longArrayOf(60, 45, 80, 22, 90, 18) to intArrayOf(0, 255, 0, 190, 0, 130)
            else -> return simple(what)
        }
        return VibrationEffect.createWaveform(times, forces, -1)
    }

    private fun simple(what: String): VibrationEffect = VibrationEffect.createPredefined(
        when (what) {
            "notch", "pull", "eased" -> VibrationEffect.EFFECT_TICK
            "tick", "undo", "stars", "unfold", "edge" -> VibrationEffect.EFFECT_CLICK
            "strike" -> VibrationEffect.EFFECT_DOUBLE_CLICK
            else -> VibrationEffect.EFFECT_HEAVY_CLICK
        },
    )
}
