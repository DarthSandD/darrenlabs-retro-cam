package com.darrenlabs.retrocam

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream

/**
 * Camellia native camera engine, step 1 (v43).
 *
 * Stock cameras keep the heavy work native: Samsung and GCam run
 * Kotlin/Java on top with C/C++ underneath, Apple runs Swift with
 * Metal underneath. Camellia's Dart per-pixel loops were the wrong
 * layer for that work, so the capture enhance pass (HDR tone map
 * plus unsharp mask, same math as the Dart fallback in filters.dart)
 * now runs here in Kotlin on a background thread, and Dart only
 * falls back to its own loops when this channel is unavailable.
 *
 * cameraCapabilities reports what the phone actually exposes
 * (physical lenses, focal lengths, RAW, hardware level) so the
 * next native step, Camera2 burst capture, can be built against
 * real device facts instead of guesses.
 */
class MainActivity : FlutterActivity() {

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "enhancePhoto" -> {
                        val bytes = call.argument<ByteArray>("bytes")
                        if (bytes == null) {
                            result.error("BAD_ARGS", "bytes is required", null)
                        } else {
                            val amount = call.argument<Double>("amount") ?: 0.35
                            val strength = call.argument<Double>("strength") ?: 1.0
                            Thread {
                                try {
                                    val out = enhancePhoto(bytes, amount, strength)
                                    runOnUiThread { result.success(out) }
                                } catch (e: Exception) {
                                    runOnUiThread {
                                        result.error("ENHANCE_FAILED", e.message, null)
                                    }
                                }
                            }.start()
                        }
                    }
                    "cameraCapabilities" -> {
                        try {
                            result.success(cameraCapabilities())
                        } catch (e: Exception) {
                            result.error("CAPABILITIES_FAILED", e.message, null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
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

    private fun enhancePhoto(bytes: ByteArray, amount: Double, strength: Double): ByteArray {
        var bitmap = BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
            ?: throw IllegalArgumentException("Could not decode photo")
        val longest = maxOf(bitmap.width, bitmap.height)
        if (longest > 4000) {
            val scale = 4000.0 / longest
            val scaled = Bitmap.createScaledBitmap(
                bitmap,
                (bitmap.width * scale).toInt().coerceAtLeast(1),
                (bitmap.height * scale).toInt().coerceAtLeast(1),
                true
            )
            if (scaled !== bitmap) bitmap.recycle()
            bitmap = scaled
        }
        val width = bitmap.width
        val height = bitmap.height
        val pixels = IntArray(width * height)
        bitmap.getPixels(pixels, 0, width, 0, 0, width, height)
        bitmap.recycle()

        // HDR tone map, same curve as hdrToneMap in filters.dart:
        // lift shadows toward mid grey, tame highlights.
        for (i in pixels.indices) {
            val p = pixels[i]
            val r = tone(((p shr 16) and 0xFF).toDouble(), strength)
            val g = tone(((p shr 8) and 0xFF).toDouble(), strength)
            val b = tone((p and 0xFF).toDouble(), strength)
            pixels[i] = (0xFF shl 24) or (r shl 16) or (g shl 8) or b
        }

        // Unsharp mask, same math as sharpenImage in filters.dart:
        // out = orig + amount * (orig - 3x3 box blur).
        val outPixels = pixels.copyOf()
        if (width >= 3 && height >= 3 && amount > 0.0) {
            for (y in 0 until height) {
                for (x in 0 until width) {
                    var sr = 0.0
                    var sg = 0.0
                    var sb = 0.0
                    var n = 0.0
                    for (dy in -1..1) {
                        for (dx in -1..1) {
                            val nx = x + dx
                            val ny = y + dy
                            if (nx < 0 || ny < 0 || nx >= width || ny >= height) continue
                            val q = pixels[ny * width + nx]
                            sr += ((q shr 16) and 0xFF).toDouble()
                            sg += ((q shr 8) and 0xFF).toDouble()
                            sb += (q and 0xFF).toDouble()
                            n += 1.0
                        }
                    }
                    val p = pixels[y * width + x]
                    val r = clamp255(
                        ((p shr 16) and 0xFF) + (((p shr 16) and 0xFF) - sr / n) * amount
                    )
                    val g = clamp255(
                        ((p shr 8) and 0xFF) + (((p shr 8) and 0xFF) - sg / n) * amount
                    )
                    val b = clamp255(
                        (p and 0xFF) + ((p and 0xFF) - sb / n) * amount
                    )
                    outPixels[y * width + x] =
                        (0xFF shl 24) or (r shl 16) or (g shl 8) or b
                }
            }
        }

        val outBitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        outBitmap.setPixels(outPixels, 0, width, 0, 0, width, height)
        val stream = ByteArrayOutputStream()
        outBitmap.compress(Bitmap.CompressFormat.JPEG, 95, stream)
        outBitmap.recycle()
        return stream.toByteArray()
    }

    private fun tone(v: Double, strength: Double): Int {
        val lifted = when {
            v < 128.0 -> v + (128.0 - v) * 0.18 * strength
            v > 200.0 -> v - (v - 200.0) * 0.12 * strength
            else -> v
        }
        return clamp255(lifted)
    }

    private fun clamp255(v: Double): Int {
        return Math.round(v).toInt().coerceIn(0, 255)
    }

    companion object {
        private const val CHANNEL = "com.darrenlabs.retrocam/native"
    }
}
