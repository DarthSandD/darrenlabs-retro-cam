package com.darrenlabs.retrocam

import java.io.File
import java.util.Random
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.floor
import kotlin.math.pow
import kotlin.math.sin
import kotlin.math.sqrt
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The scene that failed on a real phone with v45: a patterned wall in
 * dim indoor light, nothing blown out and nothing pitch black. v45
 * took one frame, had no noise removal, and then lifted and sharpened
 * the noise. Everything here compares with that.
 */
class LowLightTest {
    private val w = 1600
    private val h = 1200

    private class Rgb(val r: Double, val g: Double, val b: Double)

    private fun hash(x: Int, y: Int): Double {
        var n = x * 73856093 xor y * 19349663
        n = (n xor (n shr 13)) * 1274126177
        return ((n xor (n shr 16)) and 0xFFFF) / 65535.0
    }

    /** Bricks with mortar and faint relief, green leaves, and a lamp in the middle. */
    private fun scene(x: Double, y: Double): Rgb {
        val line = floor(y / 44).toInt()
        val u = x + (if (line and 1 == 0) 0.0 else 45.0)
        val brick = floor(u / 90).toInt()
        val inX = u - brick * 90
        val inY = y - line * 44
        val edge = minOf(inX, 90 - inX, inY, 44 - inY)
        val mortar = (1 - (edge / 4).coerceIn(0.0, 1.0)) * 34
        val relief = 3 * sin(x * 0.35 + brick) * sin(y * 0.28 + line)
        var v = 92 + 10 * (hash(brick, line) - 0.5) - mortar + relief
        var c = Rgb(v * 1.06, v * 0.95, v * 0.82)
        val lx = floor(x / 170).toInt()
        val ly = floor(y / 140).toInt()
        val dx = x - (lx * 170 + 60 + 50 * hash(lx, ly + 99))
        val dy = y - (ly * 140 + 50 + 40 * hash(lx + 77, ly))
        val radius = 30 + 9 * cos(5 * Math.atan2(dy, dx))
        if (dx * dx + dy * dy < radius * radius) {
            v = 62 + 7 * sin(dx * 0.5)
            c = Rgb(v * 0.55, v * 1.1, v * 0.75)
        }
        val lamp = 1.15 - 0.55 * ((x - w / 2.0).pow(2) + (y - h / 2.0).pow(2)) / (w * w / 4.0)
        return Rgb(c.r * lamp, c.g * lamp, c.b * lamp)
    }

    private fun clean() = rows(w, h) { x, y ->
        val c = scene(x.toDouble(), y.toDouble())
        pack(c.r, c.g, c.b)
    }

    private fun pack(r: Double, g: Double, b: Double): Int {
        fun c(v: Double) = Math.round(v).toInt().coerceIn(0, 255)
        return (0xFF shl 24) or (c(r) shl 16) or (c(g) shl 8) or c(b)
    }

    /**
     * One hand-held shot. Phone noise after the camera's own JPEG
     * processing is not clean speckle: part of it is fine, part is
     * smeared over a few pixels, and colour noise comes in blotches.
     */
    private fun shot(seed: Long, mx: Double = 0.0, my: Double = 0.0, degrees: Double = 0.0, object_: Int? = null): PixelRows {
        val r = Random(seed)
        fun field(cw: Int, ch: Int, smooth: Int, sigma: Double): FloatArray {
            val a = FloatArray(cw * ch) { r.nextGaussian().toFloat() }
            val tmp = FloatArray(cw * ch)
            repeat(smooth) { Denoise.box(a, tmp, cw, ch, 1) }
            val rms = sqrt(a.sumOf { (it * it).toDouble() } / a.size)
            for (i in a.indices) a[i] = (a[i] * sigma / rms).toFloat()
            return a
        }
        val fine = field(w, h, 0, 5.0)
        val smear = field(w, h, 2, 4.0)
        val cw = w / 2
        val cb = field(cw, h / 2, 2, 4.0)
        val cr = field(cw, h / 2, 2, 4.0)
        val cb2 = field(w / 8, h / 8, 1, 2.0)
        val t = Math.toRadians(degrees)
        return rows(w, h) { x, y ->
            val px = x - w / 2.0
            val py = y - h / 2.0
            val sx = cos(t) * px - sin(t) * py + w / 2.0 - mx
            val sy = sin(t) * px + cos(t) * py + h / 2.0 - my
            val c = if (object_ != null && x in object_..object_ + 120 && y in 400..700) Rgb(150.0, 60.0, 50.0) else scene(sx, sy)
            val n = (fine[y * w + x] + smear[y * w + x]).toDouble()
            val j = y / 2 * cw + x / 2
            val b = cb[j] + cb2[min(y / 8, h / 8 - 1) * (w / 8) + x / 8]
            pack(c.r + n + cr[j], c.g + n - 0.5 * cr[j] - 0.2 * b, c.b + n + b)
        }
    }

    private fun min(a: Int, b: Int) = if (a < b) a else b

    private val look = plain(tone = 1f, sharpen = 0.35f, denoise = true)
    private val v45 = plain(tone = 1f, sharpen = 0.35f, denoise = false)
    private val burst = listOf(Triple(7.0, -4.0, 0.15), Triple(-11.0, 6.0, -0.3), Triple(4.0, 13.0, 0.4))

    private fun error(a: IntArray, b: IntArray, xs: IntRange = 10 until w - 10, ys: IntRange = 10 until h - 10): Double {
        var sum = 0.0
        var n = 0
        for (y in ys) for (x in xs) for (s in intArrayOf(16, 8, 0)) {
            val d = ((a[y * w + x] shr s) and 0xFF) - ((b[y * w + x] shr s) and 0xFF)
            sum += d * d
            n++
        }
        return sqrt(sum / n)
    }

    /** How much of the true mortar lines and leaf edges is left, 1 is all of it. */
    private fun detail(a: IntArray, truth: IntArray): Double {
        var got = 0.0
        var all = 0.0
        for (y in 10 until h - 10) for (x in 10 until w - 10) {
            val t = ((truth[y * w + x + 2] shr 8) and 0xFF) - ((truth[y * w + x - 2] shr 8) and 0xFF)
            if (abs(t) < 12) continue
            got += (((a[y * w + x + 2] shr 8) and 0xFF) - ((a[y * w + x - 2] shr 8) and 0xFF)) * Integer.signum(t)
            all += abs(t)
        }
        return got / all
    }

    private fun dump(name: String, px: IntArray) {
        val dir = System.getenv("CAMELLIA_DUMP") ?: return
        File(dir, "$name.ppm").outputStream().buffered().use { o ->
            o.write("P6 $w $h 255\n".toByteArray())
            for (p in px) for (s in intArrayOf(16, 8, 0)) o.write((p shr s) and 0xFF)
        }
    }

    @Test
    fun dimWallComesOutCleanWithItsDetail() {
        val truth = run(clean(), look = v45)
        val base = shot(1)
        val frames = burst.mapIndexed { i, (x, y, d) -> PhotoMath.match(base, shot(i + 2L, x, y, d))!! }
        assertTrue(frames.all { it.same })
        val before = run(base, look = v45)
        val one = run(base, look = look)
        val start = System.nanoTime()
        val four = run(base, frames, look, threads = 4)
        val ms = (System.nanoTime() - start) / 1_000_000
        val noise = Denoise.measure(base, frames[0])
        dump("truth", truth); dump("v45", before); dump("one", one); dump("four", four)
        val e = listOf(before, one, four).map { error(it, truth) }
        val d = listOf(before, one, four).map { detail(it, truth) }
        println("LOWLIGHT error v45 %.2f, one frame %.2f, four %.2f. detail %.2f %.2f %.2f. %d ms".format(e[0], e[1], e[2], d[0], d[1], d[2], ms))
        println("LOWLIGHT luma ${noise.luma.map { it.bins.map { v -> "%.1f".format(v) } }} chroma ${noise.chroma.map { it.bins.map { v -> "%.1f".format(v) } }} pixel ${noise.pixel.typical} patch ${noise.patch.typical}")
        assertTrue("one frame ${e[0]} to ${e[1]}", e[1] < e[0] * 0.55)
        assertTrue("four frames ${e[0]} to ${e[2]}", e[2] < e[0] * 0.42)
        assertTrue("detail one ${d[1]}", d[1] > 0.82)
        assertTrue("detail four ${d[2]}", d[2] > 0.87)
    }

    /** A hand turns as well as moves. Without local correction the corners would stay noisy. */
    @Test
    fun cornersAreAsCleanAsTheCentre() {
        val truth = run(clean(), look = v45)
        val base = shot(1)
        val frames = burst.mapIndexed { i, (x, y, d) -> PhotoMath.match(base, shot(i + 2L, x, y, d))!! }
        val out = run(base, frames, look, threads = 4)
        val centre = error(out, truth, 650..950, 450..750)
        for ((xs, ys) in listOf(20..250 to 20..200, 1350..1580 to 20..200, 20..250 to 1000..1180, 1350..1580 to 1000..1180)) {
            val corner = error(out, truth, xs, ys)
            println("LOWLIGHT corner %.2f centre %.2f".format(corner, centre))
            assertTrue("corner $corner, centre $centre", corner < centre * 1.5 + 0.5)
        }
    }

    @Test
    fun somethingThatMovedLeavesNoGhost() {
        val base = shot(1)
        val frames = listOf(500, 560, 620).mapIndexed { i, at -> PhotoMath.match(base, shot(i + 2L, 3.0, 2.0, 0.1, at))!! }
        val out = run(base, frames, look, threads = 4)
        dump("ghost", out)
        val truth = run(clean(), look = v45)
        val e = error(out, truth, 480..760, 380..720)
        println("LOWLIGHT ghost area %.2f".format(e))
        assertTrue("ghost area $e", e < error(run(base, look = look), truth, 480..760, 380..720) * 1.25)
    }

    /** No flat patch may come out with a colour that no frame has: merging must never invent one. */
    @Test
    fun mergingNeverInventsAColour() {
        val base = shot(1)
        val inputs = listOf(base) + burst.mapIndexed { i, (x, y, d) -> shot(i + 2L, x, y, d, 700) }
        val frames = inputs.drop(1).map { PhotoMath.match(base, it)!! }
        val out = run(base, frames, plain(denoise = true), threads = 4)
        fun mean(px: IntArray, x: Int, y: Int, s: Int): Double {
            var sum = 0
            for (yy in y until y + 24) for (xx in x until x + 24) sum += (px[yy * w + xx] shr s) and 0xFF
            return sum / 576.0
        }
        for (y in 24 until h - 48 step 24) for (x in 24 until w - 48 step 24) for (s in intArrayOf(16, 8, 0)) {
            val near = inputs.flatMap { f ->
                listOf(-24, 0, 24).flatMap { oy -> listOf(-24, 0, 24).map { ox -> mean((f as ArrayRows).pixels, x + ox, y + oy, s) } }
            }
            val v = mean(out, x, y, s)
            assertTrue("$x,$y: $v", v > near.min() - 6 && v < near.max() + 6)
        }
    }

    /** A clean daylight photo must not be smoothed: what is not noise stays. */
    @Test
    fun cleanPhotoStaysAsItIs() {
        val src = clean()
        val e = error(run(src, look = plain(denoise = true), iso = 50), src.pixels)
        println("LOWLIGHT clean photo changed by %.2f".format(e))
        assertTrue("changed by $e", e < 1.5)
    }

    /** Not a limit on a phone, but a slow-down by accident should show here. */
    @Test
    fun twelveMegapixelsDevelopInReasonableTime() {
        val r = Random(5)
        fun big(shift: Int) = ArrayRows(4000, 3000, IntArray(12_000_000) { i ->
            val x = i % 4000 - shift
            val y = i / 4000
            grey(90.0 + 30 * hash(x / 24, y / 24) + r.nextInt(13) - 6)
        })
        val base = big(0)
        val frame = big(6)
        val match = PhotoMath.match(base, frame)!!
        // Three frames of the same size cost the same as one read three times.
        val times = (1..2).map {
            val start = System.nanoTime()
            PhotoMath.develop(base, listOf(match, match, match), look, { _, _, _, _, _ -> }, 4, Denoise.measure(base, match))
            (System.nanoTime() - start) / 1_000_000
        }
        println("LOWLIGHT develop 12MP with 4 frames: $times ms")
        assertTrue("$times", times.min() < 30_000)
    }
}
