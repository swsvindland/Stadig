package dev.svindland.stadig.design

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.MutatePriority
import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.gestures.BringIntoViewSpec
import androidx.compose.foundation.gestures.LocalBringIntoViewSpec
import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.gestures.ScrollScope
import androidx.compose.foundation.gestures.ScrollableState
import androidx.compose.foundation.interaction.InteractionSource
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.scrollableArea
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.runtime.snapshots.Snapshot
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusTargetModifierNode
import androidx.compose.ui.focus.Focusability
import androidx.compose.ui.focus.getFocusedRect
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.input.InputMode
import androidx.compose.ui.input.pointer.PointerEvent
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.node.CompositionLocalConsumerModifierNode
import androidx.compose.ui.node.DelegatingNode
import androidx.compose.ui.node.LayoutAwareModifierNode
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.node.PointerInputModifierNode
import androidx.compose.ui.node.SemanticsModifierNode
import androidx.compose.ui.node.currentValueOf
import androidx.compose.ui.node.requireLayoutCoordinates
import androidx.compose.ui.platform.InspectorInfo
import androidx.compose.ui.platform.LocalInputModeManager
import androidx.compose.ui.relocation.BringIntoViewModifierNode
import androidx.compose.ui.relocation.bringIntoView
import androidx.compose.ui.semantics.SemanticsPropertyReceiver
import androidx.compose.ui.semantics.scrollToIndex
import androidx.compose.ui.unit.IntSize
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch

/**
 * A page's column scrolls, in place of Compose's `verticalScroll`, which has any touch on a page that's moving stop it and do nothing else.
 * That's right of a person's own fling. But a page also moves because the app moves it: a field is brought over its keyboard, a message is
 * gone to. Somebody who types a number and taps the next row did that in vain for a third of a second, and wasn't told.
 *
 * So here a touch stops only what a finger set going. While the app moves the page, or would, the page holds still under a finger, and a tap
 * is one on what was there as it came down; once it's lifted the page goes on to where it was going, unless it was a drag, which has the
 * page from then on. And a field that has the focus follows the keyboard in the frame the keyboard moves in: the page is still when the
 * keyboard is, where Compose's own way there ends a quarter of a second later, by a few pixels at a time.
 *
 * Everything else is Compose's own scrolling. [PageList] is the same for a list. What scrolls sideways is left as it is.
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun Modifier.pageScroll(
    state: ScrollState = rememberScrollState(),
    reverseScrolling: Boolean = false,
): Modifier {
    val byHand = remember(state) { ByHand(state) }
    return this then HoldsStillElement(state, byHand, reverseScrolling) then
        Modifier
            .scrollableArea(
                byHand,
                Orientation.Vertical,
                reverseScrolling = reverseScrolling,
                interactionSource = state.interactionSource.forAFinger(),
                bringIntoViewSpec = NOWHERE,
            )
            // Its layout, and what the app moves. A finger is the one's before it.
            .verticalScroll(state, overscrollEffect = null, enabled = false, reverseScrolling = reverseScrolling)
}

/** A list that scrolls as a page does ([pageScroll]). A field in it follows the keyboard Compose's way. */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun PageList(
    modifier: Modifier = Modifier,
    state: LazyListState = rememberLazyListState(),
    contentPadding: PaddingValues = PaddingValues(),
    reverseLayout: Boolean = false,
    verticalArrangement: Arrangement.Vertical = if (reverseLayout) Arrangement.Bottom else Arrangement.Top,
    content: LazyListScope.() -> Unit,
) {
    val byHand = remember(state) { ByHand(state) }
    val byKeys = LocalInputModeManager.current.inputMode == InputMode.Keyboard
    LazyColumn(
        modifier then HoldsStillElement(state, byHand, reverseLayout) then
            Modifier.scrollableArea(
                byHand,
                Orientation.Vertical,
                reverseScrolling = reverseLayout,
                interactionSource = state.interactionSource.forAFinger(),
                bringIntoViewSpec = NOWHERE,
            ),
        state,
        contentPadding,
        reverseLayout,
        verticalArrangement,
        // Switched off it also has Tab stop at the last row that's there. Whoever goes by the keys has no finger on it, and a touch ends that.
        userScrollEnabled = byKeys,
        overscrollEffect = null,
        content = content,
    )
}

/**
 * Whoever wants to know of a drag asks the page's state, as the logger does to put the keyboard away. Compose has it told by the scroller that
 * takes the fingers, and that's the outer one here.
 */
private fun InteractionSource.forAFinger() = this as? MutableInteractionSource

/** What's scrolled by hand: by a finger, a wheel, a key or a screen reader. Of [all] that scrolls the page, only that is in progress here. */
private class ByHand(
    private val all: ScrollableState,
) : ScrollableState by all {
    private var running by mutableIntStateOf(0)

    /** How often it has begun. */
    var times = 0
        private set

    override val isScrollInProgress get() = running > 0

    override suspend fun scroll(
        scrollPriority: MutatePriority,
        block: suspend ScrollScope.() -> Unit,
    ) {
        running++
        times++
        try {
            all.scroll(scrollPriority, block)
        } finally {
            running--
        }
    }
}

/** The outer of a page's two scrollers brings nothing in sight: the inner one has. */
@OptIn(ExperimentalFoundationApi::class)
private val NOWHERE =
    object : BringIntoViewSpec {
        override fun calculateScrollDistance(
            offset: Float,
            size: Float,
            containerSize: Float,
        ) = 0f
    }

/** Which pages have a finger on them. There's one screen, and so one of these. */
private val underAFinger = mutableSetOf<Any>()

/** How far a page is moved to have something in sight: as Compose has it, and not at all with a finger on a page. [StadigTheme] gives it. */
@OptIn(ExperimentalFoundationApi::class)
val InSight: BringIntoViewSpec =
    object : BringIntoViewSpec {
        override fun calculateScrollDistance(
            offset: Float,
            size: Float,
            containerSize: Float,
        ) = if (underAFinger.isEmpty()) super.calculateScrollDistance(offset, size, containerSize) else 0f
    }

private data class HoldsStillElement(
    val state: ScrollableState,
    val byHand: ByHand,
    val reversed: Boolean,
) : ModifierNodeElement<HoldsStillNode>() {
    override fun create() = HoldsStillNode(state, byHand, reversed)

    override fun update(node: HoldsStillNode) = node.update(state, byHand, reversed)

    override fun InspectorInfo.inspectableProperties() {
        name = "holdsStill"
    }
}

/** Something to be brought in sight, and where it is on the page now. */
private typealias Place = () -> Rect?

@OptIn(ExperimentalFoundationApi::class)
private class HoldsStillNode(
    private var state: ScrollableState,
    private var byHand: ByHand,
    private var reversed: Boolean,
) : DelegatingNode(),
    PointerInputModifierNode,
    LayoutAwareModifierNode,
    BringIntoViewModifierNode,
    SemanticsModifierNode,
    CompositionLocalConsumerModifierNode {
    private val focus = delegate(FocusTargetModifierNode(Focusability.Never))
    private var room = IntSize.Zero

    /** What the app is moving the page to, until it's there. */
    private var asked: Place? = null

    /** What it would have moved it to, but for the finger. */
    private var owed: Place? = null

    private var hasAFinger = false
    private var timesBefore = 0

    fun update(
        state: ScrollableState,
        byHand: ByHand,
        reversed: Boolean,
    ) {
        this.state = state
        this.byHand = byHand
        this.reversed = reversed
    }

    override fun onDetach() {
        underAFinger -= this
        hasAFinger = false
        asked = null
        owed = null
        room = IntSize.Zero
    }

    /** A list has lost this with its own scrolling. */
    override fun SemanticsPropertyReceiver.applySemantics() {
        val list = state as? LazyListState ?: return
        scrollToIndex { index ->
            coroutineScope.launch { list.scrollToItem(index) }
            true
        }
    }

    override fun onPointerEvent(
        pointerEvent: PointerEvent,
        pass: PointerEventPass,
        bounds: IntSize,
    ) {
        // Before what's on the page hears of it: a tap's own doing goes on from a page that may move again.
        if (pass != PointerEventPass.Initial) return
        val isDown = pointerEvent.changes.any { it.pressed }
        if (isDown && !hasAFinger) {
            hold()
        } else if (!isDown && hasAFinger) {
            letGo()
        }
    }

    override fun onCancelPointerInput() {
        if (hasAFinger) letGo()
    }

    private fun hold() {
        hasAFinger = true
        underAFinger += this
        timesBefore = byHand.times
        if (!state.isScrollInProgress || byHand.isScrollInProgress) return
        owed = asked
        // Here and now: a frame more, and the row has gone from under the finger.
        coroutineScope.launch(start = CoroutineStart.UNDISPATCHED) { state.scroll(MutatePriority.UserInput) {} }
    }

    private fun letGo() {
        hasAFinger = false
        underAFinger -= this
        val place = owed ?: return
        owed = null
        coroutineScope.launch {
            // What the tap does comes first: it may have closed the keyboard, or gone elsewhere.
            withFrameNanos {}
            if (byHand.times == timesBefore && !hasAFinger) place.whereItIs()?.let(::bring)
        }
    }

    /** Where it is, and not where Compose would have it by now, which is what it says with no finger on the page. */
    private fun Place.whereItIs(): Rect? {
        underAFinger += this@HoldsStillNode
        return try {
            this()
        } finally {
            underAFinger -= this@HoldsStillNode
        }
    }

    override suspend fun bringIntoView(
        childCoordinates: LayoutCoordinates,
        boundsProvider: () -> Rect?,
    ) {
        val place: Place = {
            if (isAttached && childCoordinates.isAttached) {
                boundsProvider()?.translate(requireLayoutCoordinates().localPositionOf(childCoordinates, Offset.Zero))
            } else {
                null
            }
        }
        if (hasAFinger) owed = place else willBe(place)
        // What's around the page has its own part to do.
        bringIntoView(place)
    }

    private fun willBe(place: Place) {
        asked = place
        coroutineScope.launch {
            withFrameNanos {}
            snapshotFlow { state.isScrollInProgress }.first { !it }
            if (asked === place) asked = null
        }
    }

    /** The keyboard comes up under the page, a frame at a time. Here it's measured and not yet placed, so it moves in the same frame. */
    override fun onRemeasured(size: IntSize) {
        val before = room
        room = size
        if (state !is ScrollState || size.height >= before.height) return
        Snapshot.withoutReadObservation {
            val field = focus.getFocusedRect() ?: return
            // The person has scrolled away from it.
            if (distance(field, before) != 0f) return
            if (hasAFinger) {
                owed = owed ?: { focus.getFocusedRect() }
            } else {
                bring(field)
            }
        }
    }

    private fun bring(place: Rect) {
        val by = distance(place, room)
        if (by != 0f) state.dispatchRawDelta(if (reversed) -by else by)
    }

    private fun distance(
        place: Rect,
        room: IntSize,
    ) = currentValueOf(LocalBringIntoViewSpec).calculateScrollDistance(place.top, place.height, room.height.toFloat())
}
