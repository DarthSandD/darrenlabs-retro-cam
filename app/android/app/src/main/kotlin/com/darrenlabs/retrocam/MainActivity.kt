package com.darrenlabs.retrocam

import android.content.Context
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.os.Build
import android.view.OrientationEventListener
import android.view.Surface
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executor
import java.util.concurrent.Executors

/**
 * Channel between the Flutter UI and the native photo engine.
 *
 * Methods:
 * - developPhoto: camera files in, one finished JPEG out (PhotoEngine).
 * - exposureStats: how much of a shot is blown out or crushed, so
 *   HDR only takes extra frames when the scene needs them.
 * - deviceTurns: clockwise quarter turns the phone is held at. The
 *   screen stays portrait, so this is the only way to know.
 * - cameraCapabilities: what Camera2 reports for each lens.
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
                        val stats = PhotoEngine.exposureStats(call.required("path"))
                        mapOf("highlights" to stats.highlights, "shadows" to stats.shadows)
                    }
                    "deviceTurns" -> result.success(deviceTurns())
                    "cameraCapabilities" -> run(quick, result, "CAPABILITIES_FAILED") {
                        cameraCapabilities()
                    }
                    else -> result.notImplemented()
                }
            }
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
            mode = if (call.argument<Boolean>("night") == true) MergeMode.NIGHT else MergeMode.HDR,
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
            ),
            frame = call.required("frame"),
        )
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
