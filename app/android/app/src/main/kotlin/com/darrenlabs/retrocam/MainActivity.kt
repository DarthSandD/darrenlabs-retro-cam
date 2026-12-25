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
                    "mergeHdr" -> {
                        val frames = (call.argument<List<*>>("frames") ?: emptyList<Any>())
                            .filterIsInstance<ByteArray>()
                        if (frames.size < 2) {
                            result.error("BAD_ARGS", "need at least 2 frames", null)
                        } else {
                            Thread {
                                try {
                                    val out = mergeHdr(frames)
                                    runOnUiThread { result.success(out) }
                                } catch (e: Exception) {
                                    runOnUiThread {
                                        result.error("MERGE_FAILED", e.message, null)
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

    /**
     * Aligned exposure fusion, v44. Same math as mergeHdrFrames in
     * filters.dart: each frame aligned to the middle frame by an
     * integer shift search, then per-pixel weighted by exposure
     * and saturation. Kotlin IntArray loops on a background thread
     * replace the Dart isolate merge, which was the slowest part
     * of an HDR capture. Dart remains the fallback.
     */
    private fun mergeHdr(frameBytes: List<ByteArray>): ByteArray {
        val bitmaps = frameBytes.mapNotNull { bytes ->
            BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
        }
        if (bitmaps.size < 2) throw IllegalArgumentException("Could not decode HDR bracket")
        val width = bitmaps.minOf { it.width }.coerceAtMost(4000)
        val height = bitmaps.minOf { it.height }
        val scaledHeight = if (bitmaps.minOf { it.width } > 4000) {
            (height.toDouble() * 4000.0 / bitmaps.minOf { it.width }).toInt().coerceAtLeast(1)
        } else {
            height
        }
        val frames = bitmaps.map { bitmap ->
            val scaled = if (bitmap.width == width && bitmap.height == scaledHeight) {
                bitmap
            } else {
                Bitmap.createScaledBitmap(bitmap, width, scaledHeight, true)
            }
            val pixels = IntArray(width * scaledHeight)
            scaled.getPixels(pixels, 0, width, 0, 0, width, scaledHeight)
            if (scaled !== bitmap) scaled.recycle()
            bitmap.recycle()
            pixels
        }
        val referenceIndex = frames.size / 2
        val shifts = frames.mapIndexed { index, pixels ->
            if (index == referenceIndex) {
                intArrayOf(0, 0)
            } else {
                estimateShift(frames[referenceIndex], pixels, width, scaledHeight)
            }
        }
        val out = IntArray(width * scaledHeight)
        for (y in 0 until scaledHeight) {
            for (x in 0 until width) {
                var sr = 0.0
                var sg = 0.0
                var sb = 0.0
                var sw = 0.0
                for (i in frames.indices) {
                    val sx = x + shifts[i][0]
                    val sy = y + shifts[i][1]
                    if (sx < 0 || sy < 0 || sx >= width || sy >= scaledHeight) continue
                    val p = frames[i][sy * width + sx]
                    val r = (p shr 16) and 0xFF
                    val g = (p shr 8) and 0xFF
                    val b = p and 0xFF
                    val lum = (0.299 * r + 0.587 * g + 0.114 * b) / 255.0
                    val d = lum - 0.5
                    val exposed = Math.exp(-(d * d) / (2 * 0.2 * 0.2))
                    val sat = (maxOf(r, g, b) - minOf(r, g, b)) / 255.0
                    val weight = exposed * (0.5 + sat)
                    sr += r * weight
                    sg += g * weight
                    sb += b * weight
                    sw += weight
                }
                out[y * width + x] = if (sw <= 0.0) {
                    frames[referenceIndex][y * width + x]
                } else {
                    (0xFF shl 24) or
                        (clamp255(sr / sw) shl 16) or
                        (clamp255(sg / sw) shl 8) or
                        clamp255(sb / sw)
                }
            }
        }
        val outBitmap = Bitmap.createBitmap(width, scaledHeight, Bitmap.Config.ARGB_8888)
        outBitmap.setPixels(out, 0, width, 0, 0, width, scaledHeight)
        val stream = ByteArrayOutputStream()
        outBitmap.compress(Bitmap.CompressFormat.JPEG, 95, stream)
        outBitmap.recycle()
        return stream.toByteArray()
    }

    private fun estimateShift(
        reference: IntArray,
        frame: IntArray,
        width: Int,
        height: Int
    ): IntArray {
        val step = 4
        val maxShift = 24
        if (width < 32 || height < 32) return intArrayOf(0, 0)
        fun lum(pixels: IntArray, x: Int, y: Int): Double {
            val p = pixels[y * width + x]
            return 0.299 * ((p shr 16) and 0xFF) +
                0.587 * ((p shr 8) and 0xFF) +
                0.114 * (p and 0xFF)
        }
        var bestDx = 0
        var bestDy = 0
        var bestScore = Double.MAX_VALUE
        var dy = -maxShift
        while (dy <= maxShift) {
            var dx = -maxShift
            while (dx <= maxShift) {
                var sum = 0.0
                var sumSq = 0.0
                var n = 0
                var y = maxShift
                while (y < height - maxShift) {
                    var x = maxShift
                    while (x < width - maxShift) {
                        val diff = lum(frame, x + dx, y + dy) - lum(reference, x, y)
                        sum += diff
                        sumSq += diff * diff
                        n++
                        x += step * 2
                    }
                    y += step * 2
                }
                if (n > 0) {
                    val mean = sum / n
                    val score = sumSq / n - mean * mean
                    if (score < bestScore) {
                        bestScore = score
                        bestDx = dx
                        bestDy = dy
                    }
                }
                dx += step
            }
            dy += step
        }
        return intArrayOf(bestDx, bestDy)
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
