package dev.svindland.stadig.design

import android.view.View
import android.view.accessibility.AccessibilityManager
import android.view.accessibility.AccessibilityManager.TouchExplorationStateChangeListener
import android.view.accessibility.AccessibilityNodeInfo
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.MotionDurationScale
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.node.RootForTest
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.platform.WindowInfo
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.SemanticsPropertyKey
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull

/** What a place is called that a screen reader's focus can be sent to. Nothing is said of it. */
internal val ReadersPlace = SemanticsPropertyKey<String>("ReadersPlace")

/** Goes on what's said of a thing that opens a menu or a sheet, by the name [ReadersFocus.comesBackTo] is to have. */
fun Modifier.readersPlace(name: String): Modifier = semantics { this[ReadersPlace] = name }

/**
 * TalkBack's own focus on what's in [view], which isn't a keyboard's: it's there without one, and what it's on has to be asked for by its
 * number. Compose has no call for that, but its semantics have the numbers, and its view does as TalkBack itself would ask. Rows that can
 * be deleted have theirs in a [RowsFocus].
 */
class ReadersFocus internal constructor(
    private val view: View,
    private val window: WindowInfo,
    private val scope: CoroutineScope,
    private val messageCovers: () -> Int = { 0 },
) {
    /** What's under way: back from what opens, to a place, and what keeps it in sight there. That last one leaves the first alone. */
    private var opening: Job? = null
    private var going: Job? = null
    private var staying: Job? = null

    /**
     * The place it's on its way to or was seen on, until it's seen on something else of the page than that and what it left. It's good for
     * as long as one of the last two is under way. After that the person goes on by themselves, and nobody knows where to.
     */
    private var has: String? = null

    /**
     * Brings it back to the [place] that opens a menu or a sheet, once that has come up and gone. It's called as that's asked for. TalkBack
     * goes back by itself as long as nothing has changed there. Where what was done in the menu or the sheet has changed it, or a message
     * comes over it, the focus is on something else, or on the first thing there is.
     *
     * Not for a menu that opens a sheet: the page has the window's focus for a moment between the two, and it's done by then.
     */
    fun comesBackTo(place: String) = comesBackTo(withTheKeys = false) { place }

    /** The same to the [place] that it turns out to be by then, and a keyboard's focus too if that's [withTheKeys]. */
    internal fun comesBackTo(
        withTheKeys: Boolean,
        place: () -> String,
    ) {
        if (!withTheKeys && !isThere()) return
        stop()
        opening =
            scope.launch {
                val opened = withTimeoutOrNull(COMES) { snapshotFlow { window.isWindowFocused }.first { !it } }
                if (opened == null) return@launch
                val _ = waitForThePage()
                val back = place()
                if (withTheKeys) takeTheKeysTo(back)
                if (isThere()) put(back)
            }
    }

    /** A keyboard's focus alone to the [place] that opened a page, once that page has gone, if the focus went with it. */
    internal fun sendTheKeysToIfLost(place: String) {
        val had = keysAreOn(rootThatStays())
        scope.launch {
            // Until the page is drawn without it, Compose still has what has gone.
            withFrameNanos {}
            withFrameNanos {}
            if (had == null || !isThereStill(had, rootThatStays())) takeTheKeysTo(place)
        }
    }

    /**
     * A keyboard's focus alone, along to a page that has opened, which [takes] it once it has [settled] and the one under it has gone. What
     * the focus was on has gone with that, and Android gives it to the first thing in the window: on a phone that's the page's own, and in a
     * wide window it's at the side. It's followed until then, as somebody can take it elsewhere meanwhile, and there it stays. A finger
     * needs none: the page could have a field, and that would bring up the phone's own keyboard.
     */
    internal suspend fun comesAlong(
        settled: suspend () -> Unit,
        takes: () -> Unit,
    ) {
        var on = keysAreOn() ?: return
        withTimeoutOrNull(FADES) {
            val follows =
                launch {
                    while (true) {
                        withFrameNanos {}
                        if (isThereStill(on)) on = keysAreOn() ?: on
                    }
                }
            settled()
            follows.cancel()
        }
        if (!view.isInTouchMode && !isThereStill(on)) takes()
    }

    /** By its number, as Compose has it, and as [root] does also on a page that's on its way out. */
    private fun keysAreOn(page: SemanticsNode? = root()): Int? =
        page?.first { it.config.getOrNull(SemanticsProperties.Focused) == true }?.id

    private fun isThereStill(
        number: Int,
        page: SemanticsNode? = root(),
    ): Boolean = page?.first { it.id == number } != null

    /** What a keyboard's focus was on may have gone, and it's on the first thing there is then. With a finger in use by now nothing takes it. */
    private suspend fun takeTheKeysTo(place: String) {
        withTimeoutOrNull(LONG_ENOUGH) { while (!takesTheKeys(place)) withFrameNanos {} }
    }

    private fun takesTheKeys(place: String): Boolean {
        val asks = find(place)?.config?.getOrNull(SemanticsActions.RequestFocus)
        return asks?.action?.invoke() == true
    }

    /**
     * Sends it to the [place] by that name, which can be further down than what's drawn yet, and keeps that clear of the message. Asked for
     * from a menu, that goes first: as a window closes TalkBack looks for a place of its own on the page, unless there's one by then. With
     * another app beside this one that can take long, and somebody who has gone on meanwhile from what they [left] stays where they are.
     * With nobody to read to there's no such focus, and nothing happens.
     */
    internal fun goTo(
        place: String,
        left: String,
    ) {
        if (!isThere()) return
        stop()
        going =
            scope.launch {
                val waited = waitForThePage()
                if (waited && isApartFrom(left, place)) return@launch
                put(place)
                waitForTheMessage(place, left)
            }
    }

    /**
     * The same from a message that's answered. What that takes back can take what has the [place] from the page and leave something else by
     * the name there, as a meal goes with the only food in it and its hour is back. It goes on to that then.
     */
    internal fun goBackTo(
        place: String,
        left: String,
    ) {
        if (!isThere()) return
        stop()
        going =
            scope.launch {
                put(place)
                withTimeoutOrNull(COMES) {
                    while (isThere() && window.isWindowFocused && !isApartFrom(left, place)) {
                        delay(LOOKS)
                        if (!isOnThePage()) put(place)
                    }
                }
            }
    }

    /** The same if what it was on has gone from the page, and it hasn't found another place there by itself. */
    internal fun goToIfLost(place: String) {
        if (!isThere()) return
        stop()
        going =
            scope.launch {
                val _ = waitForThePage()
                // Until the page is drawn without it, Compose still has what has gone.
                withFrameNanos {}
                withFrameNanos {}
                if (!isOnThePage()) put(place)
            }
    }

    /**
     * If it's on the [place], that's brought clear of the message that has come up, which can be higher than what was left for it. Not
     * before what it's about has [gone] from the page: the place goes up by as much then. It can be out of sight by that, where Compose has
     * no focus on it, or not drawn any more, and a page that doesn't draw all of its rows has to [bring] it. So it is for one that it's still
     * on its way to. With a sheet or a menu over the page by then it's on that. And somebody can be on what should have gone: it's back, or
     * it never went. They stay there.
     */
    internal fun staysInSightOn(
        place: String,
        gone: String?,
        bring: () -> Unit,
    ) {
        if (!isThere()) return
        if (going?.isActive != true && staying?.isActive != true) has = null
        staying?.cancel()
        staying =
            scope.launch {
                // On nothing it was lost, and by the page: whoever has gone on is on something else.
                fun look() {
                    when {
                        find(place)?.let(::isOn) == true -> has = place
                        isApartFrom(place, gone ?: place) -> has = null
                    }
                }
                look()
                withTimeoutOrNull(LONG_ENOUGH) {
                    while (gone != null && find(gone) != null) {
                        withFrameNanos {}
                        look()
                    }
                }
                // The page has room for the message once it's laid out again.
                repeat(2) {
                    withFrameNanos {}
                    look()
                }
                if (has != place || !window.isWindowFocused || gone?.let(::find)?.let(::isOn) == true) return@launch
                // It has its own way to there from here.
                going?.cancel()
                bring()
                put(place)
                // A row that's swiped away has gone for a reader before its room has: that closes once Swift has said so, and the place goes up.
                withTimeoutOrNull(COMES) {
                    while (isThere() && window.isWindowFocused && !isApartFrom(place, place)) {
                        delay(LOOKS)
                        if (isOnThePage()) continue
                        bring()
                        put(place)
                    }
                }
            }
    }

    private fun stop() {
        opening?.cancel()
        going?.cancel()
        staying?.cancel()
    }

    /** Whether it's on something of the page that's neither of the two. While a menu is up it's on that, and nowhere on the page. */
    internal fun isApartFrom(
        place: String,
        other: String,
    ): Boolean {
        if (!isThere() || !window.isWindowFocused || !isOnThePage()) return false
        return listOf(place, other).none { name -> find(name)?.let(::isOn) == true }
    }

    /** Whether it's on something of the page that's neither the [place] nor in it. */
    internal fun isOffThe(place: String): Boolean = isThere() && isOnThePage() && !isIn(place)

    /** Whether it's on the [place] or on something in it. */
    internal fun isIn(place: String): Boolean = isThere() && find(place)?.first(::isOn) != null

    /**
     * The place of the page that it's on, whether that has a name or not. After a sheet TalkBack takes a moment to be anywhere. Null if it isn't
     * by then.
     */
    internal suspend fun whereItIs(): String? {
        if (!isThere()) return null
        val _ = waitForThePage()
        return withTimeoutOrNull(LONG_ENOUGH) {
            while (!isOnThePage()) withFrameNanos {}
            root()?.first(::isOn)?.place()
        }
    }

    /** Keeps the [place] it was on clear of a message that's about no row, for as long as that can take to come up or until it's elsewhere. */
    internal suspend fun staysClear(place: String) {
        withTimeoutOrNull(COMES) {
            snapshotFlow { messageCovers() }.collectLatest { covered ->
                // The page has room for the message once it's laid out again.
                repeat(2) { withFrameNanos {} }
                if (covered > 0 && isThere() && window.isWindowFocused && !isApartFrom(place, place)) put(place)
            }
        }
    }

    /**
     * What it [left] can go from the page before there's a message about it, and take the [place] out of sight. So it's still on its way
     * there until that has come, which ends this. So does anywhere else that the person goes: on the page, or to what they open over it.
     */
    private suspend fun waitForTheMessage(
        place: String,
        left: String,
    ) {
        withTimeoutOrNull(COMES) {
            while (isThere() && window.isWindowFocused && !isApartFrom(left, place)) delay(LOOKS)
        }
    }

    /** Until nothing is in front of the page, no menu and nothing of the phone's own. Whether there was. */
    private suspend fun waitForThePage(): Boolean {
        if (window.isWindowFocused) return false
        snapshotFlow { window.isWindowFocused }.first { it }
        return true
    }

    internal fun isThere() = view.context.getSystemService(AccessibilityManager::class.java).isTouchExplorationEnabled

    private fun isOnThePage() =
        view.accessibilityNodeProvider?.findFocus(AccessibilityNodeInfo.FOCUS_ACCESSIBILITY) != null

    private suspend fun put(place: String) {
        has = place
        withTimeoutOrNull(LONG_ENOUGH) {
            // Out of sight the phone lets go of what has it. Compose doesn't, and in sight again it would say that it's there already.
            val isLost = !isOnThePage()
            // Out of sight it can't have the focus. Half under a message it can, and would lose it again on the way out from there, for
            // whatever TalkBack finds first on the page. A row that isn't drawn yet comes where it comes, and that can be under one.
            // Nobody is taken by this from what opens meanwhile: Android doesn't hear a page that's under another window.
            while (true) {
                if (find(place)?.let { bringInSight(it) } == false &&
                    isPut(THE_MESSAGES_WORDS, isLost)
                ) {
                    return@withTimeoutOrNull
                }
                if (isPut(place, isLost)) break
                withFrameNanos {}
            }
            val _ = find(place)?.let { bringInSight(it) }
        }
        // Under what has opened on the way it has the focus by Compose alone, which would say no to a reader that comes back to it.
        if (!window.isWindowFocused) find(place)?.let(::letGoOf)
    }

    private fun isOn(there: SemanticsNode): Boolean =
        view.accessibilityNodeProvider?.createAccessibilityNodeInfo(there.id)?.isAccessibilityFocused == true

    private fun root(): SemanticsNode? = (view as? RootForTest)?.semanticsOwner?.unmergedRootSemanticsNode

    /** The same without a page on its way out, whose semantics are cleared ([StackPage]). [root] has what was on it until it's gone. */
    private fun rootThatStays(): SemanticsNode? = (view as? RootForTest)?.semanticsOwner?.rootSemanticsNode

    private fun find(place: String): SemanticsNode? = root()?.first { it.place() == place }

    /** What hasn't a name goes by its number, for as long as it's on the page. */
    private fun SemanticsNode.place(): String = config.getOrNull(ReadersPlace) ?: "#$id"

    /** Compose says no to what has it already. If it [isLost] by the phone, Compose lets go of it first. */
    private fun isPut(
        place: String,
        isLost: Boolean,
    ): Boolean {
        val there = find(place) ?: return false
        val provider = view.accessibilityNodeProvider ?: return false
        if (isOn(there)) {
            if (!isLost) return true
            letGoOf(there)
        }
        return provider.performAction(there.id, AccessibilityNodeInfo.ACTION_ACCESSIBILITY_FOCUS, null)
    }

    private fun letGoOf(there: SemanticsNode) {
        val _ =
            view.accessibilityNodeProvider?.performAction(
                there.id,
                AccessibilityNodeInfo.ACTION_CLEAR_ACCESSIBILITY_FOCUS,
                null,
            )
    }

    /**
     * Scrolls it in sight, and up from where the message comes. What that covers is off the page for a reader, whose focus would go
     * elsewhere again. Of what's taller than the room there is, the top is cut and stays so: brought in sight, it would have the foot back
     * under the message. False if there's none, as under a long name at twice the text on a low phone.
     *
     * It's there with the next frame, and doesn't glide. What had the focus is out of sight on the way, and with every scroll that TalkBack
     * hears of while nothing has it, it takes one of what's in sight and scrolls to that.
     */
    private suspend fun bringInSight(there: SemanticsNode): Boolean {
        val around = generateSequence(there.parent) { it.parent }
        val page = around.firstOrNull { SemanticsProperties.VerticalScrollAxisRange in it.config } ?: return true
        if (messageCovers() >= page.size.height) return false
        val message = maxOf(with(there.layoutInfo.density) { messageHeight().toPx() }, messageCovers().toFloat())
        val foot = page.positionInRoot.y + page.size.height - message
        val under = there.positionInRoot.y + there.size.height - foot
        val over = there.positionInRoot.y - page.positionInRoot.y
        val by = if (under > 0) under else minOf(maxOf(over, under), 0f)
        if (by == 0f) return true
        val scroll = page.config.getOrNull(SemanticsActions.ScrollByOffset) ?: return true
        val _ = withContext(AtOnce) { scroll(Offset(0f, by)) }
        return true
    }

    private fun SemanticsNode.first(isIt: (SemanticsNode) -> Boolean): SemanticsNode? =
        if (isIt(this)) this else children.firstNotNullOfOrNull { it.first(isIt) }

    /** As with the phone's animations turned off. */
    private object AtOnce : MotionDurationScale {
        override val scaleFactor = 0f
    }

    private companion object {
        /** For what's next to be drawn, in milliseconds. */
        const val LONG_ENOUGH = 1_000L

        /** For one page to fade into another. That's 0.7 seconds and says when it's done: this is only an end to the wait. */
        const val FADES = 2_000L

        /**
         * For what was asked for to come up: a menu, a sheet, or the message about a Delete. Each can wait for Swift's answer first. That's
         * there in a fraction of a second, and the five are only an end to it, with nothing measured by them: what hasn't come by then isn't
         * waited for.
         */
        const val COMES = 5_000L

        /** Between two looks at where the reader's focus is. Nothing tells the app when that moves, and a swipe takes longer. */
        const val LOOKS = 100L
    }
}

@Composable
fun rememberReadersFocus(): ReadersFocus {
    val view = LocalView.current
    val window = LocalWindowInfo.current
    val scope = rememberCoroutineScope()
    val places = LocalUndoPlaces.current
    return remember(view, window, scope, places) {
        ReadersFocus(view, window, scope) { places?.coveredIn(window) ?: 0 }
    }
}

/** Whether there's a screen reader, which a finger moves over what's on the screen. It comes and goes while the app is open. */
@Composable
fun isReaderOn(): Boolean {
    val reader = LocalContext.current.getSystemService(AccessibilityManager::class.java)
    var isOn by remember(reader) { mutableStateOf(reader.isTouchExplorationEnabled) }
    DisposableEffect(reader) {
        val listener = TouchExplorationStateChangeListener { isOn = it }
        reader.addTouchExplorationStateChangeListener(listener)
        onDispose { reader.removeTouchExplorationStateChangeListener(listener) }
    }
    return isOn
}

/** The place of what a message says, which has the focus while that covers all there is to be on. */
internal const val THE_MESSAGES_WORDS = "the message's words"

/** About what a message with an Undo takes at the foot of a page. It's to be clear of before it's there to be measured. */
private fun Density.messageHeight(): Dp = 72.dp * fontScale

/**
 * Room at the foot of a page whose rows are deleted, for the message that says so. With a screen reader it stays until it's answered, and
 * the last rows would be under it as long, with no way to scroll them clear. Without one there's none: it's soon gone.
 */
@Composable
fun roomForTheMessage(): Dp = if (isReaderOn()) LocalDensity.current.messageHeight() else 0.dp
