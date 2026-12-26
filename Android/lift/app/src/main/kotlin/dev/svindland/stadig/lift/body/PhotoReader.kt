package dev.svindland.stadig.lift.body

import android.content.ContentResolver
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.ColorSpace
import android.graphics.ImageDecoder
import android.graphics.Rect
import android.net.Uri
import android.os.Build
import android.util.Log
import android.util.LruCache
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.unit.IntSize
import dev.svindland.stadig.lift.shared.PhotoSize
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withContext
import java.io.ByteArrayOutputStream
import java.io.IOException
import java.nio.ByteBuffer
import kotlin.math.ceil

private const val TAG = "PhotoReader"

/**
 * Makes a picture that was picked into what's kept of it: a JPEG, upright, of the [size] Swift gives. Only its pixels go in. Where and when
 * it was taken and with what stay behind, and so does the second picture an HDR one carries, which would be written out with it. It's in
 * memory from beginning to end: no file is made of it.
 */
internal class PhotoReader(
    private val resolver: ContentResolver,
    private val size: suspend (width: Int, height: Int) -> BridgeResult<PhotoSize>,
) {
    /**
     * Null for what can't be read, or that the phone has no memory left for. The picker gives the app this one picture, and it may have
     * to come from the cloud first.
     */
    suspend fun read(picked: Uri): ByteArray? =
        withContext(Dispatchers.IO) {
            try {
                var quality = 0
                val picture =
                    ImageDecoder.decodeBitmap(ImageDecoder.createSource(resolver, picked)) { decoder, info, _ ->
                        // Its size is known here, before a pixel is read. The width is the one it has upright.
                        val kept = runBlocking { size(info.size.width, info.size.height) }
                        if (kept !is BridgeResult.Ok) throw IOException("No size to keep it at")
                        quality = kept.value.quality
                        decoder.setTargetSize(kept.value.width, kept.value.height)
                        decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
                        // Any screen shows this one right, a phone's or the iPhone's that reads a backup of it.
                        decoder.setTargetColorSpace(ColorSpace.get(ColorSpace.Named.SRGB))
                    }
                jpeg(picture, quality)
            } catch (e: Exception) {
                ensureActive()
                unread(e)
            } catch (e: OutOfMemoryError) {
                unread(e)
            }
        }

    /** A picture's address, which the message can have, isn't for a log. */
    private fun unread(why: Throwable): ByteArray? {
        Log.w(TAG, "A picked photo couldn't be read: ${why.javaClass.simpleName}")
        return null
    }

    /** [read]'s last step, by itself for its test: a picture of ten bits to a colour comes in a HEIF, which a test can't make. */
    fun jpeg(
        picture: Bitmap,
        quality: Int,
    ): ByteArray {
        val isPlain = picture.config == Bitmap.Config.ARGB_8888 && !picture.hasAlpha()
        val plain = if (isPlain) picture else onWhite(picture)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) plain.gainmap = null
        val out = ByteArrayOutputStream()
        if (!plain.compress(Bitmap.CompressFormat.JPEG, quality, out)) throw IOException("No JPEG came of it")
        return out.toByteArray()
    }

    /** As a JPEG can have it: eight bits to a colour, and white where it's seen through, as on iOS. Left alone, that would be black. */
    private fun onWhite(picture: Bitmap): Bitmap {
        val plain = Bitmap.createBitmap(picture.width, picture.height, Bitmap.Config.ARGB_8888, false)
        Canvas(plain).apply {
            drawColor(Color.WHITE)
            drawBitmap(picture, null, Rect(0, 0, picture.width, picture.height), null)
        }
        return plain
    }
}

/**
 * The pictures of the photos on the page, by the photo's id and the size it's shown at. [read] gives a photo's JPEG, and one of those is
 * half a megabyte: it's let go of as soon as it's drawn, and the last few drawn are kept, for a photo that's scrolled away and back.
 */
internal class Pictures(
    private val read: suspend (id: String) -> ByteArray?,
) {
    private val drawn =
        object : LruCache<Pair<String, IntSize>, ImageBitmap>(KEPT_BYTES) {
            override fun sizeOf(
                key: Pair<String, IntSize>,
                value: ImageBitmap,
            ): Int = value.width * value.height * BYTES_A_PIXEL
        }

    fun drawn(
        id: String,
        size: IntSize,
    ): ImageBitmap? = drawn.get(id to size)

    /** Null when it can't be read, is gone, or the phone has no memory left for it. */
    suspend fun draw(
        id: String,
        size: IntSize,
    ): ImageBitmap? =
        try {
            read(id)?.let { jpeg ->
                withContext(Dispatchers.Default) { covering(size, jpeg) }.also { drawn.put(id to size, it) }
            }
        } catch (e: IOException) {
            undrawn(id, e)
        } catch (e: OutOfMemoryError) {
            undrawn(id, e)
        }

    private fun undrawn(
        id: String,
        why: Throwable,
    ): ImageBitmap? {
        Log.w(TAG, "Photo $id can't be drawn: ${why.javaClass.simpleName}")
        return null
    }

    /** [jpeg] at about the size it takes to cover [size], and no larger than it is. */
    private fun covering(
        size: IntSize,
        jpeg: ByteArray,
    ): ImageBitmap =
        ImageDecoder
            .decodeBitmap(ImageDecoder.createSource(ByteBuffer.wrap(jpeg))) { decoder, info, _ ->
                val (width, height) = info.size.width.toDouble() to info.size.height.toDouble()
                val scale = maxOf(size.width / width, size.height / height)
                if (scale < 1) {
                    decoder.setTargetSize(ceil(width * scale).toInt(), ceil(height * scale).toInt())
                }
            }.asImageBitmap()

    private companion object {
        /** Some fifteen of the large ones, or sixty of the strip's. */
        const val KEPT_BYTES = 24 * 1024 * 1024
        const val BYTES_A_PIXEL = 4
    }
}
