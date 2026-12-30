package app.marawder

import android.app.Activity
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.view.Surface
import io.flutter.plugin.common.EventChannel

/** Which way the phone leans, along the sides of the screen as it is shown: see light.dart. */
class Lean(private val activity: Activity) : EventChannel.StreamHandler, SensorEventListener {
    private val manager = activity.getSystemService(SensorManager::class.java)
    private var sink: EventChannel.EventSink? = null

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        val sensor = manager.getDefaultSensor(Sensor.TYPE_GRAVITY)
            ?: manager.getDefaultSensor(Sensor.TYPE_ACCELEROMETER) ?: return
        sink = events
        manager.registerListener(this, sensor, SensorManager.SENSOR_DELAY_GAME)
    }

    override fun onCancel(arguments: Any?) {
        manager.unregisterListener(this)
        sink = null
    }

    override fun onSensorChanged(event: SensorEvent) {
        val x = event.values[0] / SensorManager.GRAVITY_EARTH
        val y = event.values[1] / SensorManager.GRAVITY_EARTH
        @Suppress("DEPRECATION")
        val lean = when (activity.windowManager.defaultDisplay.rotation) {
            Surface.ROTATION_90 -> doubleArrayOf(-y.toDouble(), x.toDouble())
            Surface.ROTATION_180 -> doubleArrayOf(-x.toDouble(), -y.toDouble())
            Surface.ROTATION_270 -> doubleArrayOf(y.toDouble(), -x.toDouble())
            else -> doubleArrayOf(x.toDouble(), y.toDouble())
        }
        sink?.success(lean)
    }

    override fun onAccuracyChanged(sensor: Sensor, accuracy: Int) = Unit
}
