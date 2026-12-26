package dev.svindland.stadig.lift.body

import android.content.ContentResolver
import android.graphics.Bitmap
import android.graphics.ColorSpace
import android.graphics.ImageDecoder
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
    /** Null for what can't be read. The picker gives the app this one picture, and it may have to come from the cloud first. */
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
                // A picture's address, which the message can have, isn't for a log.
                Log.w(TAG, "A picked photo couldn't be read: ${e.javaClass.simpleName}")
                null
            }
        }

    private fun jpeg(
        picture: Bitmap,
        quality: Int,
    ): ByteArray {
        val plain =
            if (picture.config == Bitmap.Config.ARGB_8888) picture else picture.copy(Bitmap.Config.ARGB_8888, false)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) plain.gainmap = null
        val out = ByteArrayOutputStream()
        if (!plain.compress(Bitmap.CompressFormat.JPEG, quality, out)) throw IOException("No JPEG came of it")
        return out.toByteArray()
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

    /** Null when it can't be read, or is gone. */
    suspend fun draw(
        id: String,
        size: IntSize,
    ): ImageBitmap? {
        val jpeg = read(id) ?: return null
        val picture = withContext(Dispatchers.Default) { covering(size, jpeg, id) } ?: return null
        drawn.put(id to size, picture)
        return picture
    }

    /** [jpeg] at about the size it takes to cover [size], and no larger than it is. */
    private fun covering(
        size: IntSize,
        jpeg: ByteArray,
        id: String,
    ): ImageBitmap? =
        try {
            ImageDecoder
                .decodeBitmap(ImageDecoder.createSource(ByteBuffer.wrap(jpeg))) { decoder, info, _ ->
                    val (width, height) = info.size.width.toDouble() to info.size.height.toDouble()
                    val scale = maxOf(size.width / width, size.height / height)
                    if (scale < 1) {
                        decoder.setTargetSize(ceil(width * scale).toInt(), ceil(height * scale).toInt())
                    }
                }.asImageBitmap()
        } catch (e: IOException) {
            Log.w(TAG, "Photo $id can't be drawn: ${e.javaClass.simpleName}")
            null
        }

    private companion object {
        /** Some fifteen of the large ones, or sixty of the strip's. */
        const val KEPT_BYTES = 24 * 1024 * 1024
        const val BYTES_A_PIXEL = 4
    }
}
