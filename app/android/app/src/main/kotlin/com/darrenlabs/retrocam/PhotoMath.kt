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

    /** Copy a rectangle that lies inside the photo, row after row, to the start of [out]. */
    fun read(x: Int, y: Int, w: Int, h: Int, out: IntArray)

    fun row(y: Int, out: IntArray) = read(0, y, width, 1, out)
}

fun interface PixelSink {
    /** One finished rectangle. Called from several threads, never twice for the same pixel. */
    fun write(x: Int, y: Int, w: Int, h: Int, pixels: IntArray)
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
    val denoise: Boolean = true,
)

/**
 * A second frame matched to the base: base(x, y) shows what
 * frame(x + dx, y + dy) shows. A hand also turns a little between
 * frames, which moves the corners differently from the centre, so
 * [warp] can hold a grid of corrections on top of dx and dy.
 */
class MatchedFrame(val rows: PixelRows, val dx: Int, val dy: Int, val gain: Float, val warp: Warp? = null) {
    /** Same exposure as the base, so averaging it in removes noise. */
    val same get() = gain in 0.89f..1.12f

    fun shiftAt(x: Int, y: Int): Pair<Int, Int> {
        val g = warp ?: return dx to dy
        return dx + Math.round(g.at(g.x, x, y)) to dy + Math.round(g.at(g.y, x, y))
    }
}

class Warp(val cols: Int, val rows: Int, val cell: Int, val x: FloatArray, val y: FloatArray) {
    fun at(v: FloatArray, px: Int, py: Int): Float {
        val fx = (px.toFloat() / cell).coerceIn(0f, cols - 1f)
        val fy = (py.toFloat() / cell).coerceIn(0f, rows - 1f)
        val i = min(fx.toInt(), cols - 2)
        val j = min(fy.toInt(), rows - 2)
        val u = fx - i
        val t = fy - j
        val o = j * cols + i
        return (v[o] * (1 - u) + v[o + 1] * u) * (1 - t) + (v[o + cols] * (1 - u) + v[o + cols + 1] * u) * t
    }
}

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
                rows.row(min(y * 4 + oy, rows.height - 1), line)
                for (x in 0 until w) {
                    val a = line[min(x * 4 + 1, rows.width - 1)]
                    val b = line[min(x * 4 + 3, rows.width - 1)]
                    data[y * w + x] += (lum(a) + lum(b)) * 0.25f
                }
            }
        }
        return Plane(w, h, data)
    }

    fun exposureStats(p: Plane): ExposureStats {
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
    fun match(base: PixelRows, frame: PixelRows, baseProxy: Plane = proxy(base)): MatchedFrame? {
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
        val found = best ?: return null
        if (found.gain !in 0.25f..4f) return null
        return MatchedFrame(frame, found.dx, found.dy, found.gain, warp(base, frame, baseProxy, frameProxy, found))
    }

    /**
     * Local corrections to the one shift found for the whole photo, on
     * a grid, for a hand that turned as well as moved. A spot with
     * nothing to hold on to keeps the shared shift.
     */
    private fun warp(base: PixelRows, frame: PixelRows, a: Plane, b: Plane, m: MatchedFrame): Warp? {
        val cell = 256
        val w = base.width
        val h = base.height
        if (w < cell * 2 || h < cell * 2) return null
        val cols = (w + cell - 1) / cell + 1
        val lines = (h + cell - 1) / cell + 1
        val gx = FloatArray(cols * lines)
        val gy = FloatArray(cols * lines)

        // First on the quarter-size planes, up to 16px either way.
        for (j in 0 until lines) for (i in 0 until cols) {
            val cx = (i * cell / 4).coerceIn(28, a.width - 29)
            val cy = (j * cell / 4).coerceIn(28, a.height - 29)
            val sx = Math.round(m.dx / 4f)
            val sy = Math.round(m.dy / 4f)
            val at = search { ox, oy ->
                var sum = 0f
                var n = 0
                for (y in cy - 24..cy + 24 step 2) for (x in cx - 24..cx + 24 step 2) {
                    val fx = x + sx + ox
                    val fy = y + sy + oy
                    if (fx < 0 || fy < 0 || fx >= b.width || fy >= b.height) continue
                    val vb = b.data[fy * b.width + fx]
                    if (vb > 245f) continue
                    sum += min(40f, abs(a.data[y * a.width + x] - vb * m.gain))
                    n++
                }
                if (n < 200) Float.MAX_VALUE else sum / n
            }
            gx[j * cols + i] = at.first * 4f
            gy[j * cols + i] = at.second * 4f
        }
        settle(gx, cols, lines)
        settle(gy, cols, lines)

        // Then to the pixel.
        val r = 56
        val pa = IntArray((2 * r + 1) * (2 * r + 1))
        val side = 2 * (r + 4) + 1
        val pb = IntArray(side * side)
        for (j in 0 until lines) for (i in 0 until cols) {
            val o = j * cols + i
            val cx = (i * cell).coerceIn(r, w - r - 1)
            val cy = (j * cell).coerceIn(r, h - r - 1)
            val fx = cx + m.dx + gx[o].toInt() - r - 4
            val fy = cy + m.dy + gy[o].toInt() - r - 4
            if (fx < 0 || fy < 0 || fx + side > w || fy + side > h) continue
            base.read(cx - r, cy - r, 2 * r + 1, 2 * r + 1, pa)
            frame.read(fx, fy, side, side, pb)
            val at = search { ox, oy ->
                var sum = 0f
                var n = 0
                for (y in 0..2 * r step 3) for (x in 0..2 * r step 3) {
                    val vb = lum(pb[(y + 4 + oy) * side + x + 4 + ox])
                    if (vb > 245f) continue
                    sum += min(40f, abs(lum(pa[y * (2 * r + 1) + x]) - vb * m.gain))
                    n++
                }
                if (n < 200) Float.MAX_VALUE else sum / n
            }
            gx[o] += at.first
            gy[o] += at.second
        }
        settle(gx, cols, lines)
        settle(gy, cols, lines)
        return Warp(cols, lines, cell, gx, gy)
    }

    /** Best offset up to 4 either way. Staying put wins unless moving is clearly better. */
    private inline fun search(score: (Int, Int) -> Float): Pair<Int, Int> {
        var bx = 0
        var by = 0
        var best = score(0, 0) * 0.97f
        for (oy in -4..4) for (ox in -4..4) {
            val s = score(ox, oy)
            if (s < best) {
                best = s
                bx = ox
                by = oy
            }
        }
        return bx to by
    }

    /** Median of each 3x3 neighbourhood, so one confused spot cannot tear the picture. */
    private fun settle(v: FloatArray, cols: Int, lines: Int) {
        val src = v.copyOf()
        val near = FloatArray(9)
        for (j in 0 until lines) for (i in 0 until cols) {
            var n = 0
            // Mirrored at the border, so a steady slope passes unchanged.
            for (oy in -1..1) for (ox in -1..1) {
                if (i + ox !in 0 until cols || j + oy !in 0 until lines) continue
                if (i - ox !in 0 until cols || j - oy !in 0 until lines) continue
                near[n++] = src[(j + oy) * cols + i + ox]
            }
            v[j * cols + i] = median(near, n)
        }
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
            base.row(y, baseLine)
            for (i in 0..8) frame.row(y + dy + i - reach, lines[i])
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

    /** Working memory of one thread. */
    private class Desk(size: Int) {
        val base = IntArray(size)
        val frame = IntArray(size + (TILE_W + TILE_H + 4 * Denoise.MARGIN + 2 * SPARE) * 2 * SPARE)
        val r = FloatArray(size)
        val g = FloatArray(size)
        val b = FloatArray(size)
        val y = FloatArray(size)
        val light = FloatArray(size)
        val spread = FloatArray(size)
        val work = Array(5) { FloatArray(size) }
        val keep = Array(3) { FloatArray(size) }
        val cb = FloatArray(size / 4)
        val cr = FloatArray(size / 4)
        val halfLight = FloatArray(size / 4)
        val halfSpread = FloatArray(size / 4)
        val out = IntArray(TILE_W * TILE_H)
    }

    private const val TILE_W = 512
    private const val TILE_H = 384

    /** How far the local corrections may differ inside one tile. */
    private const val SPARE = 40

    /** Small squares share one shift, which keeps the inner loop simple. */
    private const val BLOCK = 8

    /** A rectangle of the photo being worked on, including its margin. */
    private class Area(val x: Int, val y: Int, val w: Int, val h: Int)

    private class Merger(val base: PixelRows, val frames: List<MatchedFrame>, val noise: Noise) {
        private val same = frames.filter { it.same }
        private val others = frames.filter { !it.same }
        private val peak = 255f * (others.filter { it.gain > 1f }.maxOfOrNull { it.gain } ?: 1f)

        /** Merged colour into r, g, b, and the share of noise variance left into spread. */
        fun merge(a: Area, d: Desk) {
            base.read(a.x, a.y, a.w, a.h, d.base)
            val n = a.w * a.h
            for (i in 0 until n) {
                val p = d.base[i]
                d.r[i] = ((p shr 16) and 0xFF).toFloat()
                d.g[i] = ((p shr 8) and 0xFF).toFloat()
                d.b[i] = (p and 0xFF).toFloat()
                d.light[i] = Colour.luma(d.r[i], d.g[i], d.b[i])
            }
            java.util.Arrays.fill(d.spread, 0, n, 1f)
            if (frames.isEmpty()) return
            Denoise.box(d.light, d.work[0], a.w, a.h, 2)
            if (same.isNotEmpty()) average(a, d)
            for (f in others) expose(f, a, d)
            if (peak > 255f) {
                for (i in 0 until n) {
                    val top = max(d.r[i], max(d.g[i], d.b[i]))
                    if (top <= 170f) continue
                    val k = shoulder(top, peak) / top
                    d.r[i] *= k
                    d.g[i] *= k
                    d.b[i] *= k
                }
            }
        }

        /** Visit every pixel of the area that [f] also shows: index in the area, pixel of the frame. */
        private inline fun visit(f: MatchedFrame, a: Area, d: Desk, pixel: (Int, Int) -> Unit, missing: (Int) -> Unit) {
            val (cx, cy) = f.shiftAt(a.x + a.w / 2, a.y + a.h / 2)
            val x0 = max(0, a.x + cx - SPARE)
            val y0 = max(0, a.y + cy - SPARE)
            val x1 = min(base.width, a.x + a.w + cx + SPARE)
            val y1 = min(base.height, a.y + a.h + cy + SPARE)
            val fw = x1 - x0
            val fh = y1 - y0
            if (fw > 0 && fh > 0) f.rows.read(x0, y0, fw, fh, d.frame)
            // Blocks start at fixed places in the photo, not in the
            // tile, so neighbouring tiles agree on every pixel.
            var by = a.y / BLOCK * BLOCK
            while (by < a.y + a.h) {
                var bx = a.x / BLOCK * BLOCK
                while (bx < a.x + a.w) {
                    val (sx, sy) = f.shiftAt(bx + BLOCK / 2, by + BLOCK / 2)
                    for (y in max(by, a.y) until min(by + BLOCK, a.y + a.h)) {
                        val fy = y + sy - y0
                        for (x in max(bx, a.x) until min(bx + BLOCK, a.x + a.w)) {
                            val i = (y - a.y) * a.w + x - a.x
                            val fx = x + sx - x0
                            if (fx < 0 || fy < 0 || fx >= fw || fy >= fh) missing(i) else pixel(i, d.frame[fy * fw + fx])
                        }
                    }
                    bx += BLOCK
                }
                by += BLOCK
            }
        }

        /**
         * Average the frames taken at the same exposure. Differences
         * that noise explains are averaged away. Larger ones mean that
         * something moved, and that frame is left out right there.
         */
        private fun average(a: Area, d: Desk) {
            val n = a.w * a.h
            val (dr, dg, db, tmp, worst) = d.work
            // spread collects the weights first.
            for (f in same) {
                visit(f, a, d, { i, q ->
                    val p = d.base[i]
                    dr[i] = ((q shr 16) and 0xFF) * f.gain - ((p shr 16) and 0xFF)
                    dg[i] = ((q shr 8) and 0xFF) * f.gain - ((p shr 8) and 0xFF)
                    db[i] = (q and 0xFF) * f.gain - (p and 0xFF)
                    worst[i] = max(abs(dr[i]), max(abs(dg[i]), abs(db[i])))
                }, { i ->
                    dr[i] = 0f
                    dg[i] = 0f
                    db[i] = 0f
                    worst[i] = Float.MAX_VALUE
                })
                for (i in 0 until n) worst[i] = 1f - smooth(3.5f, 7f, worst[i] / max(2f, noise.pixel.at(d.light[i])))
                System.arraycopy(dr, 0, d.keep[0], 0, n)
                System.arraycopy(dg, 0, d.keep[1], 0, n)
                System.arraycopy(db, 0, d.keep[2], 0, n)
                Denoise.box(dr, tmp, a.w, a.h, 2)
                Denoise.box(dg, tmp, a.w, a.h, 2)
                Denoise.box(db, tmp, a.w, a.h, 2)
                for (i in 0 until n) {
                    val patch = max(abs(dr[i]), max(abs(dg[i]), abs(db[i])))
                    val w = worst[i] * (1f - smooth(3f, 5.5f, patch / max(1f, noise.patch.at(d.light[i]))))
                    if (w <= 0f) continue
                    val p = d.base[i]
                    d.r[i] += w * (d.keep[0][i] + ((p shr 16) and 0xFF))
                    d.g[i] += w * (d.keep[1][i] + ((p shr 8) and 0xFF))
                    d.b[i] += w * (d.keep[2][i] + (p and 0xFF))
                    d.spread[i] += w
                }
            }
            for (i in 0 until n) {
                val k = 1f / d.spread[i]
                d.r[i] *= k
                d.g[i] *= k
                d.b[i] *= k
                d.spread[i] = k
            }
        }

        /** A darker frame brings back blown highlights, a brighter one cleans up deep shadows. */
        private fun expose(f: MatchedFrame, a: Area, d: Desk) {
            val dark = f.gain > 1f
            fun fix(i: Int, q: Int, inside: Boolean) {
                val br = d.r[i]
                val bg = d.g[i]
                val bb = d.b[i]
                val top = max(br, max(bg, bb))
                val want = if (dark) smooth(190f, 245f, top) else 1f - smooth(25f, 90f, top)
                if (want <= 0f) return
                // Noise alone must not look like movement.
                val slack = 3f * f.gain * noise.pixel.at(d.light[i]) * 0.7f
                val qr = (q shr 16) and 0xFF
                val qg = (q shr 8) and 0xFF
                val qb = q and 0xFF
                val r = qr * f.gain
                val g = qg * f.gain
                val b = qb * f.gain
                val trust = when {
                    !inside -> 0f
                    dark -> 1f - smooth(14f + slack, 41f + slack, max(gap(br, r), max(gap(bg, g), gap(bb, b))))
                    max(qr, max(qg, qb)) >= 250 -> 0f
                    else -> 1f - smooth(8f + slack, 26f + slack, max(abs(br - r), max(abs(bg - g), abs(bb - b))))
                }
                if (dark) {
                    // Where the dark frame cannot be trusted, because
                    // something moved, a blown highlight stays white
                    // instead of turning grey under the shoulder.
                    val rest = (1f - trust) * want
                    val use = trust * want
                    d.r[i] += use * (r - br) + rest * br * (f.gain - 1f)
                    d.g[i] += use * (g - bg) + rest * bg * (f.gain - 1f)
                    d.b[i] += use * (b - bb) + rest * bb * (f.gain - 1f)
                } else {
                    val use = trust * want * 0.8f
                    d.r[i] += use * (r - br)
                    d.g[i] += use * (g - bg)
                    d.b[i] += use * (b - bb)
                }
            }
            visit(f, a, d, { i, q -> fix(i, q, true) }, { i -> fix(i, 0, false) })
        }

        /** Disagreement between base and dark frame. A clipped base may only be too dark, not too bright. */
        private fun gap(base: Float, dark: Float): Float =
            if (base < 235f) abs(base - dark) else max(0f, base - dark)
    }

    // ---- The one pass ---------------------------------------------------

    /**
     * Merge, clean, tone, sharpen, colour, vignette and grain, in that
     * order. Noise goes before the tone curve can lift it out of the
     * shadows and before sharpening can pick it out, and film grain
     * goes on last, so the only grain in the photo is the chosen one.
     *
     * Works in tiles. Each one reads a margin around itself, so the
     * result does not depend on tile borders or on the thread count.
     */
    fun develop(
        base: PixelRows,
        frames: List<MatchedFrame>,
        look: Look,
        sink: PixelSink,
        threads: Int = 1,
        noise: Noise = if (look.denoise) Denoise.measure(base, frames.firstOrNull { it.same } ?: frames.firstOrNull()) else QUIET,
    ) {
        val tiles = ArrayList<Area>()
        for (y in 0 until base.height step TILE_H) for (x in 0 until base.width step TILE_W) {
            tiles.add(Area(x, y, min(TILE_W, base.width - x), min(TILE_H, base.height - y)))
        }
        val next = java.util.concurrent.atomic.AtomicInteger()
        val size = min(TILE_W + 2 * Denoise.MARGIN, base.width + 1) * min(TILE_H + 2 * Denoise.MARGIN, base.height + 1)
        val work = Callable {
            val desk = Desk(size)
            val merger = Merger(base, frames, noise)
            val curve = FloatArray(1025) { toneCurve(it / 4f, look.tone) }
            while (true) {
                val t = tiles.getOrNull(next.getAndIncrement()) ?: break
                tile(t, base, merger, look, noise, curve, desk)
                sink.write(t.x, t.y, t.w, t.h, desk.out)
            }
        }
        val count = min(threads, tiles.size)
        if (count <= 1) {
            work.call()
            return
        }
        val pool = Executors.newFixedThreadPool(count)
        try {
            for (f in pool.invokeAll(List(count) { work })) f.get()
        } catch (e: ExecutionException) {
            throw e.cause ?: e
        } finally {
            pool.shutdown()
        }
    }

    /** Frames of a clean picture still differ a little, from rounding and JPEG. */
    private val QUIET = Level.flat(0f).let { z ->
        Noise(List(Denoise.LUMA_SCALES) { z }, List(Denoise.CHROMA_SCALES) { z }, Level.flat(3f), Level.flat(1.5f))
    }

    private fun tile(
        t: Area, base: PixelRows, merger: Merger, look: Look, noise: Noise, curve: FloatArray, d: Desk,
    ) {
        val w = base.width
        val h = base.height
        val margin = if (look.denoise) Denoise.MARGIN else 4
        val ax = max(0, t.x - margin)
        val ay = max(0, t.y - margin)
        val a = Area(ax, ay, min(w, t.x + t.w + margin) - ax, min(h, t.y + t.h + margin) - ay)
        merger.merge(a, d)
        // Small photos and odd edges: colour cells need whole pairs.
        if (look.denoise && a.w >= 16 && a.h >= 16) clean(a, d, noise)

        val r = d.r
        val g = d.g
        val b = d.b
        val l = d.y
        val n = a.w * a.h
        for (i in 0 until n) {
            r[i] = curve[(r[i] * 4f + 0.5f).toInt().coerceIn(0, 1020)]
            g[i] = curve[(g[i] * 4f + 0.5f).toInt().coerceIn(0, 1020)]
            b[i] = curve[(b[i] * 4f + 0.5f).toInt().coerceIn(0, 1020)]
            l[i] = Colour.luma(r[i], g[i], b[i])
        }
        val m = look.matrix
        val cx = w / 2f
        val cy = h / 2f
        val maxDist2 = cx * cx + cy * cy
        val scan = detailScale(w, h)
        val sharpen = look.sharpen > 0f && w >= 3 && h >= 3
        for (y in t.y until t.y + t.h) {
            val dy = y - cy
            val darkLine = look.scanlines && y % (3 * scan) < scan
            for (x in t.x until t.x + t.w) {
                val i = (y - a.y) * a.w + x - a.x
                var pr = r[i]
                var pg = g[i]
                var pb = b[i]
                if (sharpen) {
                    var sum = 0f
                    var c = 0
                    for (yy in max(0, y - 1)..min(h - 1, y + 1)) for (xx in max(0, x - 1)..min(w - 1, x + 1)) {
                        sum += l[(yy - a.y) * a.w + xx - a.x]
                        c++
                    }
                    val diff = l[i] - sum / c
                    // Differences as small as the noise are faded out.
                    val core = 3f + 1.5f * noise.luma[0].at(l[i]) * Math.sqrt(d.spread[i].toDouble()).toFloat()
                    val add = look.sharpen * diff * min(1f, abs(diff) / core)
                    pr = (pr + add).coerceIn(0f, 255f)
                    pg = (pg + add).coerceIn(0f, 255f)
                    pb = (pb + add).coerceIn(0f, 255f)
                }
                val dx = x - cx
                val vig = (1f - look.vignette * ((dx * dx + dy * dy) / maxDist2) * 2.2f).coerceIn(0.35f, 1f)
                val grain = if (look.grain > 0f) grainNoise(x / 2, y / 2, look.seed) * look.grain else 0f
                var fr = ((m[0] * pr + m[1] * pg + m[2] * pb + m[4]) * vig + grain).coerceIn(0f, 255f)
                var fg = ((m[5] * pr + m[6] * pg + m[7] * pb + m[9]) * vig + grain).coerceIn(0f, 255f)
                var fb = ((m[10] * pr + m[11] * pg + m[12] * pb + m[14]) * vig + grain).coerceIn(0f, 255f)
                if (darkLine) {
                    fr *= 0.88f
                    fg *= 0.88f
                    fb *= 0.88f
                }
                if (look.lut < 1f) {
                    fr = fr * look.lut + pr * (1f - look.lut)
                    fg = fg * look.lut + pg * (1f - look.lut)
                    fb = fb * look.lut + pb * (1f - look.lut)
                }
                d.out[(y - t.y) * t.w + x - t.x] =
                    (0xFF shl 24) or (fr.toInt() shl 16) or (fg.toInt() shl 8) or fb.toInt()
            }
        }
    }

    /** Split into brightness and colour, clean both, and put them back together. */
    private fun clean(a: Area, d: Desk, noise: Noise) {
        val w = a.w
        val h = a.h
        val cw = w / 2
        val ch = h / 2
        val n = w * h
        Colour.split(d.r, d.g, d.b, d.y, d.cb, d.cr, w, h)
        // What the photo's own pixels add on top of the half-size colour
        // is almost only noise, so it is dropped, as JPEG already does.
        System.arraycopy(d.y, 0, d.light, 0, n)
        Denoise.box(d.light, d.work[0], w, h, 2)
        Colour.halve(d.light, d.halfLight, w, h)
        Colour.halve(d.spread, d.halfSpread, w, h)
        Denoise.cleanLuma(d.y, d.light, d.spread, w, h, noise, d.work, d.keep)
        Denoise.cleanChroma(d.cb, d.cr, d.halfLight, d.halfSpread, cw, ch, noise, d.work, d.keep)
        for (y in 0 until h) {
            val v = (y - 0.5f) / 2f
            val y0 = v.toInt().coerceIn(0, ch - 1)
            val y1 = min(y0 + 1, ch - 1)
            val fy = (v - y0).coerceIn(0f, 1f)
            for (x in 0 until w) {
                val u = (x - 0.5f) / 2f
                val x0 = u.toInt().coerceIn(0, cw - 1)
                val x1 = min(x0 + 1, cw - 1)
                val fx = (u - x0).coerceIn(0f, 1f)
                fun mix(c: FloatArray) =
                    (c[y0 * cw + x0] * (1 - fx) + c[y0 * cw + x1] * fx) * (1 - fy) +
                        (c[y1 * cw + x0] * (1 - fx) + c[y1 * cw + x1] * fx) * fy
                val i = y * w + x
                val l = d.y[i]
                val cb = mix(d.cb)
                val cr = mix(d.cr)
                d.r[i] = l + cr
                d.b[i] = l + cb
                d.g[i] = l - (0.299f * cr + 0.114f * cb) / 0.587f
            }
        }
    }
}
