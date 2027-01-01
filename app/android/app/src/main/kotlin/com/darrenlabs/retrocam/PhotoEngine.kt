package com.darrenlabs.retrocam

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.ColorSpace
import android.graphics.ImageDecoder
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Rect
import android.media.ExifInterface
import android.os.Build
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import kotlin.math.max
import kotlin.math.min

/**
 * Turns one or more camera files into one finished JPEG: a single
 * decode and a single encode. Pixels stay in Bitmaps, which live in
 * native memory, and PhotoMath streams over them row by row.
 */
object PhotoEngine {

    private class BitmapRows(val bitmap: Bitmap) : PixelRows {
        override val width = bitmap.width
        override val height = bitmap.height
        override fun read(x: Int, y: Int, w: Int, h: Int, out: IntArray) = bitmap.getPixels(out, 0, w, x, y, w, h)
    }

    class Request(
        val frames: List<String>,
        val outPath: String,
        /** Width over height to crop to, in the upright viewfinder. Null keeps the full frame. */
        val aspect: Double?,
        /** Extra clockwise quarter turns, for a phone held sideways. */
        val turns: Int,
        val maxDim: Int,
        val look: Look,
        /** FrameKind name from filters.dart. */
        val frame: String,
        /** Most frames that fit in memory right now, asked once per frame size in bytes. */
        val room: (Long) -> Int = { Int.MAX_VALUE },
        val version: String = "",
    )

    /** What the camera measured about a scene, for deciding which extra frames to take. */
    class Scene(val exposure: ExposureStats, val brightness: Double, val iso: Int?)

    fun scene(path: String): Scene {
        val bitmap = decodeUpright(path, 1000)
        try {
            val rows = BitmapRows(bitmap)
            val p = PhotoMath.proxy(rows)
            return Scene(PhotoMath.exposureStats(p), p.data.average(), isoOf(path))
        } finally {
            bitmap.recycle()
        }
    }

    @Suppress("DEPRECATION")
    private fun isoOf(path: String): Int? = try {
        ExifInterface(path).getAttributeInt(ExifInterface.TAG_ISO_SPEED_RATINGS, 0).takeIf { it > 0 }
    } catch (_: IOException) {
        null
    }

    /** Returns how many frames ended up in the photo. */
    fun develop(request: Request): Int {
        val bitmaps = mutableListOf<Bitmap>()
        try {
            val base = prepare(request.frames.first(), request)
            bitmaps.add(base)
            val baseRows = BitmapRows(base)
            val matched = mutableListOf<MatchedFrame>()
            if (request.frames.size > 1) {
                val baseProxy = PhotoMath.proxy(baseRows)
                val room = request.room(4L * base.width * base.height)
                for (path in request.frames.drop(1)) {
                    // Each frame stays decoded until the merge. On a phone
                    // short of memory, fewer frames beat a closed app.
                    if (matched.size + 2 > room) break
                    // One unreadable or unmatched extra frame never costs the photo.
                    val extra = try {
                        prepare(path, request)
                    } catch (_: IOException) {
                        continue
                    } catch (_: OutOfMemoryError) {
                        break
                    }
                    val match = PhotoMath.match(baseRows, BitmapRows(extra), baseProxy)
                    if (match == null) {
                        extra.recycle()
                    } else {
                        bitmaps.add(extra)
                        matched.add(match)
                    }
                }
            }
            val out = Bitmap.createBitmap(base.width, base.height, Bitmap.Config.ARGB_8888)
            bitmaps.add(out)
            val noise = if (request.look.denoise) {
                Denoise.measure(baseRows, matched.firstOrNull { it.same } ?: matched.firstOrNull(), isoOf(request.frames.first()))
            } else {
                null
            }
            val cores = Runtime.getRuntime().availableProcessors()
            // Every thread needs about 25MB of Java heap.
            val heap = (Runtime.getRuntime().maxMemory() / (48L shl 20)).toInt()
            val sink = PixelSink { x, y, w, h, pixels -> out.setPixels(pixels, 0, w, x, y, w, h) }
            val threads = min(cores, heap).coerceIn(1, 4)
            if (noise == null) {
                PhotoMath.develop(baseRows, matched, request.look, sink, threads)
            } else {
                PhotoMath.develop(baseRows, matched, request.look, sink, threads, noise)
            }
            // Free the sources before the frame step allocates its canvas.
            for (b in bitmaps) if (b !== out) b.recycle()
            val framed = applyFrame(out, request.frame)
            if (framed !== out) bitmaps.add(framed)
            val note = String.format(
                Locale.US, "Camellia %s, %d of %d frames averaged, %d for range, noise %.1f",
                request.version, 1 + matched.count { it.same }, request.frames.size, matched.count { !it.same }, noise?.typical ?: 0f,
            )
            writeJpeg(framed, request.outPath, request.frames.first(), note)
            return matched.size + 1
        } finally {
            for (b in bitmaps) b.recycle()
        }
    }

    private fun writeJpeg(bitmap: Bitmap, path: String, original: String, note: String) {
        FileOutputStream(path).use { stream ->
            if (!bitmap.compress(Bitmap.CompressFormat.JPEG, 95, stream)) {
                throw IOException("Could not encode photo")
            }
            stream.fd.sync()
        }
        try {
            // Gallery apps sort by this date. The photo is complete without it.
            val exif = ExifInterface(path)
            val now = SimpleDateFormat("yyyy:MM:dd HH:mm:ss", Locale.US).format(Date())
            exif.setAttribute(ExifInterface.TAG_DATETIME, now)
            exif.setAttribute(ExifInterface.TAG_DATETIME_ORIGINAL, now)
            // How it was taken, and how it was developed. Never where.
            val source = ExifInterface(original)
            for (tag in KEPT_TAGS) source.getAttribute(tag)?.let { exif.setAttribute(tag, it) }
            exif.setAttribute(ExifInterface.TAG_SOFTWARE, note)
            exif.saveAttributes()
        } catch (_: IOException) {
        }
    }

    @Suppress("DEPRECATION")
    private val KEPT_TAGS = arrayOf(
        ExifInterface.TAG_ISO_SPEED_RATINGS,
        ExifInterface.TAG_EXPOSURE_TIME,
        ExifInterface.TAG_F_NUMBER,
        ExifInterface.TAG_FOCAL_LENGTH,
    )

    /** Decode upright, then crop, scale and turn in one step. */
    private fun prepare(path: String, request: Request): Bitmap {
        val full = decodeUpright(path, request.maxDim)
        var cropW = full.width
        var cropH = full.height
        val aspect = request.aspect
        if (aspect != null && aspect > 0) {
            val current = full.width.toDouble() / full.height
            if (Math.abs(current - aspect) >= 0.01) {
                if (current > aspect) {
                    cropW = Math.round(full.height * aspect).toInt().coerceIn(1, full.width)
                } else {
                    cropH = Math.round(full.width / aspect).toInt().coerceIn(1, full.height)
                }
            }
        }
        val scale = min(1f, request.maxDim.toFloat() / max(full.width, full.height))
        val turns = ((request.turns % 4) + 4) % 4
        if (scale == 1f && turns == 0 && cropW == full.width && cropH == full.height) return full
        val matrix = Matrix()
        matrix.postScale(scale, scale)
        matrix.postRotate(90f * turns)
        val result = Bitmap.createBitmap(
            full, (full.width - cropW) / 2, (full.height - cropH) / 2, cropW, cropH, matrix, scale != 1f,
        )
        if (result !== full) full.recycle()
        return result
    }

    /** Largest power of two that still leaves the long edge at or above [target]. */
    fun sampleSize(longest: Int, target: Int): Int {
        var sample = 1
        while (longest / (sample * 2) >= target) sample *= 2
        return sample
    }

    private fun decodeUpright(path: String, target: Int): Bitmap {
        val file = File(path)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            // ImageDecoder applies the rotation stored in the file, for
            // HEIC as well as JPEG. BitmapFactory ignores it, which is
            // what turned merged portrait photos sideways.
            try {
                return ImageDecoder.decodeBitmap(ImageDecoder.createSource(file)) { decoder, info, _ ->
                    decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
                    decoder.setTargetColorSpace(ColorSpace.get(ColorSpace.Named.SRGB))
                    decoder.setTargetSampleSize(sampleSize(max(info.size.width, info.size.height), target))
                }
            } catch (_: IOException) {
                // It refuses a slightly damaged file that the older
                // decoder below can still read.
            }
        }
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(path, bounds)
        val options = BitmapFactory.Options().apply {
            inSampleSize = sampleSize(max(bounds.outWidth, bounds.outHeight), target)
        }
        val raw = BitmapFactory.decodeFile(path, options) ?: throw IOException("Could not decode photo")
        val matrix = exifMatrix(ExifInterface(path).getAttributeInt(ExifInterface.TAG_ORIENTATION, 1))
            ?: return raw
        val upright = Bitmap.createBitmap(raw, 0, 0, raw.width, raw.height, matrix, false)
        if (upright !== raw) raw.recycle()
        return upright
    }

    private fun exifMatrix(orientation: Int): Matrix? {
        val m = Matrix()
        when (orientation) {
            ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> m.postScale(-1f, 1f)
            ExifInterface.ORIENTATION_ROTATE_180 -> m.postRotate(180f)
            ExifInterface.ORIENTATION_FLIP_VERTICAL -> m.postScale(1f, -1f)
            ExifInterface.ORIENTATION_TRANSPOSE -> { m.postRotate(90f); m.postScale(-1f, 1f) }
            ExifInterface.ORIENTATION_ROTATE_90 -> m.postRotate(90f)
            ExifInterface.ORIENTATION_TRANSVERSE -> { m.postRotate(270f); m.postScale(-1f, 1f) }
            ExifInterface.ORIENTATION_ROTATE_270 -> m.postRotate(270f)
            else -> return null
        }
        return m
    }

    /** The film frames, same geometry as _applyFrame in filters.dart. */
    private fun applyFrame(src: Bitmap, frame: String): Bitmap {
        val w = src.width
        val h = src.height
        val s = PhotoMath.detailScale(w, h)
        val paint = Paint(Paint.FILTER_BITMAP_FLAG)
        val fill = Paint()
        fun canvas(cw: Int, ch: Int, color: Int, draw: (Canvas) -> Unit): Bitmap {
            val out = Bitmap.createBitmap(cw, ch, Bitmap.Config.ARGB_8888)
            val c = Canvas(out)
            c.drawColor(color)
            draw(c)
            return out
        }
        return when (frame) {
            "instant" -> {
                val border = Math.round(min(w, h) * 0.06f).coerceAtLeast(12)
                canvas(w + border * 2, h + border * 3, Color.WHITE) {
                    it.drawBitmap(src, border.toFloat(), border.toFloat(), null)
                }
            }
            "squareInstant" -> {
                val size = min(w, h)
                val border = Math.round(size * 0.06f).coerceAtLeast(12)
                val from = Rect((w - size) / 2, (h - size) / 2, (w - size) / 2 + size, (h - size) / 2 + size)
                canvas(size + border * 2, size + border * 3, Color.WHITE) {
                    it.drawBitmap(src, from, Rect(border, border, border + size, border + size), null)
                }
            }
            "slide" -> {
                val border = Math.round(min(w, h) * 0.03f).coerceAtLeast(6)
                canvas(w + border * 2, h + border * 2, Color.BLACK) {
                    it.drawBitmap(src, border.toFloat(), border.toFloat(), null)
                }
            }
            "half" -> {
                fill.color = Color.BLACK
                Canvas(src).drawRect(w / 2f - 2 * s, 0f, w / 2f + 2 * s, h.toFloat(), fill)
                src
            }
            "threeD" -> {
                val gap = 8 * s
                canvas(w * 2 + gap, h, Color.BLACK) {
                    it.drawBitmap(src, 0f, 0f, null)
                    it.drawBitmap(src, (w + gap).toFloat(), 0f, null)
                }
            }
            "golf" -> {
                val pw = w / 2
                val ph = h / 2
                val gap = 6 * s
                canvas(pw * 2 + gap, ph * 2 + gap, Color.BLACK) {
                    for (x in intArrayOf(0, pw + gap)) for (y in intArrayOf(0, ph + gap)) {
                        it.drawBitmap(src, null, Rect(x, y, x + pw, y + ph), paint)
                    }
                }
            }
            "sprocket" -> {
                val cropH = Math.round(w * 0.42f).coerceIn(min(10, h), h)
                val top = (h - cropH) / 2
                val band = Math.round(cropH * 0.28f).coerceAtLeast(10)
                canvas(w, cropH + band * 2, Color.BLACK) { c ->
                    c.drawBitmap(src, Rect(0, top, w, top + cropH), Rect(0, band, w, band + cropH), null)
                    fill.color = Color.rgb(240, 240, 240)
                    val step = w / 12f
                    val holeW = step * 0.8f
                    val holeH = band * 0.55f
                    for (i in 0 until 12) {
                        val x = step * i + step * 0.1f
                        for (y in floatArrayOf((band - holeH) / 2, band + cropH + (band - holeH) / 2)) {
                            c.drawRect(x, y, x + holeW, y + holeH, fill)
                        }
                    }
                }
            }
            else -> src
        }
    }
}
