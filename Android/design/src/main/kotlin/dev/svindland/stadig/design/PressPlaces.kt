package dev.svindland.stadig.design

import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned

/**
 * Where each thing that can be pressed stands ([standsHere]) in a part of a page that moves by itself, and where it stood before. What has
 * come up under a finger takes no tap that was for something else ([ignoringSecondTap]). A tap on what stood there already counts, and so
 * does one where there was nothing to press.
 */
@Stable
class PressPlaces {
    private val now = mutableMapOf<Any, Rect>()
    private var before = emptyMap<Any, Rect>()
    private var count = 0

    /** How many times it has moved, a hold's step. */
    val moves = mutableIntStateOf(0)

    /** It moves. Said before anything is placed anew, or it's too late to know. Until it [rests], one more move is part of the first. */
    fun move() {
        if (before.isEmpty()) before = now.toMap()
        moves.intValue = ++count
    }

    /** No second tap can be on its way any longer. */
    fun rest() {
        before = emptyMap()
    }

    internal fun put(
        what: Any,
        where: Rect?,
    ) {
        if (where == null) now -= what else now[what] = where
    }

    /** Whether what's at [point] stood there before too, or nothing did. */
    internal fun stoodAt(point: Offset): Boolean {
        val was = before.entries.firstOrNull { (_, place) -> point in place } ?: return true
        return now[was.key]?.contains(point) == true
    }
}

/** Those of the part of the page this is in, where it has any. */
val LocalPressPlaces = staticCompositionLocalOf<PressPlaces?> { null }

/** On what can be pressed: [LocalPressPlaces] know where it stands. */
@Composable
fun Modifier.standsHere(): Modifier {
    val places = LocalPressPlaces.current ?: return this
    val what = remember { Any() }
    DisposableEffect(places) { onDispose { places.put(what, null) } }
    return onGloballyPositioned { places.put(what, it.boundsInRoot()) }
}
