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
import androidx.compose.runtime.withFrameMillis
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.MotionDurationScale
import androidx.compose.ui.focus.FocusTargetModifierNode
import androidx.compose.ui.focus.Focusability
import androidx.compose.ui.focus.getFocusedRect
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.input.InputMode
import androidx.compose.ui.input.pointer.PointerEvent
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.PointerId
import androidx.compose.ui.input.pointer.PointerInputChange
import androidx.compose.ui.input.pointer.PointerType
import androidx.compose.ui.input.pointer.changedToDown
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.node.CompositionLocalConsumerModifierNode
import androidx.compose.ui.node.DelegatingNode
import androidx.compose.ui.node.LayoutAwareModifierNode
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.node.PointerInputModifierNode
import androidx.compose.ui.node.RootForTest
import androidx.compose.ui.node.SemanticsModifierNode
import androidx.compose.ui.node.currentValueOf
import androidx.compose.ui.node.requireLayoutCoordinates
import androidx.compose.ui.node.requireView
import androidx.compose.ui.platform.InspectorInfo
import androidx.compose.ui.platform.LocalInputModeManager
import androidx.compose.ui.platform.LocalViewConfiguration
import androidx.compose.ui.relocation.BringIntoViewModifierNode
import androidx.compose.ui.relocation.bringIntoView
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsPropertyReceiver
import androidx.compose.ui.semantics.scrollToIndex
import androidx.compose.ui.unit.IntSize
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch

/**
 * A page's column scrolls, in place of Compose's `verticalScroll`, which has any touch on a page that's moving stop it and do nothing else.
 * That's right of a person's own fling. But a page also moves because the app moves it: a field is brought over its keyboard, a message is
 * gone to. Somebody who types a number and taps the next row did that in vain for a third of a second, and wasn't told.
 *
 * So here a touch stops only what a finger set going. While the app moves the page, or would, the page holds still under a finger, and a tap
 * is one on what was there as it came down. Once it's lifted, and a double tap's time has passed, the page goes on to where it was going,
 * unless it was a drag, which has the page from then on. And a field that has the focus follows the keyboard in the frame the keyboard
 * moves in: the page is still when the keyboard is, where Compose's own way there ends a quarter of a second later, by a few pixels at a
 * time.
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

/**
 * The fingers on the pages. There's one screen, and so one of these. While one is down on any of them the app moves none: two can stand one
 * over the other, and [InSight], which tells Compose how far to go, isn't told by which page it's asked.
 *
 * A sheet has its own ([pulledByAFingerOnly]): a finger beside its page pulls it too, and is still counted for a frame after it has gone, in
 * which the last of a drag is made. These let the pages go in the lift itself.
 */
private object Fingers {
    val pages = mutableSetOf<HoldsStillNode>()
    private val under = mutableSetOf<HoldsStillNode>()

    /** What the pages are told for as long as one is measured. */
    private var told: Boolean? = null

    val areDown get() = under.isNotEmpty()

    /** Also after the last has gone, for as long as what it held up waits. */
    val holdThePages get() = told ?: (areDown || pages.any { it.isWaiting })

    fun comesDown(page: HoldsStillNode) {
        if (under.add(page)) pages.forEach { it.hold(isUnderIt = it === page) }
    }

    /** Whether it was there: a mouse is told of too, that only goes over a page. */
    fun goes(page: HoldsStillNode): Boolean {
        val was = under.remove(page)
        if (was && !areDown) pages.forEach { it.letGo() }
        return was
    }

    inline fun <T> asIf(
        held: Boolean,
        body: () -> T,
    ): T {
        val was = told
        told = held
        return try {
            body()
        } finally {
            told = was
        }
    }
}

/** How far a page is moved to have something in sight: as Compose has it, and not at all while [Fingers] hold it. [StadigTheme] gives it. */
@OptIn(ExperimentalFoundationApi::class)
val InSight: BringIntoViewSpec =
    object : BringIntoViewSpec {
        override fun calculateScrollDistance(
            offset: Float,
            size: Float,
            containerSize: Float,
        ) = if (Fingers.holdThePages) 0f else super.calculateScrollDistance(offset, size, containerSize)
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

/** A finger that has left a page: when and where, where the page stood, and what it was [on], if a tap does something to that. */
private class Lift(
    val touch: PointerInputChange,
    val stood: Any,
    val times: Int,
    val on: Int?,
)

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

    /** How far [bring] has moved the page since it was last laid out. What's on it says where it was until then. */
    private var ahead = 0f

    /** What the app is moving the page to, until it's there. */
    private var asked: Place? = null

    /** What it would have moved it to, but for a finger on this page or another. The last that was asked for. */
    private var owed: Place? = null

    /** From the lift until that can't be the first half of a double tap any more. */
    private var wait: Job? = null
    private var timesBefore = 0

    /** How high the page was as the first of what it's owed came up. */
    private var roomBefore = 0
    private var lift: Lift? = null

    /** A second tap that's on something else than the first was, for as long as it can be a tap. */
    private var second: PointerId? = null

    val isWaiting get() = wait != null

    fun update(
        state: ScrollableState,
        byHand: ByHand,
        reversed: Boolean,
    ) {
        this.state = state
        this.byHand = byHand
        this.reversed = reversed
    }

    override fun onAttach() {
        Fingers.pages += this
    }

    override fun onDetach() {
        Fingers.pages -= this
        val _ = Fingers.goes(this)
        asked = null
        owed = null
        wait = null
        lift = null
        second = null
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
        val touch = pointerEvent.changes.first()
        when (pass) {
            // Before what's on the page hears of it: a tap's own doing goes on from a page that may move again.
            PointerEventPass.Initial -> {
                if (pointerEvent.changes.none { it.pressed }) {
                    leaves(touch)
                } else {
                    if (touch.changedToDown() && isASecondTapElsewhere(touch)) {
                        second = touch.id
                        // A mouse's press alone puts the caret in a field.
                        if (touch.type == PointerType.Mouse) touch.consume()
                    }
                    Fingers.comesDown(this)
                }
            }

            PointerEventPass.Main -> {}

            // By the last, whatever drags has taken the move. It's no tap then, and its release is what ends that, with its fling.
            PointerEventPass.Final -> {
                if (touch.pressed && touch.previousPressed && touch.isConsumed) second = null
            }
        }
    }

    private fun leaves(touch: PointerInputChange) {
        val isTaken = touch.id == second
        second = null
        // A mouse is told of here too that only goes over the page.
        if (!Fingers.goes(this)) return
        // What it's on has yet to hear of the tap, and is as it was tapped.
        val on = if (byHand.times == timesBefore) whatsAt(touch.position)?.id else null
        // A third is held against the first too: what the second was on is nothing they aimed at.
        val first = lift.takeIf { isTaken }
        lift = first?.let { Lift(touch, it.stood, it.times, it.on) } ?: Lift(touch, stands(), byHand.times, on)
        if (isTaken) touch.consume()
    }

    override fun onCancelPointerInput() {
        second = null
        val _ = Fingers.goes(this)
    }

    private fun stands(): Any =
        when (val state = state) {
            is ScrollState -> state.value
            is LazyListState -> state.firstVisibleItemIndex to state.firstVisibleItemScrollOffset
            else -> Unit
        }

    /**
     * The first tap of a double tap put the focus in a field, and by the second the page is on its way to have that over the keyboard: another
     * field is under the finger, and a number would go in that one. Its release is taken, so that it presses nothing. A touch that's held or
     * drags is no tap, and goes on.
     *
     * That the page has moved isn't enough. One at its foot is lowered by a line that goes from it, and somebody who taps + twice has it
     * under the finger both times. Where it can't be told what either is on, or the first's has gone since, the second counts.
     */
    private fun isASecondTapElsewhere(touch: PointerInputChange): Boolean {
        val first = lift ?: return false
        val how = currentValueOf(LocalViewConfiguration)
        val isSecond =
            touch.uptimeMillis - first.touch.uptimeMillis < how.doubleTapTimeoutMillis &&
                (touch.position - first.touch.position).getDistance() < 2 * how.touchSlop &&
                byHand.times == first.times && stands() != first.stood
        if (!isSecond || first.on == null) return false
        val on = whatsAt(touch.position)?.id ?: return false
        if (on == first.on) return false
        return screen()?.last { it.id == first.on } != null
    }

    private fun screen() = (requireView() as? RootForTest)?.semanticsOwner?.unmergedRootSemanticsNode

    /** What a tap there presses or puts the caret in: the innermost, and of two over one another the one that's drawn over the other. */
    private fun whatsAt(position: Offset): SemanticsNode? {
        val at = requireLayoutCoordinates().localToRoot(position)
        return screen()?.last {
            at in it.boundsInRoot && (SemanticsActions.OnClick in it.config || SemanticsActions.SetText in it.config)
        }
    }

    private fun SemanticsNode.last(isIt: (SemanticsNode) -> Boolean): SemanticsNode? =
        children.asReversed().firstNotNullOfOrNull { it.last(isIt) } ?: takeIf(isIt)

    /** A finger has come down, on this page or on another. */
    fun hold(isUnderIt: Boolean) {
        wait?.cancel()
        wait = null
        if (byHand.times != timesBefore) owed = null
        timesBefore = byHand.times
        if (owed == null) roomBefore = room.height
        if (byHand.isScrollInProgress) return
        asked?.let { owed = it }
        if (!isUnderIt || !state.isScrollInProgress) return
        // Here and now: a frame more, and the row has gone from under the finger.
        coroutineScope.launch(start = CoroutineStart.UNDISPATCHED) { state.scroll(MutatePriority.UserInput) {} }
    }

    /** The last of them has gone. */
    fun letGo() {
        // A drag has the page from then on, and there's nothing to wait for.
        if (byHand.times != timesBefore) owed = null
        if (goesTo().all { it.isInSight() }) owed = null else goOnLater()
    }

    /**
     * Where the page goes on to, one after the other. A field asks for all of itself and then for its caret, and only the last is kept: with
     * the caret the field is owed too. And if the keyboard has come meanwhile it's for the field, whatever else was asked for since. What was
     * asked for last comes last, so that's what is in sight where the two don't both fit.
     */
    private fun goesTo(): List<Place> {
        val place = owed ?: return emptyList()
        val field = focus.getFocusedRect() ?: return listOf(place)
        val isTheFields = room.height < roomBefore || place.whereItIs()?.isIn(field) == true
        return if (isTheFields) listOf({ focus.getFocusedRect() }, place) else listOf(place)
    }

    private fun Place.isInSight() = whereItIs().let { it == null || distance(it, room) == 0f }

    /**
     * Not before a second tap can't come any more: it's one on what the first was on. Nor while the keyboard is on its way up, which has the
     * page get shorter with each frame: a place brought over it would be behind it again. What's asked for meanwhile takes the old place's.
     */
    private fun goOnLater() {
        wait =
            coroutineScope.launch {
                val time = currentValueOf(LocalViewConfiguration).doubleTapTimeoutMillis
                val from = withFrameMillis { it }
                do {
                    val before = room
                    val now = withFrameMillis { it }
                } while (now - from < time || room != before)
                wait = null
                val places = goesTo()
                owed = null
                if (byHand.times != timesBefore) return@launch
                for (place in places) place.whereItIs()?.let(::bring)
            }
    }

    private fun Rect.isIn(field: Rect) = top >= field.top && bottom <= field.bottom

    private fun owe(place: Place) {
        if (owed == null) roomBefore = room.height
        owed = place
        if (Fingers.areDown || wait != null) return
        // It's another page's finger that this one waits for.
        timesBefore = byHand.times
        goOnLater()
    }

    /** Where it is, and not where Compose would have it by now, which is what it says while nothing holds the page. */
    private fun Place.whereItIs(): Rect? = Fingers.asIf(held = true) { this() }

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
        if (Fingers.holdThePages) owe(place) else willBe(place)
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
            if (Fingers.holdThePages) {
                if (owed == null) owe { focus.getFocusedRect() }
            } else if (!isComposesToFollow()) {
                bring(field)
            }
        }
    }

    /**
     * With motion off its own way is there in a frame, and this one would go as far once more. A page that's scrolled from its foot has gone
     * along with that already, and only Compose knows how far.
     */
    private fun isComposesToFollow() =
        reversed || coroutineScope.coroutineContext[MotionDurationScale]?.scaleFactor == 0f

    private fun bring(place: Rect) {
        val by = distance(place, room)
        if (by == 0f) return
        // Before it goes, since a list can be laid out by that there and then.
        ahead += by
        val gone = state.dispatchRawDelta(if (reversed) -by else by)
        if (ahead != 0f) ahead -= by - if (reversed) -gone else gone
    }

    override fun onPlaced(coordinates: LayoutCoordinates) {
        ahead = 0f
    }

    private fun distance(
        place: Rect,
        room: IntSize,
    ) = Fingers.asIf(held = false) {
        val spec = currentValueOf(LocalBringIntoViewSpec)
        spec.calculateScrollDistance(place.top - ahead, place.height, room.height.toFloat())
    }
}
