package dev.svindland.stadig.macro

import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.imeAnimationTarget
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.clearAndSetSemantics
import dev.svindland.stadig.design.RootPage
import dev.svindland.stadig.design.RootProblem

/** How low the app's window can be with a composer at its page's foot, in pixels. The composer says so, and the root goes by it. */
@Stable
internal class RoomForTheField {
    /** As high as the whole field is, with the status bar it's to be clear of. 0 until there's one: setup has none. */
    var field by mutableIntStateOf(0)

    var window by mutableIntStateOf(0)
}

internal val LocalRoomForTheField = compositionLocalOf { RoomForTheField() }

/**
 * What failed, to be said now. Where the keyboard leaves no [room] for its bar under a whole field, as on a phone on its side, it waits
 * until the keyboard has gone: the field is what the person is using, what couldn't be saved is still in it, and the model keeps the
 * failure meanwhile.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun RootProblem?.whereThereIsRoom(room: RoomForTheField): RootProblem? {
    val ime = WindowInsets.ime
    val headed = WindowInsets.imeAnimationTarget
    val density = LocalDensity.current
    val isUp by remember(ime, density) { derivedStateOf { ime.getBottom(density) > 0 } }
    var waits by remember(isUp) { mutableStateOf(false) }
    if (this == null) return null
    // Known before the bar is seen, which would have the field jump otherwise, and be read out. Of a failure that takes another's place
    // it's known a frame later, and the one before has to do till then: with no bar for that frame, the field would drop and jump back.
    var bar by remember { mutableIntStateOf(0) }
    Unseen { RootPage(this, undo = null) { height -> SideEffect { bar = height } } }
    if (!isUp) return this
    val fits by remember(room, headed, density) {
        derivedStateOf { room.window - headed.getBottom(density) - bar >= room.field }
    }
    if (bar == 0) return null
    if (!fits) SideEffect { waits = true }
    return takeIf { fits && !waits }
}

/** Laid out for its size alone: it isn't drawn, read or touched. */
@Composable
private fun Unseen(content: @Composable () -> Unit) =
    Layout(content, Modifier.clearAndSetSemantics {}) { measurables, constraints ->
        for (measurable in measurables) {
            val _ = measurable.measure(constraints)
        }
        layout(0, 0) {}
    }
