package com.darrenlabs.retrocam

import java.util.Random
import kotlin.math.abs
import kotlin.math.pow
import kotlin.math.sin
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

internal class ArrayRows(
    override val width: Int,
    override val height: Int,
    val pixels: IntArray,
) : PixelRows {
    override fun read(x: Int, y: Int, w: Int, h: Int, out: IntArray) {
        require(x >= 0 && y >= 0 && x + w <= width && y + h <= height) { "read outside the photo" }
        for (i in 0 until h) System.arraycopy(pixels, (y + i) * width + x, out, i * w, w)
    }
}

internal fun grey(v: Double): Int {
    val c = Math.round(v).toInt().coerceIn(0, 255)
    return (0xFF shl 24) or (c shl 16) or (c shl 8) or c
}

internal fun rows(w: Int, h: Int, pixel: (Int, Int) -> Int) =
    ArrayRows(w, h, IntArray(w * h) { pixel(it % w, it / w) })

internal val Int.red get() = (this shr 16) and 0xFF

internal val identity = FloatArray(20).also { for (i in 0..3) it[i * 6] = 1f }

internal fun plain(tone: Float = 0f, sharpen: Float = 0f, denoise: Boolean = false) =
    Look(identity, 0f, 0f, 1, false, 1f, tone, sharpen, denoise)

internal fun run(
    base: PixelRows,
    frames: List<MatchedFrame> = emptyList(),
    look: Look = plain(),
    threads: Int = 1,
    iso: Int? = null,
): IntArray {
    val out = IntArray(base.width * base.height)
    PhotoMath.develop(base, frames, look, { x, y, w, h, px ->
        for (i in 0 until h) System.arraycopy(px, i * w, out, (y + i) * base.width + x, w)
    }, threads, Denoise.measure(base, frames.firstOrNull { it.same } ?: frames.firstOrNull(), iso))
    return out
}

class PhotoMathTest {
    private val w = 800
    private val h = 600

    /**
     * Scene light in linear units: texture from deep shadow to three
     * times sensor white. Hard to align on purpose. The smooth ramp
     * makes a shift look like a brightness change, and the strongest
     * texture repeats itself every 29 by 24 pixels.
     */
    private fun light(x: Int, y: Int): Double {
        val ramp = 0.004 * (750.0).pow(x / 800.0)
        val texture = 1 + 0.25 * sin(x * 0.11) * sin(y * 0.13) + 0.2 * sin(x * 0.041 + y * 0.067)
        return ramp * texture
    }

    private fun shoot(ev: Double, sx: Int = 0, sy: Int = 0, noise: Double = 0.0, seed: Long = 1): PixelRows {
        val random = Random(seed)
        return rows(w, h) { x, y ->
            val v = 255 * (light(x - sx, y - sy) * 2.0.pow(ev)).coerceAtMost(1.0).pow(1 / 2.2)
            grey(v + random.nextGaussian() * noise)
        }
    }

    @Test
    fun matchFindsTheExactShiftAcrossExposures() {
        val base = shoot(0.0, noise = 1.5)
        for ((sx, sy) in listOf(7 to -5, -38 to 22, 61 to 45)) {
            for (ev in listOf(-1.5, 1.5)) {
                val m = PhotoMath.match(base, shoot(ev, sx, sy, 1.5, 9))
                assertNotNull("shift $sx,$sy at $ev EV", m)
                assertEquals("dx at $ev EV", sx, m!!.dx)
                assertEquals("dy at $ev EV", sy, m.dy)
                assertEquals(2.0.pow(-ev / 2.2), m.gain.toDouble(), 0.06)
            }
        }
    }

    @Test
    fun matchIsFastEnoughForAFullSizePhoto() {
        val big = { ev: Double, s: Int ->
            rows(4000, 3000) { x, y ->
                grey(255 * (light((x - s) / 5, (y - s) / 5) * 2.0.pow(ev)).coerceAtMost(1.0).pow(1 / 2.2))
            }
        }
        val base = big(0.0, 0)
        val dark = big(-1.5, 180)
        val start = System.nanoTime()
        val m = PhotoMath.match(base, dark)!!
        val ms = (System.nanoTime() - start) / 1_000_000
        println("match 12MP: $ms ms, shift ${m.dx},${m.dy}")
        assertTrue("shift ${m.dx},${m.dy}", abs(m.dx - 180) <= 5 && abs(m.dy - 180) <= 5)
        assertTrue("took $ms ms", ms < 5000)
    }

    @Test
    fun matchRejectsAnotherSceneAndKeepsAnUnchangedExposureForAveraging() {
        val base = shoot(0.0)
        val other = rows(w, h) { x, y -> grey(128 + 110 * sin(x * 0.9 + y * y * 0.01)) }
        assertNull(PhotoMath.match(base, other))
        assertTrue(PhotoMath.match(base, shoot(0.0, seed = 3))!!.same)
    }

    @Test
    fun hdrBringsBackBlownHighlightsAndKeepsMidtones() {
        val base = shoot(0.0)
        val m = PhotoMath.match(base, shoot(-1.5, 6, 3))!!
        val out = run(base, listOf(m))
        fun range(from: Int, until: Int, px: IntArray): Int {
            val v = (from until until).map { px[300 * w + it].red }
            return v.max() - v.min()
        }
        val input = (base as ArrayRows).pixels
        // Around 1.5x sensor white: flat in the base, textured after merging.
        assertEquals(0, range(708, 740, input))
        assertTrue("highlight texture", range(708, 740, out) > 8)
        for (x in 0 until w) {
            val p = input[300 * w + x].red
            if (p < 165) assertTrue("midtone at $x", abs(p - out[300 * w + x].red) <= 1)
        }
    }

    @Test
    fun hdrIgnoresSomethingThatMoved() {
        val base = shoot(0.0)
        // A dark object covers part of the highlights in the second frame only.
        val dark = shoot(-1.5) as ArrayRows
        val blocked = rows(w, h) { x, y ->
            if (x in 720..770 && y in 200..300) grey(20.0) else dark.pixels[y * w + x]
        }
        val m = PhotoMath.match(base, blocked)!!
        val out = run(base, listOf(m))
        for (y in 205..295) for (x in 725..765) {
            assertTrue("ghost at $x,$y", out[y * w + x].red >= 250)
        }
    }

    @Test
    fun shoulderKeepsToneOrder() {
        var last = -1f
        for (i in 0..408) {
            val v = PhotoMath.shoulder(i.toFloat(), 408f)
            assertTrue(v > last && v <= 255f)
            last = v
        }
        assertEquals(255f, last, 0.01f)
        assertEquals(120f, PhotoMath.shoulder(120f, 408f), 0f)
    }

    @Test
    fun nightHalvesNoiseAndIgnoresMovement() {
        fun frame(seed: Long, shift: Int, object_: Int?): PixelRows {
            val r = Random(seed)
            return rows(w, h) { x, y ->
                val v = 60 + 30 * sin((x - shift) * 0.05) * sin(y * 0.06)
                val covered = object_ != null && x in object_..object_ + 40 && y in 100..200
                grey((if (covered) 200.0 else v) + r.nextGaussian() * 6)
            }
        }
        val base = frame(1, 0, null)
        val frames = listOf(frame(2, 3, 300), frame(3, -4, 360), frame(4, 5, null)).map {
            PhotoMath.match(base, it)!!
        }
        val out = run(base, frames)
        fun error(px: IntArray, xs: IntRange): Double {
            var sum = 0.0
            var n = 0
            for (y in 100..200) for (x in xs) {
                val clean = 60 + 30 * sin(x * 0.05) * sin(y * 0.06)
                sum += (px[y * w + x].red - clean).pow(2)
                n++
            }
            return Math.sqrt(sum / n)
        }
        val before = error((base as ArrayRows).pixels, 450..700)
        val after = error(out, 450..700)
        assertTrue("noise $before to $after", after < before * 0.6)
        // No ghost where the object passed: no worse than the single frame.
        assertTrue(error(out, 300..400) < before)
    }

    @Test
    fun bandsGiveTheSamePhotoAsOneThread() {
        val base = shoot(0.0, noise = 3.0)
        val m = PhotoMath.match(base, shoot(-1.5, 9, 4, 3.0, 5))!!
        val look = Look(identity, 0.3f, 5f, 3, true, 0.7f, 1f, 0.35f, true)
        assertArrayEquals(
            run(base, listOf(m), look = look, threads = 1),
            run(base, listOf(m), look = look, threads = 4),
        )
    }

    @Test
    fun toneCurveKeepsBlackAndWhiteAndOrder() {
        for (strength in listOf(1f, 1.5f)) {
            assertEquals(0f, PhotoMath.toneCurve(0f, strength), 0f)
            assertEquals(255f, PhotoMath.toneCurve(255f, strength), 0.001f)
            assertTrue(PhotoMath.toneCurve(40f, strength) > 48f)
            for (i in 1..255) {
                assertTrue(PhotoMath.toneCurve(i.toFloat(), strength) > PhotoMath.toneCurve(i - 1f, strength))
            }
        }
    }

    @Test
    fun sharpeningLeavesNoiseAloneAndLiftsEdges() {
        val noisy = rows(64, 64) { x, y -> grey(120.0 + (x + y) % 2) }
        val flat = run(noisy, look = plain(sharpen = 0.35f))
        for (p in flat) assertTrue(p.red in 119..122)
        val edge = rows(64, 64) { x, _ -> grey(if (x < 32) 100.0 else 200.0) }
        val out = run(edge, look = plain(sharpen = 0.35f))
        assertTrue(out[32 * 64 + 31].red < 95 && out[32 * 64 + 32].red > 205)
    }

    @Test
    fun exposureStatsSeeClippingAndCrushing() {
        val s = PhotoMath.exposureStats(PhotoMath.proxy(rows(400, 400) { x, _ -> grey(if (x < 100) 255.0 else if (x < 300) 120.0 else 5.0) }))
        assertEquals(0.25, s.highlights, 0.01)
        assertEquals(0.25, s.shadows, 0.01)
    }

    /**
     * The colour pass exists twice: here, and in filters.dart for
     * Darkroom and as a fallback. app/test/golden/colour_pass.txt pins
     * both to the same pixels, and native_parity_test.dart checks Dart.
     */
    @Test
    fun colourPassMatchesDart() {
        val lines = java.io.File("../../test/golden/colour_pass.txt").readLines().filter { it.isNotBlank() }
        assertTrue(lines.size >= 5)
        for (line in lines) {
            val (head, pixels) = line.split("|")
            val f = head.trim().split(" ")
            val matrix = f[5].split(",").map { it.toFloat() }.toFloatArray()
            val look = Look(matrix, f[1].toFloat(), f[2].toFloat(), f[3].toInt(), f[4] == "true", f[6].toFloat(), 0f, 0f, false)
            val src = rows(32, 24) { x, y ->
                (0xFF shl 24) or ((x * 8) shl 16) or ((y * 10) shl 8) or ((x * y * 3) % 256)
            }
            val expected = pixels.trim().split(" ").map { it.toInt(16) }
            val out = run(src, look = look)
            for (i in expected.indices) for (shift in intArrayOf(16, 8, 0)) {
                val a = (expected[i] shr shift) and 0xFF
                val b = (out[i] shr shift) and 0xFF
                assertTrue("${f[0]} pixel $i: dart $a, kotlin $b", abs(a - b) <= 1)
            }
        }
    }

    @Test
    fun heldAngleSettlesOnQuarterTurns() {
        assertEquals(0, settleDegrees(0, 20))
        assertEquals(90, settleDegrees(0, 80))
        assertEquals(270, settleDegrees(0, 275))
        assertEquals(0, settleDegrees(270, 350))
        // Flat on a table, or halfway between two positions: no change.
        assertEquals(90, settleDegrees(90, -1))
        assertEquals(90, settleDegrees(90, 45))
    }

    @Test
    fun tiltFollowsTheHorizon() {
        assertEquals(0.0, tiltDegrees(0f, 9.8f, 0f)!!, 0.01)
        // OrientationEventListener calls these 90 and 270 too.
        assertEquals(90.0, tiltDegrees(-9.8f, 0f, 0f)!!, 0.01)
        assertEquals(-90.0, tiltDegrees(9.8f, 0f, 0f)!!, 0.01)
        assertNull(tiltDegrees(0.2f, 0.3f, 9.8f))
    }
}
