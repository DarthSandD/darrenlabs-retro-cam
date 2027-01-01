package com.darrenlabs.retrocam

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.media.ExifInterface
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * The Android half of the engine, on real Android graphics code.
 * ImageDecoder does not run off a phone, so these tests cover the
 * BitmapFactory and EXIF path. The ImageDecoder path needs a phone.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], application = android.app.Application::class)
class PhotoEngineTest {
    @get:Rule
    val dir = TemporaryFolder()

    private val look = Look(FloatArray(20).also { for (i in 0..3) it[i * 6] = 1f }, 0f, 0f, 1, false, 1f, 0f, 0f, false)

    /**
     * What a phone sensor writes for an upright portrait shot: pixels
     * lying on their side, plus an EXIF tag that says so. Shown
     * upright, the top is red and the bottom is blue.
     */
    private fun sidewaysJpeg(name: String): File {
        val b = Bitmap.createBitmap(400, 300, Bitmap.Config.ARGB_8888)
        for (y in 0 until 300) for (x in 0 until 400) {
            b.setPixel(x, y, if (x < 200) Color.rgb(200, 30, 30) else Color.rgb(30, 30, 200))
        }
        val f = dir.newFile(name)
        f.outputStream().use { b.compress(Bitmap.CompressFormat.JPEG, 95, it) }
        ExifInterface(f.path).apply {
            setAttribute(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_ROTATE_90.toString())
            saveAttributes()
        }
        return f
    }

    private fun develop(aspect: Double? = null, turns: Int = 0, frame: String = "none", maxDim: Int = 4000): Bitmap {
        val out = File(dir.root, "out.jpg")
        PhotoEngine.develop(
            PhotoEngine.Request(
                listOf(sidewaysJpeg("in${System.nanoTime()}.jpg").path), out.path, aspect, turns, maxDim, look, frame,
            ),
        )
        return BitmapFactory.decodeFile(out.path)
    }

    private fun isRed(p: Int) = Color.red(p) > 150 && Color.blue(p) < 90
    private fun isBlue(p: Int) = Color.blue(p) > 150 && Color.red(p) < 90

    @Test
    fun rotationTagIsApplied() {
        val out = develop()
        assertEquals(300, out.width)
        assertEquals(400, out.height)
        assertTrue(isRed(out.getPixel(150, 40)))
        assertTrue(isBlue(out.getPixel(150, 360)))
    }

    @Test
    fun cropHappensInTheUprightViewfinder() {
        val out = develop(aspect = 0.5625)
        assertEquals(225, out.width)
        assertEquals(400, out.height)
    }

    /** Phone turned clockwise: the top of the scene is on the left of the portrait image. */
    @Test
    fun turnedPhoneGivesALandscapePhoto() {
        val out = develop(turns = 1)
        assertEquals(400, out.width)
        assertEquals(300, out.height)
        // A clockwise turn moves the top edge to the right.
        assertTrue(isRed(out.getPixel(360, 150)))
        assertTrue(isBlue(out.getPixel(40, 150)))
    }

    @Test
    fun largePhotosAreBounded() {
        val out = develop(maxDim = 200)
        assertEquals(200, out.height)
        assertEquals(150, out.width)
        assertEquals(1, PhotoEngine.sampleSize(4000, 4000))
        assertEquals(2, PhotoEngine.sampleSize(8160, 4000))
        assertEquals(4, PhotoEngine.sampleSize(16320, 4000))
    }

    @Test
    fun everyFrameKindRenders() {
        val sizes = mapOf(
            "instant" to (336 to 454), "squareInstant" to (336 to 354), "slide" to (318 to 418),
            "half" to (300 to 400), "threeD" to (608 to 400), "golf" to (306 to 406), "sprocket" to (300 to 196),
        )
        for ((name, size) in sizes) {
            val out = develop(frame = name)
            assertEquals(name, size, out.width to out.height)
        }
        // A white instant border is really white.
        val p = develop(frame = "instant").getPixel(5, 5)
        assertTrue(Color.red(p) >= 254 && Color.green(p) >= 254 && Color.blue(p) >= 254)
    }

    @Test
    fun brokenExtraFrameDoesNotCostThePhoto() {
        val base = sidewaysJpeg("base.jpg")
        val broken = dir.newFile("broken.jpg").apply { writeText("not a photo") }
        val out = File(dir.root, "merged.jpg")
        val used = PhotoEngine.develop(
            PhotoEngine.Request(listOf(base.path, broken.path), out.path, null, 0, 4000, look, "none"),
        )
        assertEquals(1, used)
        assertEquals(300, BitmapFactory.decodeFile(out.path).width)
        assertTrue(ExifInterface(out.path).getAttribute(ExifInterface.TAG_DATETIME_ORIGINAL) != null)
    }

    /** The saved file says how it was made, so a bad photo can be explained later. */
    @Test
    fun savedPhotoKeepsIsoAndSaysHowManyFramesWereUsed() {
        val frames = listOf("a.jpg", "b.jpg", "c.jpg").map { sidewaysJpeg(it).path }
        ExifInterface(frames[0]).apply {
            @Suppress("DEPRECATION")
            setAttribute(ExifInterface.TAG_ISO_SPEED_RATINGS, "800")
            setAttribute(ExifInterface.TAG_GPS_LATITUDE, "1/1,0/1,0/1")
            saveAttributes()
        }
        assertEquals(800, PhotoEngine.scene(frames[0]).iso)
        val out = File(dir.root, "burst.jpg")
        assertEquals(3, PhotoEngine.develop(PhotoEngine.Request(frames, out.path, null, 0, 4000, look, "none", version = "1")))
        val exif = ExifInterface(out.path)
        assertTrue(exif.getAttribute(ExifInterface.TAG_SOFTWARE)!!.startsWith("Camellia 1, 3 of 3 frames averaged"))
        assertEquals(null, exif.getAttribute(ExifInterface.TAG_GPS_LATITUDE))
        // Short of memory: fewer frames, still a photo.
        assertEquals(2, PhotoEngine.develop(PhotoEngine.Request(frames, out.path, null, 0, 4000, look, "none", room = { 2 })))
    }
}
