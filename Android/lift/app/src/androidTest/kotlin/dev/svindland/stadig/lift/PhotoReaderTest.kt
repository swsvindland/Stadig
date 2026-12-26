package dev.svindland.stadig.lift

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Gainmap
import android.graphics.Paint
import android.media.ExifInterface
import android.net.Uri
import android.os.Build
import androidx.compose.ui.unit.IntSize
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.lift.body.PhotoReader
import dev.svindland.stadig.lift.body.Pictures
import dev.svindland.stadig.lift.shared.RealLiftAppBridge
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test
import java.io.ByteArrayInputStream
import java.io.File

/** What's kept of a picture that was picked, by the phone's own decoder and the sizes Swift gives. */
class PhotoReaderTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val made = mutableListOf<File>()
    private val reader = PhotoReader(context.contentResolver, RealLiftAppBridge("", "", inMemory = true)::photoSize)

    @After
    fun cleanUp() = made.forEach { it.delete() }

    private fun file(name: String) = File(context.cacheDir, name).also { made += it }

    /** The left half red and the right half blue, as a JPEG. */
    private fun picture(
        width: Int,
        height: Int,
        change: (Bitmap) -> Unit = {},
    ): File {
        val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        canvas.drawColor(Color.RED)
        canvas.drawRect(width / 2f, 0f, width.toFloat(), height.toFloat(), Paint().apply { color = Color.BLUE })
        change(bitmap)
        val file = file("picked-$width-$height.jpg")
        file.outputStream().use { bitmap.compress(Bitmap.CompressFormat.JPEG, 90, it) }
        return file
    }

    private fun read(file: File): ByteArray? = runBlocking { reader.read(Uri.fromFile(file)) }

    private fun ByteArray?.drawn(): Bitmap = checkNotNull(BitmapFactory.decodeByteArray(checkNotNull(this), 0, size))

    private fun Bitmap.isRed(
        x: Int,
        y: Int,
    ) = getPixel(x, y).let { Color.red(it) > 180 && Color.blue(it) < 80 }

    @Test
    fun aLargeOneIsKeptSmaller() {
        val kept = read(picture(4000, 3000)).drawn()
        assertEquals(1400 to 1050, kept.width to kept.height)
        assertTrue("The left half is the left half", kept.isRed(100, 500))
        assertFalse(kept.isRed(1300, 500))
    }

    @Test
    fun aSmallOneIsntEnlarged() {
        val kept = read(picture(600, 800)).drawn()
        assertEquals(600 to 800, kept.width to kept.height)
    }

    /** A phone held upright writes its picture on its side, with a note to turn it. The note isn't kept, so the pixels are turned. */
    @Test
    fun oneOnItsSideIsKeptUpright() {
        val file = picture(4000, 3000)
        ExifInterface(file.path).apply {
            setAttribute(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_ROTATE_90.toString())
            saveAttributes()
        }
        val jpeg = read(file)
        val kept = jpeg.drawn()
        assertEquals(1050 to 1400, kept.width to kept.height)
        assertTrue("Its left half is at the top", kept.isRed(500, 100))
        assertFalse(kept.isRed(500, 1300))
        assertEquals("There's no note", 0, checkNotNull(jpeg).notes().getAttributeInt(ExifInterface.TAG_ORIENTATION, 0))
    }

    private fun ByteArray.notes() = ExifInterface(ByteArrayInputStream(this))

    @Test
    fun whereAndWhenAndWithWhatArentKept() {
        val told =
            mapOf(
                ExifInterface.TAG_GPS_LATITUDE to "59/1,54/1,0/1",
                ExifInterface.TAG_GPS_LATITUDE_REF to "N",
                ExifInterface.TAG_GPS_LONGITUDE to "10/1,45/1,0/1",
                ExifInterface.TAG_GPS_LONGITUDE_REF to "E",
                ExifInterface.TAG_DATETIME to "2026:12:16 12:00:00",
                ExifInterface.TAG_DATETIME_ORIGINAL to "2026:12:16 12:00:00",
                ExifInterface.TAG_MAKE to "A maker",
                ExifInterface.TAG_MODEL to "A phone",
                ExifInterface.TAG_USER_COMMENT to "A note",
            )
        val file = picture(1200, 1600)
        ExifInterface(file.path).apply {
            told.forEach(::setAttribute)
            saveAttributes()
        }
        assertEquals(
            "It was in what was picked",
            "A maker",
            ExifInterface(file.path).getAttribute(ExifInterface.TAG_MAKE),
        )
        val jpeg = checkNotNull(read(file))
        for (tag in told.keys) assertNull(tag, jpeg.notes().getAttribute(tag))
        assertFalse("Nor any of it in another form", "A maker" in String(jpeg, Charsets.ISO_8859_1))
    }

    /** An HDR picture is two in one file, and the second would be written out with the first. */
    @Test
    fun anHdrOneIsKeptAsOnePicture() {
        assumeTrue("Android has them from 14", Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE)
        val file =
            picture(1200, 1600) {
                it.gainmap =
                    Gainmap(Bitmap.createBitmap(300, 400, Bitmap.Config.ARGB_8888).apply { eraseColor(Color.GRAY) })
            }
        assertTrue("It's one", BitmapFactory.decodeFile(file.path).hasGainmap())
        val jpeg = checkNotNull(read(file))
        assertFalse(jpeg.drawn().hasGainmap())
        assertFalse("hdrgm" in String(jpeg, Charsets.ISO_8859_1))
    }

    private fun png(
        name: String,
        bitmap: Bitmap,
    ) = file(name).apply { outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) } }

    /** Someone cut out of their background, say. A JPEG can't be seen through, and iOS has white there. */
    @Test
    fun whatsSeenThroughIsWhite() {
        val bitmap = Bitmap.createBitmap(600, 800, Bitmap.Config.ARGB_8888)
        val half = Paint().apply { color = Color.argb(128, 255, 0, 0) }
        Canvas(bitmap).drawRect(300f, 0f, 600f, 800f, half)
        val kept = read(png("seen-through.png", bitmap)).drawn()
        for ((x, expected) in listOf(100 to Color.WHITE, 500 to Color.rgb(255, 127, 127))) {
            val there = kept.getPixel(x, 400)
            for (part in listOf<(Int) -> Int>(Color::red, Color::green, Color::blue)) {
                val (wanted, got) = part(expected).toFloat() to part(there).toFloat()
                assertEquals("At $x: ${Integer.toHexString(there)}", wanted, got, 8f)
            }
        }
    }

    /** Sixteen bits to a colour, where a JPEG has eight. */
    @Test
    fun aDeepOneIsKeptAsAnyOther() {
        val bitmap = Bitmap.createBitmap(600, 800, Bitmap.Config.RGBA_F16, false)
        Canvas(bitmap).apply {
            drawColor(Color.RED)
            drawRect(300f, 0f, 600f, 800f, Paint().apply { color = Color.BLUE })
        }
        val file = png("deep.png", bitmap)
        assertEquals("It's one", 16, file.readBytes()[24].toInt())
        val kept = read(file).drawn()
        assertEquals(600 to 800, kept.width to kept.height)
        assertTrue(kept.isRed(100, 400))
        assertEquals("Blue", 0f, Color.red(kept.getPixel(500, 400)).toFloat(), 20f)
        assertEquals("Blue", 255f, Color.blue(kept.getPixel(500, 400)).toFloat(), 20f)
    }

    /** What a phone's camera can take in HDR, as Android hands it over from 13 on. */
    @Test
    fun aTenBitOneIsKeptAsAnyOther() {
        assumeTrue("Android has them from 13", Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU)
        val bitmap = Bitmap.createBitmap(60, 80, Bitmap.Config.RGBA_1010102, false).apply { eraseColor(Color.RED) }
        assertTrue(reader.jpeg(bitmap, quality = 70).drawn().isRed(30, 40))
    }

    /** A picture the phone has no room for is one that can't be read, and a photo there's no room to draw stays grey. */
    @Test
    fun withNoMemoryLeftTheAppGoesOn() {
        val full = PhotoReader(context.contentResolver) { _, _ -> throw OutOfMemoryError("Full") }
        assertNull(runBlocking { full.read(Uri.fromFile(picture(1200, 1600))) })
        assertNull(runBlocking { Pictures { throw OutOfMemoryError("Full") }.draw("a", IntSize(90, 120)) })
    }

    @Test
    fun whatIsntAPictureIsRefused() {
        assertNull(read(file("notes.jpg").apply { writeText("Not a picture") }))
        assertNull("One that has gone", read(File(context.cacheDir, "gone.jpg")))
    }
}
