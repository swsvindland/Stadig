package dev.svindland.stadig.design

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.State
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.findRootCoordinates
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.platform.WindowInfo
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import kotlin.math.roundToInt

/** One press of a button of a message's own, the [row] that was about ([UndoMessage.row]), and without one where it was called [from]. */
internal class UndoPress(
    val row: String?,
    val from: String?,
)

/** The places an app's snackbar can stand in, for [RootPage]'s [message], and the one that has it. */
internal class UndoPlaces(
    val message: State<UndoMessage?>,
) {
    private class Standing(
        val window: WindowInfo,
        val isInFront: Boolean,
        val shows: Boolean,
    )

    /** Whether each is in the window in front, the newest last: one inside another comes after it, and a sheet's after its page's. */
    private val places = linkedMapOf<Any, Standing>()

    var at by mutableStateOf<Any?>(null)
        private set

    /** The one in front that has it wait, if none there shows it. */
    var waitsAt by mutableStateOf<Any?>(null)
        private set

    /** What the newest message that has been up or been said is about. */
    var told: Any? = null

    /** What the message that's up covers of the foot of the place it's in, in pixels: 0 without one. */
    var covered by mutableIntStateOf(0)

    /** Whether the one that's up has been answered, and only has yet to fade out. */
    var isAnswered by mutableStateOf(false)

    /**
     * [covered] for a reader's focus on what's in the [window]: 0 once the message is answered, which has it off the page for a reader, and
     * while it's still in another window, as over the keyboard of a sheet that has just gone. By the order of things a page has the window's
     * focus again before it has the message. That's worked out, and hasn't been seen.
     */
    fun coveredIn(window: WindowInfo): Int = if (!isAnswered && places[at]?.window === window) covered else 0

    /** How many have been answered, wherever each stood: no place takes a tap that comes right after one. */
    var answers by mutableIntStateOf(0)

    /** The last of those by a button of the message's own, and not by a row's action, which went with the reader's focus if there is one. */
    var press by mutableStateOf<UndoPress?>(null)

    /** The Undo of the message that's up, as an action that presses it: from the host it's on, null while there's none. */
    var undo by mutableStateOf<(() -> CustomAccessibilityAction?)?>(null)

    fun put(
        place: Any,
        window: WindowInfo,
        isInFront: Boolean,
        shows: Boolean,
    ) {
        places[place] = Standing(window, isInFront, shows)
        settle()
    }

    fun take(place: Any) {
        places.remove(place)
        settle()
    }

    /** With none in front it stays where it was: a menu, or another app beside this one, leaves it in sight. */
    private fun settle() {
        val front = places.filterValues { it.isInFront }
        val was = at
        at =
            front.keys.lastOrNull { places[it]?.shows == true }
                ?: at?.takeIf { front.isEmpty() && places[it]?.shows == true }
        waitsAt = front.keys.lastOrNull().takeIf { at == null }
        // Until it's laid out there. What it covered of the last place says nothing of this one.
        if (at !== was) covered = 0
    }
}

internal val LocalUndoPlaces = staticCompositionLocalOf<UndoPlaces?> { null }

/**
 * How much of the foot of the [UndoPlace] around it the message covers now, in pixels: 0 without one. For what has to be clear of it, as a
 * row that's brought into view. It's to be asked then and not as a page is composed, or a message coming or going has all of that done
 * again.
 */
val LocalUndoHeight = compositionLocalOf<() -> Int> { { 0 } }

/**
 * The message's Undo as an action of a row's own, null without one. A screen reader has the message after all that's on the page, and from a
 * row that took the place of a deleted one, Undo can be hundreds of rows away. It goes last of the row's actions, so the others stay where
 * they were. It's to be asked for in the row's semantics and not as the row is composed, as [LocalUndoHeight] is.
 */
val LocalUndoAction = compositionLocalOf<() -> CustomAccessibilityAction?> { { null } }

/**
 * Where the snackbar stands: over [content], on its foot. [RootPage] is one, and so is what [InkNavigation] holds, so most pages need no
 * other. A page with something of its own at the foot, a field, puts what's above that in one, and the field after it:
 *
 *     Column { UndoPlace(Modifier.weight(1f)) { Rows() }; Field() }
 *
 * and so does a sheet whose person should have the snackbar there. That works for any window opened from [RootPage]'s page.
 *
 * A place goes around what scrolls, a lazy list or a pager, never inside it. In there its foot is the content's: the snackbar is below the
 * fold, or goes by with the rows, and in a pager it can be on the page beside the one that's shown. Its time runs all the same, since a
 * place is taken to be in sight as long as its window is in front.
 *
 * The message is in one place at a time: the innermost of the window in front. While what's in front has no place for it, a sheet or
 * another page of one, it waits: its time doesn't run, it isn't gone, and it has all its time once it's seen.
 *
 * It keeps clear of the bars and the keyboard as far as they reach into the place, whoever pads for them. In a place too low for it, it
 * goes up over what's above rather than be cut. The second tap of a double tap on one of its buttons isn't for what's in a place, any of
 * them: [RootPage] is one around the whole page, so that holds for what's above a low one too, and a [SheetFrame] holds what's in it. Any
 * other sheet has nothing around it. Where its place can be too low, another goes around the whole of the sheet, the header, the low place
 * and the field:
 *
 *     UndoPlace { Column { Header(); UndoPlace(Modifier.weight(1f)) { Results() }; Field() } }
 *
 * [sides] are those where it keeps clear of a camera and the like: not one that has something beside the place, which is clear of them.
 *
 * A place that has better use for its room for now doesn't [show][shows] it, and is none: a message waits there, as under a sheet without
 * one. A screen reader is told what one that comes meanwhile says, and hears it again with its button once that's up.
 */
@Composable
fun UndoPlace(
    modifier: Modifier = Modifier,
    shows: Boolean = true,
    sides: WindowInsetsSides = WindowInsetsSides.Horizontal,
    content: @Composable BoxScope.() -> Unit,
) {
    val places = LocalUndoPlaces.current
    val here = remember { Any() }
    var covers by remember { mutableIntStateOf(0) }
    val window = LocalWindowInfo.current
    val inFront = window.isWindowFocused
    SideEffect { places?.put(here, window, inFront, shows) }
    DisposableEffect(places) { onDispose { places?.take(here) } }
    val bars = WindowInsets.safeDrawing
    Layout(
        content = {
            CompositionLocalProvider(
                LocalUndoHeight provides { covers },
                LocalUndoAction provides { places?.undo?.invoke() },
            ) {
                Box {
                    content()
                    if (places != null && places.waitsAt === here) SaidMeanwhile(places)
                }
            }
            if (places != null && places.at === here) {
                val about = places.message.value?.about
                if (inFront) SideEffect { places.told = about }
                val clearOfTheSides = Modifier.windowInsetsPadding(bars.only(sides))
                UndoSnackbarHost(places, inFront, clearOfTheSides)
            }
        },
        modifier = modifier.fillMaxWidth().ignoringSecondTap(places?.answers ?: 0, fromTheFirst = false),
    ) { measurables, constraints ->
        val held = measurables[0].measure(constraints)
        val snackbar = measurables.getOrNull(1)?.measure(Constraints(maxWidth = held.width))
        layout(held.width, held.height) {
            held.place(0, 0)
            if (snackbar == null) {
                covers = 0
            } else {
                // By where the place is, and not by what has been padded for: a field under it can keep clear of the keyboard itself.
                val under =
                    coordinates?.let {
                        it.findRootCoordinates().size.height -
                            it.localToRoot(Offset(0f, held.height.toFloat())).y
                    }
                val covered = maxOf(0, bars.getBottom(this@Layout) - (under ?: 0f).roundToInt())
                snackbar.place((held.width - snackbar.width) / 2, held.height - covered - snackbar.height)
                // Its host is there without a message too, with no height.
                covers = if (snackbar.height > 0) covered + snackbar.height else 0
                places?.covered = covers
            }
        }
    }
}

/** The words of a message that waits, for a screen reader alone, if it hasn't been told of it. */
@Composable
private fun SaidMeanwhile(places: UndoPlaces) {
    val message = places.message.value ?: return
    val isNews = remember(message.about) { message.about != places.told }
    if (!isNews) return
    SideEffect { places.told = message.about }
    Box(
        // A reader passes over what has no size.
        Modifier.size(1.dp).testTag("toast.said").semantics {
            liveRegion = LiveRegionMode.Polite
            contentDescription = message.words
        },
    )
}
