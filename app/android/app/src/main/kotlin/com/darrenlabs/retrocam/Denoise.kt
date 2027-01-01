package com.darrenlabs.retrocam

import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sqrt

/** One measured strength per brightness band, because noise is stronger in some tones than others. */
class Level(val bins: FloatArray) {
    fun at(luma: Float): Float {
        val t = (luma / 32f - 0.5f).coerceIn(0f, BINS - 1f)
        val i = min(t.toInt(), BINS - 2)
        val f = t - i
        return bins[i] * (1 - f) + bins[i + 1] * f
    }

    val typical: Float get() = bins.sorted()[BINS / 2]

    companion object {
        const val BINS = 8
        fun flat(v: Float) = Level(FloatArray(BINS) { v })
    }
}

/**
 * How noisy one single frame is, measured from the photo itself.
 * luma and chroma hold one level per detail size, fine to coarse.
 * pixel and patch describe how much two frames of the same still
 * scene differ, per pixel and over 5x5 patches. Anything beyond that
 * is movement, not noise.
 */
class Noise(val luma: List<Level>, val chroma: List<Level>, val pixel: Level, val patch: Level) {
    val typical: Float
        get() = sqrt(luma.map { it.typical * it.typical }.sum() + chroma.map { it.typical * it.typical }.sum())
}

/**
 * Multi-scale noise removal. Each pass splits off detail of one size
 * and keeps only what rises above the measured noise of that size, so
 * edges and texture stay and grain, blotches, and colour speckle go.
 */
object Denoise {
    const val LUMA_SCALES = 3
    const val CHROMA_SCALES = 4

    /** Rows and columns around a tile that the coarsest pass reaches. Even, so chroma cells line up. */
    const val MARGIN = 68

    /** 5x5 smoothing with gaps of [step]. */
    fun blur(src: FloatArray, dst: FloatArray, tmp: FloatArray, w: Int, h: Int, step: Int) {
        val s2 = step * 2
        for (y in 0 until h) {
            val o = y * w
            for (x in 0 until w) {
                val a: Float
                val b: Float
                val c: Float
                val d: Float
                if (x >= s2 && x < w - s2) {
                    a = src[o + x - s2]; b = src[o + x - step]; c = src[o + x + step]; d = src[o + x + s2]
                } else {
                    a = src[o + max(0, x - s2)]; b = src[o + max(0, x - step)]
                    c = src[o + min(w - 1, x + step)]; d = src[o + min(w - 1, x + s2)]
                }
                tmp[o + x] = (a + d) * 0.0625f + (b + c) * 0.25f + src[o + x] * 0.375f
            }
        }
        for (y in 0 until h) {
            val o = y * w
            val a = max(0, y - s2) * w
            val b = max(0, y - step) * w
            val c = min(h - 1, y + step) * w
            val d = min(h - 1, y + s2) * w
            for (x in 0 until w) {
                dst[o + x] = (tmp[a + x] + tmp[d + x]) * 0.0625f + (tmp[b + x] + tmp[c + x]) * 0.25f + tmp[o + x] * 0.375f
            }
        }
    }

    /** Mean over a square of 2 * [r] + 1, in place. */
    fun box(a: FloatArray, tmp: FloatArray, w: Int, h: Int, r: Int) {
        val k = 1f / (2 * r + 1)
        for (y in 0 until h) {
            val o = y * w
            for (x in 0 until w) {
                var s = 0f
                for (i in -r..r) s += a[o + (x + i).coerceIn(0, w - 1)]
                tmp[o + x] = s * k
            }
        }
        for (y in 0 until h) {
            val o = y * w
            for (x in 0 until w) a[o + x] = 0f
            for (i in -r..r) {
                val p = (y + i).coerceIn(0, h - 1) * w
                for (x in 0 until w) a[o + x] += tmp[p + x] * k
            }
        }
    }

    private val TAP = floatArrayOf(0.0625f, 0.25f, 0.375f, 0.25f, 0.0625f)

    /**
     * Clean [planes] in place, coarser with every pass. A neighbour
     * only counts as far as noise could explain its difference, so
     * smoothing stops at edges instead of running across them. The
     * planes are judged together: an edge that one colour channel shows
     * clearly holds the other one too. [luma] says how bright each spot
     * is, and [spread] how much noise variance is left there after
     * averaging frames: 1 for a single frame, 0.25 for four.
     */
    private fun clean(
        planes: List<FloatArray>, luma: FloatArray, spread: FloatArray, w: Int, h: Int,
        levels: List<Level>, strength: Float, work: Array<FloatArray>, guides: Array<FloatArray>,
    ) {
        val limit = work[4]
        val a = planes[0]
        val b = planes.getOrNull(1)
        val guideA = guides[0]
        val guideB = guides[1]
        for (j in levels.indices) {
            // Compare lightly smoothed values: a single noisy pixel would
            // find no neighbour like itself and stay behind as a speck.
            blur(a, guideA, work[0], w, h, 1)
            if (b != null) blur(b, guideB, work[0], w, h, 1)
            // The smoothing took the finest noise out, and every pass
            // takes out its own size. This is what is left.
            val left = Level(FloatArray(Level.BINS) { k ->
                var sum = 0f
                for (i in min(j + 1, levels.size - 1) until levels.size) sum += levels[i].bins[k] * levels[i].bins[k]
                sum * planes.size * strength * strength
            })
            for (i in 0 until w * h) limit[i] = 1f / max(0.05f, left.at(luma[i]) * spread[i])
            val step = 1 shl j
            val outA = work[0]
            val outB = work[1]
            for (y in 0 until h) for (x in 0 until w) {
                val i = y * w + x
                val va = guideA[i]
                val vb = if (b != null) guideB[i] else 0f
                val k = limit[i]
                var sum = 0f
                var sa = 0f
                var sb = 0f
                for (v in 0..4) {
                    val yy = y + (v - 2) * step
                    val o = (if (yy < 0) 0 else if (yy >= h) h - 1 else yy) * w
                    for (u in 0..4) {
                        val xx = x + (u - 2) * step
                        val n = o + (if (xx < 0) 0 else if (xx >= w) w - 1 else xx)
                        val da = guideA[n] - va
                        var d = da * da
                        if (b != null) {
                            val db = guideB[n] - vb
                            d += db * db
                        }
                        val t = 1f - d * k
                        if (t <= 0f) continue
                        val q = t * t * TAP[v] * TAP[u]
                        sum += q
                        sa += q * a[n]
                        if (b != null) sb += q * b[n]
                    }
                }
                outA[i] = sa / sum
                outB[i] = sb / sum
            }
            System.arraycopy(outA, 0, a, 0, w * h)
            if (b != null) System.arraycopy(outB, 0, b, 0, w * h)
        }
    }

    // Two noisy values differ by 1.4 times the noise on average, so a
    // limit near 3 lets nearly all noise through to be averaged.
    private const val LUMA_STRENGTH = 3.2f
    private const val CHROMA_STRENGTH = 5.5f

    /** A little of the original texture stays, or skin and walls look like plastic. */
    private const val LUMA_KEEP = 0.12f

    fun cleanLuma(y: FloatArray, luma: FloatArray, spread: FloatArray, w: Int, h: Int, noise: Noise, work: Array<FloatArray>, guides: Array<FloatArray>) {
        System.arraycopy(y, 0, work[3], 0, w * h)
        clean(listOf(y), luma, spread, w, h, noise.luma, LUMA_STRENGTH, work, guides)
        for (i in 0 until w * h) y[i] += (work[3][i] - y[i]) * LUMA_KEEP
    }

    fun cleanChroma(cb: FloatArray, cr: FloatArray, luma: FloatArray, spread: FloatArray, w: Int, h: Int, noise: Noise, work: Array<FloatArray>, guides: Array<FloatArray>) =
        clean(listOf(cb, cr), luma, spread, w, h, noise.chroma, CHROMA_STRENGTH, work, guides)

    // ---- Measuring ------------------------------------------------------

    private const val WINDOW = 256

    /** Collects samples per brightness band and turns them into a Level. */
    private class Samples {
        private val values = Array(Level.BINS) { ArrayList<Float>() }
        fun add(luma: Float, v: Float) {
            values[(luma / 32f).toInt().coerceIn(0, Level.BINS - 1)].add(v)
        }

        fun level(share: Double, scale: Float, atLeast: Int): Level {
            val bins = FloatArray(Level.BINS) { b ->
                val v = values[b]
                if (v.size < atLeast) Float.NaN else v.sorted()[(v.size * share).toInt().coerceAtMost(v.size - 1)] * scale
            }
            if (bins.all { it.isNaN() }) return Level.flat(0f)
            return Level(FloatArray(Level.BINS) { b ->
                // An empty band takes the value of the nearest one.
                (0 until Level.BINS).filter { !bins[it].isNaN() }.minBy { abs(it - b) }.let { bins[it] }
            })
        }
    }

    private fun smaller(a: Level, b: Level) = Level(FloatArray(Level.BINS) { min(a.bins[it], b.bins[it]) })

    private const val MAD = 1.4826f

    /** How the highest believable noise splits over the detail sizes, luma first. */
    private val CEILING = floatArrayOf(1f, 0.5f, 0.35f, 0.5f, 0.5f, 0.4f, 0.3f)

    /**
     * Measure the noise of one frame. The quietest parts of the photo
     * give one answer, which fine texture everywhere can fool. Two
     * frames of the same scene give a second one, which movement can
     * fool. The smaller of the two is used. At a low [iso] there is
     * little noise to find, so grass or fabric in daylight is never
     * mistaken for it.
     */
    fun measure(base: PixelRows, other: MatchedFrame?, iso: Int? = null): Noise {
        val most = if (iso == null) Level.flat(12f) else Level.flat(0.25f * sqrt(iso.toFloat().coerceIn(25f, 2300f)))
        val w = base.width
        val h = base.height
        val ww = min(WINDOW, w) and 1.inv()
        val wh = min(WINDOW, h) and 1.inv()
        val cols = (w / ww).coerceIn(1, 6)
        val lines = (h / wh).coerceIn(1, 5)
        val single = List(LUMA_SCALES + CHROMA_SCALES) { Samples() }
        val pair = List(LUMA_SCALES + CHROMA_SCALES) { Samples() }
        val pixel = Samples()
        val patch = Samples()
        val n = ww * wh
        val a = IntArray(n)
        val b = IntArray(n)
        val rgb = Array(3) { FloatArray(n) }
        val y = FloatArray(n)
        val light = FloatArray(n)
        val smallLight = FloatArray(n / 4)
        val cb = FloatArray(n / 4)
        val cr = FloatArray(n / 4)
        val low = FloatArray(n)
        val tmp = FloatArray(n)

        fun scales(plane: FloatArray, shade: FloatArray, pw: Int, ph: Int, count: Int, tile: Int, first: Int, into: List<Samples>, tiles: Boolean, scale: Float) {
            val values = FloatArray(tile * tile)
            for (j in 0 until count) {
                blur(plane, low, tmp, pw, ph, 1 shl j)
                val edge = if (pw >= 128) min(pw, ph) / 8 else 0
                if (tiles) {
                    for (ty in edge..ph - edge - tile step tile) for (tx in edge..pw - edge - tile step tile) {
                        var k = 0
                        var sum = 0f
                        for (yy in ty until ty + tile) for (xx in tx until tx + tile) {
                            val i = yy * pw + xx
                            values[k++] = abs(plane[i] - low[i])
                            sum += shade[i]
                        }
                        values.sort()
                        into[first + j].add(sum / k, values[k / 2])
                    }
                } else {
                    for (i in 0 until pw * ph step 3) into[first + j].add(shade[i], abs(plane[i] - low[i]) * scale)
                }
                System.arraycopy(low, 0, plane, 0, pw * ph)
            }
        }

        for (gy in 0 until lines) for (gx in 0 until cols) {
            val x0 = ((w - ww).toLong() * (2 * gx + 1) / (2 * cols)).toInt()
            val y0 = ((h - wh).toLong() * (2 * gy + 1) / (2 * lines)).toInt()
            base.read(x0, y0, ww, wh, a)
            for (i in 0 until n) {
                rgb[0][i] = ((a[i] shr 16) and 0xFF).toFloat()
                rgb[1][i] = ((a[i] shr 8) and 0xFF).toFloat()
                rgb[2][i] = (a[i] and 0xFF).toFloat()
            }
            Colour.split(rgb[0], rgb[1], rgb[2], y, cb, cr, ww, wh)
            System.arraycopy(y, 0, light, 0, n)
            box(light, tmp, ww, wh, 2)
            Colour.halve(light, smallLight, ww, wh)
            scales(y, light, ww, wh, LUMA_SCALES, 16, 0, single, true, 1f)
            scales(cb, smallLight, ww / 2, wh / 2, CHROMA_SCALES, 8, LUMA_SCALES, single, true, 1f)
            scales(cr, smallLight, ww / 2, wh / 2, CHROMA_SCALES, 8, LUMA_SCALES, single, true, 1f)

            val f = other ?: continue
            val (sx, sy) = f.shiftAt(x0 + ww / 2, y0 + wh / 2)
            if (x0 + sx < 0 || y0 + sy < 0 || x0 + sx + ww > w || y0 + sy + wh > h) continue
            f.rows.read(x0 + sx, y0 + sy, ww, wh, b)
            // Both frames are noisy, so their difference is scaled back to one.
            val k = 1f / sqrt(1f + f.gain * f.gain)
            for (i in 0 until n) {
                rgb[0][i] -= ((b[i] shr 16) and 0xFF) * f.gain
                rgb[1][i] -= ((b[i] shr 8) and 0xFF) * f.gain
                rgb[2][i] -= (b[i] and 0xFF) * f.gain
            }
            for (i in 0 until n step 7) for (c in rgb) pixel.add(light[i], abs(c[i]))
            Colour.split(rgb[0], rgb[1], rgb[2], y, cb, cr, ww, wh)
            scales(y, light, ww, wh, LUMA_SCALES, 16, 0, pair, false, k)
            scales(cb, smallLight, ww / 2, wh / 2, CHROMA_SCALES, 8, LUMA_SCALES, pair, false, k)
            scales(cr, smallLight, ww / 2, wh / 2, CHROMA_SCALES, 8, LUMA_SCALES, pair, false, k)
            for (c in rgb) {
                box(c, tmp, ww, wh, 2)
                for (i in 0 until n step 7) patch.add(light[i], abs(c[i]))
            }
        }
        val levels = single.mapIndexed { i, s ->
            val quiet = smaller(s.level(0.2, MAD * 1.15f, 4), Level.flat(most.typical * CEILING[i]))
            if (other == null) quiet else {
                val both = pair[i].level(0.5, MAD, 200)
                if (both.bins.all { it == 0f }) quiet else smaller(quiet, both)
            }
        }
        val luma = levels.take(LUMA_SCALES)
        val chroma = levels.drop(LUMA_SCALES)
        // When most of the scene moved, the measured difference is
        // movement. What the noise alone could cause is the ceiling.
        val all = FloatArray(Level.BINS) { b ->
            sqrt(luma.map { it.bins[b] * it.bins[b] }.sum() + 3f * chroma.map { it.bins[b] * it.bins[b] }.sum())
        }
        val coarse = FloatArray(Level.BINS) { b ->
            sqrt(luma.drop(1).map { it.bins[b] * it.bins[b] }.sum() + 3f * chroma.drop(1).map { it.bins[b] * it.bins[b] }.sum())
        }
        return Noise(
            luma, chroma,
            smaller(pixel.level(0.5, MAD, 200), Level(FloatArray(Level.BINS) { 1.8f * all[it] + 1f })),
            smaller(patch.level(0.5, MAD, 200), Level(FloatArray(Level.BINS) { 1.8f * coarse[it] + 0.7f })),
        )
    }
}

/** Brightness at full size, colour at half size, as JPEG itself stores it. */
object Colour {
    fun luma(r: Float, g: Float, b: Float) = 0.299f * r + 0.587f * g + 0.114f * b

    fun halve(src: FloatArray, dst: FloatArray, w: Int, h: Int) {
        for (y in 0 until h / 2) for (x in 0 until w / 2) {
            val i = 2 * y * w + 2 * x
            dst[y * (w / 2) + x] = (src[i] + src[i + 1] + src[i + w] + src[i + w + 1]) * 0.25f
        }
    }

    fun split(r: FloatArray, g: FloatArray, b: FloatArray, y: FloatArray, cb: FloatArray, cr: FloatArray, w: Int, h: Int) {
        for (i in 0 until w * h) y[i] = luma(r[i], g[i], b[i])
        for (yy in 0 until h / 2) for (xx in 0 until w / 2) {
            val i = 2 * yy * w + 2 * xx
            val l = y[i] + y[i + 1] + y[i + w] + y[i + w + 1]
            val o = yy * (w / 2) + xx
            cb[o] = (b[i] + b[i + 1] + b[i + w] + b[i + w + 1] - l) * 0.25f
            cr[o] = (r[i] + r[i + 1] + r[i + w] + r[i + w + 1] - l) * 0.25f
        }
    }
}
