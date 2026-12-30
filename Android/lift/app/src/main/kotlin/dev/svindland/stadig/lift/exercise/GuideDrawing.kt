package dev.svindland.stadig.lift.exercise

import android.content.res.AssetManager
import android.util.Log
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.vector.PathParser
import androidx.compose.ui.platform.LocalContext
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.resolve
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.DataInputStream
import java.io.IOException
import java.io.InputStream
import java.util.concurrent.ConcurrentHashMap

/**
 * One of a drill's line drawings, in the text's colour, so that light and night each get a legible one. It's as wide and as tall as
 * [modifier] lets it be in its own shape: the drawings run from tall (a wall slide) to wide (cat-cow). The words beside it say the same,
 * so a screen reader hears nothing of it.
 *
 * It takes its room at once and is drawn a moment later, once its path is read.
 */
@Composable
fun GuideDrawing(
    name: String,
    modifier: Modifier = Modifier,
) {
    val assets = LocalContext.current.assets
    val drawing = remember(name) { GuideDrawings.size(name, assets) } ?: return
    var path by remember(name) { mutableStateOf(GuideDrawings.readPath(name)) }
    LaunchedEffect(name) { if (path == null) path = GuideDrawings.path(name, assets) }
    val ink = Ink.text.resolve()
    Canvas(modifier.aspectRatio(drawing.width / drawing.height)) {
        path?.let { scale(size.width / drawing.width, pivot = Offset.Zero) { drawPath(it, ink) } }
    }
}

/**
 * The drawings iOS ships, which the build copies into the app's assets (`copy…Guides` in build.gradle.kts). Each is an SVG with one
 * `viewBox` and one filled `path`, and that is all that's read here: `GuideDrawingTest` fails on a file with anything else in it. They
 * can't be the platform's vector drawables, whose paths are strings of at most 32,767 bytes.
 *
 * What's read is kept for as long as the app lives: there are twelve.
 */
internal object GuideDrawings {
    private val sizes = ConcurrentHashMap<String, Size>()
    private val paths = ConcurrentHashMap<String, Path>()

    /** How large it's drawn, from the head of its file: little enough to read as the page is laid out, so nothing moves once it's there. */
    fun size(
        name: String,
        assets: AssetManager,
    ): Size? =
        sizes[name]
            ?: read(name, assets) { stream ->
                val head = ByteArray(HEAD_BYTES)
                DataInputStream(stream).readFully(head)
                guideSize(head.decodeToString())
            }?.also { sizes[name] = it }

    /** Its path, if it has been read. */
    fun readPath(name: String): Path? = paths[name]

    /** Its path. Up to 48 KB of numbers, so they're read off the main thread. */
    suspend fun path(
        name: String,
        assets: AssetManager,
    ): Path? =
        paths[name]
            ?: withContext(Dispatchers.Default) {
                read(name, assets) { stream ->
                    guidePath(stream.readBytes().decodeToString())?.let { PathParser().parsePathString(it).toPath() }
                }?.also { paths[name] = it }
            }

    private fun <Part : Any> read(
        name: String,
        assets: AssetManager,
        part: (InputStream) -> Part?,
    ): Part? =
        try {
            assets.open("$GUIDES/$name.svg").use(part)
        } catch (missing: IOException) {
            unread(missing)
        } catch (unreadable: IllegalArgumentException) {
            unread(unreadable)
        }

    /** Every step's drawing is in the app and can be read (iOS's ExerciseDrawingTests and GuideDrawingTest). Its words are there without it. */
    private fun unread(why: Exception): Nothing? {
        // Not which: its file has the exercise's name.
        Log.e("GuideDrawings", "A step's drawing can't be read: ${why.javaClass.simpleName}")
        return null
    }

    /** The folder in the assets, which the Gradle task names too. */
    private const val GUIDES = "guides"

    /** The `viewBox` is within the first hundred. */
    private const val HEAD_BYTES = 256
}

private val VIEW_BOX = Regex("""viewBox="0 0 ([0-9.]+) ([0-9.]+)"""")

/** The size an SVG that starts with [head] is drawn in; null for one that doesn't say, or that starts anywhere but at 0. */
internal fun guideSize(head: String): Size? {
    val (width, height) = VIEW_BOX.find(head)?.destructured ?: return null
    return Size(width.toFloatOrNull() ?: return null, height.toFloatOrNull() ?: return null)
}

/** The `d` of the one path in [svg]. */
internal fun guidePath(svg: String): String? =
    svg.substringAfter("<path d=\"", "").substringBefore('"', "").ifEmpty { null }
