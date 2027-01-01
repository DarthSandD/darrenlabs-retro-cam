package com.darrenlabs.retrocam

import android.app.ActivityManager
import android.content.Context
import android.hardware.camera2.CameraCharacteristics
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.hardware.camera2.CameraManager
import android.os.Build
import android.view.OrientationEventListener
import android.view.Surface
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executor
import java.util.concurrent.Executors

/**
 * Channel between the Flutter UI and the native photo engine.
 *
 * Methods:
 * - developPhoto: camera files in, one finished JPEG out (PhotoEngine).
 * - exposureStats: how much of a shot is blown out or crushed, how
 *   bright it is, and its ISO, to decide which extra frames to take.
 * - deviceTurns: clockwise quarter turns the phone is held at. The
 *   screen stays portrait, so this is the only way to know.
 * - cameraCapabilities: what Camera2 reports for each lens.
 *
 * A second channel streams the tilt for the level line, only while
 * the level is on screen.
 *
 * Every failure, including running out of memory, comes back as a
 * channel error, and Dart then finishes the photo on its own.
 */
class MainActivity : FlutterActivity() {

    private var orientationListener: OrientationEventListener? = null

    @Volatile
    private var heldDegrees = 0

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "developPhoto" -> run(developer, result, "DEVELOP_FAILED") {
                        PhotoEngine.develop(developRequest(call))
                    }
                    "exposureStats" -> run(quick, result, "STATS_FAILED") {
                        val scene = PhotoEngine.scene(call.required("path"))
                        buildMap {
                            put("highlights", scene.exposure.highlights)
                            put("shadows", scene.exposure.shadows)
                            put("brightness", scene.brightness)
                            scene.iso?.let { put("iso", it.toDouble()) }
                        }
                    }
                    "deviceTurns" -> result.success(deviceTurns())
                    "cameraCapabilities" -> run(quick, result, "CAPABILITIES_FAILED") {
                        cameraCapabilities()
                    }
                    else -> result.notImplemented()
                }
            }
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "$CHANNEL/tilt")
            .setStreamHandler(Tilt(getSystemService(Context.SENSOR_SERVICE) as SensorManager))
    }

    override fun onResume() {
        super.onResume()
        val listener = orientationListener ?: object : OrientationEventListener(this) {
            override fun onOrientationChanged(degrees: Int) {
                heldDegrees = settleDegrees(heldDegrees, degrees)
            }
        }.also { orientationListener = it }
        if (listener.canDetectOrientation()) listener.enable()
    }

    override fun onPause() {
        orientationListener?.disable()
        super.onPause()
    }

    private fun run(on: Executor, result: MethodChannel.Result, code: String, work: () -> Any) {
        on.execute {
            try {
                val value = work()
                runOnUiThread { result.success(value) }
            } catch (e: Throwable) {
                // Throwable, not Exception: OutOfMemoryError is an Error
                // and used to take the whole app down from here.
                runOnUiThread { result.error(code, e.toString(), null) }
            }
        }
    }

    private fun <T : Any> MethodCall.required(name: String): T =
        argument<T>(name) ?: throw IllegalArgumentException("$name is required")

    private fun developRequest(call: MethodCall): PhotoEngine.Request {
        val matrix = call.required<List<Double>>("matrix")
        require(matrix.size == 20) { "matrix needs 20 values" }
        val frames = call.required<List<String>>("frames")
        require(frames.isNotEmpty()) { "frames is empty" }
        fun float(name: String) = call.required<Double>(name).toFloat()
        return PhotoEngine.Request(
            frames = frames,
            outPath = call.required("out"),
            aspect = call.argument<Double>("aspect"),
            turns = call.argument<Int>("turns") ?: 0,
            maxDim = call.required("maxDim"),
            look = Look(
                matrix = FloatArray(20) { matrix[it].toFloat() },
                vignette = float("vignette"),
                grain = float("grain"),
                seed = call.required("seed"),
                scanlines = call.required("scanlines"),
                lut = float("lut"),
                tone = float("tone"),
                sharpen = float("sharpen"),
                denoise = call.argument<Boolean>("denoise") ?: true,
            ),
            frame = call.required("frame"),
            room = ::framesThatFit,
            version = packageManager.getPackageInfo(packageName, 0).versionName ?: "",
        )
    }

    /** Decoded frames live in native memory, so ask the system, not the Java heap. */
    private fun framesThatFit(bytes: Long): Int {
        val memory = ActivityManager.MemoryInfo()
        (getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager).getMemoryInfo(memory)
        // The first frame is already decoded. Keep room for the result
        // and for the frame border, and stay clear of the system limit.
        val free = memory.availMem - memory.threshold - (150L shl 20)
        return 1 + ((free / bytes) - 2).coerceIn(0, 16).toInt()
    }

    /** The plugin already corrects for the display rotation, so only the rest is reported. */
    private fun deviceTurns(): Int {
        @Suppress("DEPRECATION")
        val display = when (windowManager.defaultDisplay.rotation) {
            Surface.ROTATION_90 -> 90
            Surface.ROTATION_180 -> 180
            Surface.ROTATION_270 -> 270
            else -> 0
        }
        return ((heldDegrees + display) % 360) / 90
    }

    private fun cameraCapabilities(): Map<String, Any> {
        val manager = getSystemService(Context.CAMERA_SERVICE) as CameraManager
        val cameras = mutableListOf<Map<String, Any>>()
        for (id in manager.cameraIdList) {
            val chars = manager.getCameraCharacteristics(id)
            val capabilities =
                chars.get(CameraCharacteristics.REQUEST_AVAILABLE_CAPABILITIES)
            val focalLengths =
                chars.get(CameraCharacteristics.LENS_INFO_AVAILABLE_FOCAL_LENGTHS)
            val sensorSize =
                chars.get(CameraCharacteristics.SENSOR_INFO_PHYSICAL_SIZE)
            val physicalIds: List<String> =
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                    chars.physicalCameraIds.toList()
                } else {
                    emptyList()
                }
            cameras.add(
                mapOf(
                    "id" to id,
                    "facing" to (chars.get(CameraCharacteristics.LENS_FACING) ?: -1),
                    "hardwareLevel" to
                        (chars.get(CameraCharacteristics.INFO_SUPPORTED_HARDWARE_LEVEL)
                            ?: -1),
                    "rawCapable" to
                        (capabilities?.contains(
                            CameraCharacteristics.REQUEST_AVAILABLE_CAPABILITIES_RAW
                        ) ?: false),
                    "focalLengthsMm" to
                        (focalLengths?.map { it.toDouble() } ?: emptyList<Double>()),
                    "sensorWidthMm" to (sensorSize?.width?.toDouble() ?: 0.0),
                    "sensorHeightMm" to (sensorSize?.height?.toDouble() ?: 0.0),
                    "physicalIds" to physicalIds
                )
            )
        }
        return mapOf("cameras" to cameras)
    }

    companion object {
        private const val CHANNEL = "com.darrenlabs.retrocam/native"

        /** One thread, so two photos never hold full-size bitmaps at once. */
        private val developer = Executors.newSingleThreadExecutor()

        /** Small jobs the shutter waits for. They must not queue behind a photo. */
        private val quick = Executors.newSingleThreadExecutor()
    }
}

/**
 * Snap a sensor angle to 0, 90, 180 or 270. Keeps the last answer
 * when the phone lies flat (-1) or sits between two positions, so a
 * slight tilt never turns a portrait photo.
 */
fun settleDegrees(last: Int, degrees: Int): Int {
    if (degrees < 0) return last
    val nearest = ((degrees + 45) / 90 * 90) % 360
    val distance = Math.abs(degrees - nearest).let { minOf(it, 360 - it) }
    return if (distance <= 35) nearest else last
}

/** Streams how far the phone is turned, in clockwise degrees. */
private class Tilt(private val sensors: SensorManager) : EventChannel.StreamHandler, SensorEventListener {
    private var sink: EventChannel.EventSink? = null

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        val sensor = sensors.getDefaultSensor(Sensor.TYPE_GRAVITY) ?: sensors.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)
        if (sensor == null) {
            events.endOfStream()
            return
        }
        sink = events
        sensors.registerListener(this, sensor, SensorManager.SENSOR_DELAY_UI)
    }

    override fun onCancel(arguments: Any?) {
        sensors.unregisterListener(this)
        sink = null
    }

    override fun onSensorChanged(event: SensorEvent) {
        sink?.success(tiltDegrees(event.values[0], event.values[1], event.values[2]))
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) = Unit
}

/** Null when the phone points at the floor or the sky: there is no horizon then. */
fun tiltDegrees(x: Float, y: Float, z: Float): Double? {
    val across = Math.hypot(x.toDouble(), y.toDouble())
    if (across < Math.abs(z) * 0.5 || across < 1) return null
    return Math.toDegrees(Math.atan2(-x.toDouble(), y.toDouble()))
}
