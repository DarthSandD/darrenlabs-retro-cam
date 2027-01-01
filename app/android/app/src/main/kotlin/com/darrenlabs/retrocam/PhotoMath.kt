package com.darrenlabs.retrocam

import java.util.concurrent.Callable
import java.util.concurrent.ExecutionException
import java.util.concurrent.Executors
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

/** Row access to one upright photo, packed ARGB. Must be safe to call from several threads. */
interface PixelRows {
    val width: Int
    val height: Int
    fun read(y: Int, out: IntArray)
}

fun interface PixelSink {
    fun write(y: Int, row: IntArray)
}

/** Everything the per-pixel pass needs. The filter tables themselves stay in filters.dart. */
class Look(
    /** 4x5 colour matrix, the same one the live preview uses. */
    val matrix: FloatArray,
    val vignette: Float,
    val grain: Float,
    val seed: Int,
    val scanlines: Boolean,
    val lut: Float,
    val tone: Float,
    val sharpen: Float,
)

enum class MergeMode { HDR, NIGHT }

/** A second frame matched to the base: base(x, y) shows what frame(x + dx, y + dy) shows. */
class MatchedFrame(val rows: PixelRows, val dx: Int, val dy: Int, val gain: Float)

/** Share of the scene that is blown out or crushed, 0 to 1. */
class ExposureStats(val highlights: Double, val shadows: Double)

/**
 * The camera maths, with no Android types, so it runs in plain JVM
 * unit tests. Photos stream through row by row: no full-size Java
 * array is ever allocated, which is what used to exhaust the heap.
 */
object PhotoMath {

    fun smooth(from: Float, to: Float, v: Float): Float {
        val t = ((v - from) / (to - from)).coerceIn(0f, 1f)
        return t * t * (3 - 2 * t)
    }

    /**
     * Shadow lift and highlight shaping. Black stays 0 and white
     * stays 255. Keep in step with hdrToneCurve in filters.dart.
     */
    fun toneCurve(v: Float, strength: Float): Float {
        if (strength <= 0f) return v
        if (v < 128f) {
            val u = 1f - v / 128f
            return v + 0.6f * strength * v * u * u
        }
        if (v > 200f) {
            val t = (v - 200f) / 55f
            return v - 8f * strength * t * (1f - t)
        }
        return v
    }

    /** Same hash as _grainNoise in filters.dart, which only keeps the low 31 bits. */
    fun grainNoise(x: Int, y: Int, seed: Int): Float {
        var h = (x * 374761393 + y * 668265263 + seed * 974634) and 0x7fffffff
        h = h xor (h shr 13)
        h = (h * 1274126177) and 0x7fffffff
        return ((h % 1000) / 1000f - 0.5f) * 2f
    }

    /** Dividers and scanlines grow with the photo, so a saved photo matches its 720px preview. */
    fun detailScale(width: Int, height: Int): Int = max(1, Math.round(min(width, height) / 720f))

    private fun lum(p: Int): Float =
        0.299f * ((p shr 16) and 0xFF) + 0.587f * ((p shr 8) and 0xFF) + 0.114f * (p and 0xFF)

    // ---- Matching -------------------------------------------------------

    class Plane(val width: Int, val height: Int, val data: FloatArray)

    /** Quarter-size luminance, four samples per cell. */
    fun proxy(rows: PixelRows): Plane {
        val w = max(1, rows.width / 4)
        val h = max(1, rows.height / 4)
        val data = FloatArray(w * h)
        val line = IntArray(rows.width)
        for (y in 0 until h) {
            for (oy in intArrayOf(1, 3)) {
                rows.read(min(y * 4 + oy, rows.height - 1), line)
                for (x in 0 until w) {
                    val a = line[min(x * 4 + 1, rows.width - 1)]
                    val b = line[min(x * 4 + 3, rows.width - 1)]
                    data[y * w + x] += (lum(a) + lum(b)) * 0.25f
                }
            }
        }
        return Plane(w, h, data)
    }

    fun exposureStats(rows: PixelRows): ExposureStats {
        val p = proxy(rows)
        var hi = 0
        var lo = 0
        for (v in p.data) {
            if (v >= 248f) hi++
            if (v <= 22f) lo++
        }
        return ExposureStats(hi.toDouble() / p.data.size, lo.toDouble() / p.data.size)
    }

    private fun half(p: Plane): Plane {
        val w = p.width / 2
        val h = p.height / 2
        val data = FloatArray(w * h)
        for (y in 0 until h) for (x in 0 until w) {
            val i = 2 * y * p.width + 2 * x
            data[y * w + x] =
                (p.data[i] + p.data[i + 1] + p.data[i + p.width] + p.data[i + p.width + 1]) * 0.25f
        }
        return Plane(w, h, data)
    }

    private fun median(values: FloatArray, count: Int): Float {
        if (count == 0) return 0f
        java.util.Arrays.sort(values, 0, count)
        return values[count / 2]
    }

    /**
     * Mean absolute difference at a shift, on cells neither frame
     * clips, after scaling [b] to the brightness of [a] at that same
     * shift. On a smooth gradient, such as a sky, a shift looks just
     * like a change in brightness, so one gain shared by all shifts
     * would pull the search to the wrong one.
     */
    private fun mismatch(a: Plane, b: Plane, dx: Int, dy: Int): Float {
        val step = max(1, a.width / 250)
        fun cells(visit: (Float, Float) -> Unit) {
            for (y in max(0, -dy) until min(a.height, b.height - dy) step step) {
                for (x in max(0, -dx) until min(a.width, b.width - dx) step step) {
                    val va = a.data[y * a.width + x]
                    val vb = b.data[(y + dy) * b.width + x + dx]
                    if (va in 4f..240f && vb in 4f..240f) visit(va, vb)
                }
            }
        }
        var sumA = 0.0
        var sumB = 0.0
        var n = 0
        cells { va, vb ->
            sumA += va
            sumB += vb
            n++
        }
        if (n * 10 < (a.width / step) * (a.height / step)) return Float.MAX_VALUE
        val gain = (sumA / sumB).toFloat()
        var sum = 0.0
        cells { va, vb -> sum += abs(va - vb * gain) }
        return (sum / n).toFloat() * noiseScale(gain)
    }

    /**
     * A higher gain also multiplies the noise, which would make a wrong
     * shift with a low gain look like the better match. 1 at gain 1.
     */
    private fun noiseScale(gain: Float): Float = Math.sqrt(2.0 / (1.0 + gain * gain)).toFloat()

    private class Shift(val dx: Int, val dy: Int, val score: Float)

    /**
     * Find how [frame] moved against [base] and how much brighter or
     * darker it is. Coarse to fine, then single-pixel, so hand shake
     * of 200px either way on a 12MP photo lands on the exact pixel. Returns null when
     * the frames do not show the same scene, or the exposure change
     * never happened, so the caller can leave that frame out.
     */
    fun match(base: PixelRows, frame: PixelRows, mode: MergeMode, baseProxy: Plane = proxy(base)): MatchedFrame? {
        if (frame.width != base.width || frame.height != base.height) return null
        val frameProxy = proxy(frame)
        val pyramidA = mutableListOf(baseProxy)
        val pyramidB = mutableListOf(frameProxy)
        while (min(pyramidA.last().width, pyramidA.last().height) >= 64) {
            pyramidA.add(half(pyramidA.last()))
            pyramidB.add(half(pyramidB.last()))
        }
        // Follow the best few coarse answers down, not just the first. On
        // a repeating pattern, such as tiles or windows, several look
        // equally good until the finer levels tell them apart.
        var paths = listOf(Shift(0, 0, 0f))
        for (level in pyramidA.indices.reversed()) {
            val found = HashMap<Pair<Int, Int>, Shift>()
            val reach = if (level == pyramidA.lastIndex) 4 else 2
            for (from in paths) for (oy in -reach..reach) for (ox in -reach..reach) {
                val sx = from.dx * 2 + ox
                val sy = from.dy * 2 + oy
                found.getOrPut(sx to sy) {
                    // The small penalty keeps featureless scenes still.
                    val penalty = 1f + 0.002f * (abs(ox) + abs(oy))
                    Shift(sx, sy, mismatch(pyramidA[level], pyramidB[level], sx, sy) * penalty)
                }
            }
            val kept = mutableListOf<Shift>()
            for (c in found.values.sortedBy { it.score }) {
                if (kept.none { abs(it.dx - c.dx) <= 1 && abs(it.dy - c.dy) <= 1 }) kept.add(c)
                if (kept.size == 8) break
            }
            paths = kept
        }
        // Judge the finalists on real pixels: a proxy cell is 4px wide, so
        // the right shift can lie between two cells and look worse there.
        var best: MatchedFrame? = null
        var bestScore = Float.MAX_VALUE
        for (p in paths) {
            if (p.score > 18f) continue
            val gain = measureGain(baseProxy, frameProxy, p.dx, p.dy) ?: continue
            val fine = refine(base, frame, p.dx * 4, p.dy * 4, gain)
            // Hands shake a little, not a lot: between near ties, the
            // smaller movement is the likely one.
            val moved = (abs(fine.dx) + abs(fine.dy)).toFloat() / min(base.width, base.height)
            val score = (fine.score + 0.5f) * (1f + 0.5f * moved)
            if (score < bestScore) {
                bestScore = score
                best = MatchedFrame(frame, fine.dx, fine.dy, gain)
            }
        }
        val gain = best?.gain ?: return null
        val plausible = when (mode) {
            MergeMode.NIGHT -> gain in 0.75f..1.33f
            MergeMode.HDR -> gain in 1.12f..4f || gain in 0.25f..0.89f
        }
        return if (plausible) best else null
    }

    private fun measureGain(a: Plane, b: Plane, dx: Int, dy: Int): Float? {
        val ratios = FloatArray(20000)
        var n = 0
        val step = max(1, Math.ceil(Math.sqrt(a.data.size / 19000.0)).toInt())
        for (y in max(0, -dy) until min(a.height, b.height - dy) step step) {
            for (x in max(0, -dx) until min(a.width, b.width - dx) step step) {
                val va = a.data[y * a.width + x]
                val vb = b.data[(y + dy) * b.width + x + dx]
                if (va < 20f || vb < 20f || va > 205f || vb > 205f || n >= ratios.size) continue
                ratios[n++] = va / vb
            }
        }
        if (n < 30) return null
        return median(ratios, n)
    }

    private fun refine(base: PixelRows, frame: PixelRows, dx: Int, dy: Int, gain: Float): Shift {
        val w = base.width
        val h = base.height
        val reach = 4
        val sums = DoubleArray(81)
        var n = 0
        val baseLine = IntArray(w)
        val lines = Array(9) { IntArray(w) }
        val x0 = max(0, -dx + reach)
        val x1 = min(w, w - dx - reach)
        val y0 = max(0, -dy + reach)
        val y1 = min(h, h - dy - reach)
        if (x1 - x0 < 16 || y1 - y0 < 16) return Shift(dx, dy, Float.MAX_VALUE / 2)
        val stepY = max(1, (y1 - y0) / 120)
        val stepX = max(1, (x1 - x0) / 500)
        for (y in y0 until y1 step stepY) {
            base.read(y, baseLine)
            for (i in 0..8) frame.read(y + dy + i - reach, lines[i])
            for (x in x0 until x1 step stepX) {
                val va = lum(baseLine[x])
                if (va > 240f || va < 4f) continue
                n++
                for (i in 0..8) for (j in 0..8) {
                    val raw = lum(lines[i][x + dx + j - reach])
                    // Blown out in the other frame only says "at least this bright".
                    val off = if (raw >= 250f) max(0f, raw * gain - va) else abs(va - raw * gain)
                    // Capped, so one moving object cannot outvote the scene.
                    sums[i * 9 + j] += min(40f, off).toDouble()
                }
            }
        }
        if (n < 50) return Shift(dx, dy, Float.MAX_VALUE / 2)
        var best = 40
        for (i in sums.indices) if (sums[i] < sums[best] * 0.999) best = i
        return Shift(dx + best % 9 - reach, dy + best / 9 - reach, (sums[best] / n).toFloat() * noiseScale(gain))
    }

    // ---- Merging --------------------------------------------------------

    /**
     * Compress merged highlights back into 0..255. Values under the
     * knee do not move, slope at the knee is 1, and the peak lands on
     * 255, so tones keep their order and there are no halos.
     */
    fun shoulder(v: Float, peak: Float): Float {
        val knee = 170f
        if (v <= knee || peak <= 255f) return min(v, 255f)
        val t = min(1f, (v - knee) / (peak - knee))
        val slope = (peak - knee) / (255f - knee)
        return knee + (255f - knee) * t * slope / (1f + t * (slope - 1f))
    }

    private class Row(w: Int) {
        val r = FloatArray(w)
        val g = FloatArray(w)
        val b = FloatArray(w)
        val l = FloatArray(w)
    }

    private class Merger(val base: PixelRows, val frames: List<MatchedFrame>, val mode: MergeMode) {
        private val baseLine = IntArray(base.width)
        private val line = IntArray(base.width)
        private val weights = FloatArray(base.width)
        private val peak = 255f * (frames.filter { it.gain > 1f }.maxOfOrNull { it.gain } ?: 1f)

        fun row(y: Int, out: Row) {
            base.read(y, baseLine)
            for (x in baseLine.indices) {
                val p = baseLine[x]
                out.r[x] = ((p shr 16) and 0xFF).toFloat()
                out.g[x] = ((p shr 8) and 0xFF).toFloat()
                out.b[x] = (p and 0xFF).toFloat()
            }
            if (frames.isEmpty()) return
            if (mode == MergeMode.NIGHT) night(y, out) else hdr(y, out)
        }

        private fun night(y: Int, out: Row) {
            java.util.Arrays.fill(weights, 1f)
            for (f in frames) {
                val sy = y + f.dy
                if (sy < 0 || sy >= base.height) continue
                f.rows.read(sy, line)
                for (x in max(0, -f.dx) until min(base.width, base.width - f.dx)) {
                    val p = baseLine[x]
                    val q = line[x + f.dx]
                    val r = ((q shr 16) and 0xFF) * f.gain
                    val g = ((q shr 8) and 0xFF) * f.gain
                    val b = (q and 0xFF) * f.gain
                    val err = max(
                        abs(r - ((p shr 16) and 0xFF)),
                        max(abs(g - ((p shr 8) and 0xFF)), abs(b - (p and 0xFF))),
                    )
                    // Noise averages out, anything that moved is left out.
                    val w = 1f - smooth(16f, 40f, err)
                    out.r[x] += r * w
                    out.g[x] += g * w
                    out.b[x] += b * w
                    weights[x] += w
                }
            }
            for (x in weights.indices) {
                out.r[x] /= weights[x]
                out.g[x] /= weights[x]
                out.b[x] /= weights[x]
            }
        }

        private fun hdr(y: Int, out: Row) {
            for (f in frames) {
                val sy = y + f.dy
                val inside = sy >= 0 && sy < base.height
                if (inside) f.rows.read(sy, line)
                val dark = f.gain > 1f
                for (x in 0 until base.width) {
                    val p = baseLine[x]
                    val br = ((p shr 16) and 0xFF).toFloat()
                    val bg = ((p shr 8) and 0xFF).toFloat()
                    val bb = (p and 0xFF).toFloat()
                    val top = max(br, max(bg, bb))
                    val want = if (dark) smooth(190f, 245f, top) else 1f - smooth(25f, 90f, top)
                    if (want <= 0f) continue
                    val sx = x + f.dx
                    var trust = 0f
                    var r = 0f
                    var g = 0f
                    var b = 0f
                    if (inside && sx >= 0 && sx < base.width) {
                        val q = line[sx]
                        val qr = (q shr 16) and 0xFF
                        val qg = (q shr 8) and 0xFF
                        val qb = q and 0xFF
                        r = qr * f.gain
                        g = qg * f.gain
                        b = qb * f.gain
                        trust = if (dark) {
                            1f - smooth(18f, 45f, max(gap(br, r), max(gap(bg, g), gap(bb, b))))
                        } else if (max(qr, max(qg, qb)) >= 250) {
                            0f
                        } else {
                            1f - smooth(10f, 28f, max(abs(br - r), max(abs(bg - g), abs(bb - b))))
                        }
                    }
                    if (dark) {
                        // Where the dark frame cannot be trusted, because
                        // something moved, a blown highlight stays white
                        // instead of turning grey under the shoulder.
                        val rest = (1f - trust) * want
                        val use = trust * want
                        out.r[x] += use * (r - br) + rest * br * (f.gain - 1f)
                        out.g[x] += use * (g - bg) + rest * bg * (f.gain - 1f)
                        out.b[x] += use * (b - bb) + rest * bb * (f.gain - 1f)
                    } else {
                        val use = trust * want * 0.8f
                        out.r[x] += use * (r - br)
                        out.g[x] += use * (g - bg)
                        out.b[x] += use * (b - bb)
                    }
                }
            }
            if (peak <= 255f) return
            for (x in 0 until base.width) {
                val top = max(out.r[x], max(out.g[x], out.b[x]))
                if (top <= 170f) continue
                val k = shoulder(top, peak) / top
                out.r[x] *= k
                out.g[x] *= k
                out.b[x] *= k
            }
        }

        /** Disagreement between base and dark frame. A clipped base may only be too dark, not too bright. */
        private fun gap(base: Float, dark: Float): Float =
            if (base < 235f) abs(base - dark) else max(0f, base - dark)
    }

    // ---- The one pass ---------------------------------------------------

    /**
     * Merge, tone, sharpen, colour, vignette and grain in one pass,
     * in that order: detail work happens on the clean photo, so grain
     * is never sharpened and the film look goes on last.
     */
    fun develop(
        base: PixelRows,
        frames: List<MatchedFrame>,
        mode: MergeMode,
        look: Look,
        sink: PixelSink,
        threads: Int = 1,
    ) {
        val h = base.height
        val bands = max(1, min(threads, h / 64))
        if (bands == 1) {
            band(base, frames, mode, look, sink, 0, h)
            return
        }
        val pool = Executors.newFixedThreadPool(bands)
        try {
            val jobs = (0 until bands).map { i ->
                Callable { band(base, frames, mode, look, sink, h * i / bands, h * (i + 1) / bands) }
            }
            for (f in pool.invokeAll(jobs)) f.get()
        } catch (e: ExecutionException) {
            throw e.cause ?: e
        } finally {
            pool.shutdown()
        }
    }

    private fun band(
        base: PixelRows,
        frames: List<MatchedFrame>,
        mode: MergeMode,
        look: Look,
        sink: PixelSink,
        from: Int,
        until: Int,
    ) {
        val w = base.width
        val h = base.height
        val merger = Merger(base, frames, mode)
        val curve = FloatArray(1025) { toneCurve(it / 4f, look.tone) }
        val rows = Array(3) { Row(w) }
        val blur = FloatArray(w)
        val out = IntArray(w)
        val m = look.matrix
        val cx = w / 2f
        val cy = h / 2f
        val maxDist2 = cx * cx + cy * cy
        val scan = detailScale(w, h)

        fun tone(v: Float): Float = curve[min(1020, (v * 4f + 0.5f).toInt())]
        fun load(y: Int) {
            val row = rows[y % 3]
            merger.row(y, row)
            for (x in 0 until w) {
                row.r[x] = tone(row.r[x])
                row.g[x] = tone(row.g[x])
                row.b[x] = tone(row.b[x])
                row.l[x] = 0.299f * row.r[x] + 0.587f * row.g[x] + 0.114f * row.b[x]
            }
        }
        if (from > 0) load(from - 1)
        load(from)
        for (y in from until until) {
            if (y + 1 < h) load(y + 1)
            val row = rows[y % 3]
            val sharpen = look.sharpen > 0f && w >= 3 && h >= 3
            if (sharpen) {
                java.util.Arrays.fill(blur, 0f)
                val y0 = max(0, y - 1)
                val y1 = min(h - 1, y + 1)
                for (ny in y0..y1) {
                    val l = rows[ny % 3].l
                    for (x in 0 until w) {
                        blur[x] += l[x] + (if (x > 0) l[x - 1] else 0f) + (if (x < w - 1) l[x + 1] else 0f)
                    }
                }
                val count = y1 - y0 + 1
                for (x in 0 until w) blur[x] /= (count * (if (x == 0 || x == w - 1) 2 else 3))
            }
            val dy = y - cy
            val darkLine = look.scanlines && y % (3 * scan) < scan
            for (x in 0 until w) {
                var r = row.r[x]
                var g = row.g[x]
                var b = row.b[x]
                if (sharpen) {
                    val d = row.l[x] - blur[x]
                    // Differences under 3 levels are mostly noise: fade them out.
                    val add = look.sharpen * d * min(1f, abs(d) / 3f)
                    r = (r + add).coerceIn(0f, 255f)
                    g = (g + add).coerceIn(0f, 255f)
                    b = (b + add).coerceIn(0f, 255f)
                }
                val dx = x - cx
                val vig = (1f - look.vignette * ((dx * dx + dy * dy) / maxDist2) * 2.2f).coerceIn(0.35f, 1f)
                val noise = if (look.grain > 0f) grainNoise(x / 2, y / 2, look.seed) * look.grain else 0f
                var fr = ((m[0] * r + m[1] * g + m[2] * b + m[4]) * vig + noise).coerceIn(0f, 255f)
                var fg = ((m[5] * r + m[6] * g + m[7] * b + m[9]) * vig + noise).coerceIn(0f, 255f)
                var fb = ((m[10] * r + m[11] * g + m[12] * b + m[14]) * vig + noise).coerceIn(0f, 255f)
                if (darkLine) {
                    fr *= 0.88f
                    fg *= 0.88f
                    fb *= 0.88f
                }
                if (look.lut < 1f) {
                    fr = fr * look.lut + r * (1f - look.lut)
                    fg = fg * look.lut + g * (1f - look.lut)
                    fb = fb * look.lut + b * (1f - look.lut)
                }
                out[x] = (0xFF shl 24) or (fr.toInt() shl 16) or (fg.toInt() shl 8) or fb.toInt()
            }
            sink.write(y, out)
        }
    }
}
