package dev.svindland.stadig.design

import androidx.annotation.DrawableRes
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.add
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.displayCutout
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.imeAnimationTarget
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.onConsumedWindowInsetsChanged
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.systemBars
import androidx.compose.foundation.layout.union
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarDefaults
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.NavigationBarItemDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.Measurable
import androidx.compose.ui.layout.MeasureResult
import androidx.compose.ui.layout.MeasureScope
import androidx.compose.ui.node.LayoutModifierNode
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.node.invalidateMeasurement
import androidx.compose.ui.platform.InspectorInfo
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.isTraversalGroup
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

/**
 * One of the places an app's tabs lead to: its word, the drawing by it (black, to be tinted), its test tag, and the heading it has in a
 * sidebar with those beside it that name the same [section].
 */
@Immutable
data class InkDestination(
    val label: String,
    @DrawableRes val icon: Int,
    val tag: String,
    val section: String? = null,
)

/**
 * An app's tabs beside or under its pages, as its window has room for ([LocalWindow]): a bar at the foot of a phone held upright, the same
 * tabs down the side of one that lies on its side, and in a wide window a rail, or a sidebar. That one opens by itself from 1200 dp, and a
 * button turns one into the other wherever both fit. What the person chose there is kept.
 *
 * [onSelect] is called for the tab already shown too, which is how an app goes back to that tab's root. The one shown has a mark behind its
 * icon and a bolder word as well as the accent, since a colour alone says nothing to someone who doesn't see it.
 *
 * A bar is there [atRoot], where the page is a tab's own first one, and an app takes it away on a page pushed over that. A rail and a
 * sidebar stay on those, and go only where the page is [covered] by one that belongs to no tab. All of them come and go at once, with no
 * motion of their own, over whatever is moving. [content] has the whole window all the while, so a page over the tabs keeps its size as it
 * opens and closes and pads for the system's bar itself. A tab's own first page goes in a [TabPage] and one over it in a [SubPage], which
 * keep clear of what's there:
 *
 *     InkNavigation(places, selected, onSelect, atRoot, covered, row = { SessionBar() }) {
 *         NavDisplay(
 *             entryProvider {
 *                 entry<Today> { TabPage { TodayPage() } }
 *                 entry<Day> { SubPage { DayPage() } }
 *                 entry<Summary> { SummaryPage() }
 *             },
 *         )
 *     }
 *
 * The pages have one place in the composition whatever the tabs look like, so a window that folds or turns makes none of them anew.
 *
 * [row] is whatever an app has to say on each of its tabs, a session that's running; it may be nothing, and come, go and change its height
 * as it likes. It's over the bar, at the foot of the page beside a rail, and the last thing in a sidebar, clear of the system's bars. It's
 * made only while the tabs are there, and anew each time, so what it shows is held outside it and has to be there from the first: an
 * answer it waited for would move the page's foot.
 *
 * A bar and the row at the foot are away while the keyboard is up, too, and that is their own doing. They stay for the keyboard to slide
 * over, and are back as soon as that starts down: taken away before the one, or brought back after the other, they would have the foot of
 * the page move twice. What's at the side stays where it is, under the keyboard as far as that reaches.
 *
 * [foot] is one more thing to press, at the end of a rail or a sidebar: the app's settings. It's no tab, and a bar hasn't got it.
 */
@Composable
fun InkNavigation(
    destinations: List<InkDestination>,
    selected: Int,
    onSelect: (Int) -> Unit,
    atRoot: Boolean,
    covered: Boolean,
    modifier: Modifier = Modifier,
    foot: InkDestination? = null,
    onFoot: () -> Unit = {},
    row: @Composable () -> Unit = {},
    content: @Composable () -> Unit,
) {
    val window = LocalWindow.current
    // Null until the person has said.
    var wantsSidebar by rememberSaveable { mutableStateOf<Boolean?>(null) }
    val look =
        when {
            window.sideBar -> Look.SideBar
            window.shape != WindowShape.Wide -> Look.Bar
            window.sidebarFits && (wantsSidebar ?: window.sidebarOpens) -> Look.Sidebar
            else -> Look.Rail
        }
    // A low window has no height for words that large. A reader has them all the same.
    val wordless = window.shape == WindowShape.Low && LocalDensity.current.fontScale > MOST_GROWTH
    InkTabs(
        look,
        isThere = if (look.stays) !covered else atRoot,
        modifier = modifier,
        bar = { Bar(destinations, selected, onSelect, wordless) },
        side = {
            Side(
                look,
                destinations,
                selected,
                onSelect,
                // A phone's tabs have the whole of its side.
                foot = foot.takeIf { look.stays },
                onFoot = onFoot,
                onToggle = { wantsSidebar = look == Look.Rail }.takeIf { window.sidebarFits },
                row = row.takeIf { look == Look.Sidebar },
            )
        },
        row = row,
        content = content,
    )
}

/** What an app's tabs look like. */
internal enum class Look {
    /** At the foot of a phone held upright. */
    Bar,

    /** The same down the side of a phone that lies on its side. */
    SideBar,

    /** Down the side of a wide window. */
    Rail,

    /** The rail with its words beside the drawings, and their headings. */
    Sidebar,
    ;

    /** On the pages over a tab's first one too, as iOS's sidebar does. */
    val stays get() = this == Rail || this == Sidebar
}

/** [InkNavigation] in one [look]: its [bar] or what's at its [side], and the pages, which have one place whichever of them there is. */
@Composable
internal fun InkTabs(
    look: Look,
    isThere: Boolean,
    modifier: Modifier,
    bar: @Composable () -> Unit,
    side: @Composable () -> Unit,
    row: @Composable () -> Unit,
    content: @Composable () -> Unit,
) {
    val systemBar = WindowInsets.navigationBars
    val room = remember(systemBar) { Room(systemBar) }
    val across = look.across()
    val beside = if (isThere) across else 0
    val foot: @Composable () -> Unit = {
        when (look) {
            Look.Bar -> RowOverTheBar(row, bar)
            Look.SideBar, Look.Rail -> RowBesideTheTabs(room, across, row)
            Look.Sidebar -> Unit
        }
    }
    val footIsThere = isThere && look != Look.Sidebar && !keyboardIsUp()
    Layout(
        content = {
            // The snackbar's place ends where the tabs begin, which are clear of a camera there; the pages in it go on under them.
            UndoPlace(sides = if (beside > 0) WindowInsetsSides.End else WindowInsetsSides.Horizontal) {
                CompositionLocalProvider(LocalFrame provides Frame(look, isThere, across, room, foot)) {
                    Layout(content, Modifier.remeasuredWith(room)) { measurables, constraints ->
                        val whole = Constraints.fixed(room.whole.width, room.whole.height)
                        val held = measurables.map { it.measure(whole) }
                        layout(constraints.maxWidth, constraints.maxHeight) {
                            held.forEach { it.placeRelative(-room.beside, 0) }
                        }
                    }
                }
            }
            // Where these come back, what was under the finger was the page's. From one tab to another they stay, and take what they're given.
            val held = Modifier.ignoringSecondTap(isThere, fromTheFirst = false).tellsOfEnter()
            Box(held) { if (footIsThere) foot() }
            Box(held) { if (beside > 0) side() }
        },
        modifier = modifier.clipToBounds().onConsumedWindowInsetsChanged { room.clearedBelow = it },
    ) { (pages, atTheFoot, atTheSide), constraints ->
        val width = constraints.maxWidth - beside
        val shown = atTheFoot.measure(Constraints(width, width, 0, constraints.maxHeight))
        val tabs = atTheSide.measure(Constraints.fixed(beside, constraints.maxHeight))
        room.laidOut(IntSize(constraints.maxWidth, constraints.maxHeight), beside, shown.height)
        val end = maxOf(0, constraints.maxHeight - room.taken(shown.height, this))
        val page = pages.measure(Constraints.fixed(width, end))
        layout(constraints.maxWidth, constraints.maxHeight) {
            page.placeRelative(beside, 0)
            shown.placeRelative(beside, end)
            tabs.placeRelative(0, 0)
        }
    }
}

/**
 * A tab's own first page in an [InkNavigation]'s content: it's where the tabs leave off, beside them and over what's at the foot. What's
 * inside [content] is told so: a page that pads for the window's insets (`safeDrawing`, `ime`) ends at the bars, or at a keyboard that
 * comes up higher than them, and one that goes by [LocalPaneWidth] has what's left beside them.
 *
 * With another page over it a bar is away, and it keeps that room all the same, so it's where it will be when the bar is back: as the
 * other page opens, and under a finger that draws that page back.
 */
@Composable
fun TabPage(content: @Composable () -> Unit) {
    val frame = LocalFrame.current ?: return content()
    ClearOfTheTabs(frame, frame.across, overTheFoot = frame.look != Look.Sidebar, content)
}

/**
 * A page over a tab's own first one: beside a rail or a sidebar, which stay, and over what's at the foot there. Where there's a bar, which
 * is away then, it has the whole window. It's to be around the page at every size, so that one that folds or turns finds it as it was.
 */
@Composable
fun SubPage(content: @Composable () -> Unit) {
    val frame = LocalFrame.current ?: return content()
    ClearOfTheTabs(frame, if (frame.look.stays) frame.across else 0, overTheFoot = frame.look == Look.Rail, content)
}

/**
 * [across] is how much the tabs take at the side, in pixels. While what's at the foot is away, it's here for its height alone, laid out and
 * never placed: how high it would be is nowhere else to be had. It may not have been there yet, on a launch that opened another page, or
 * the row has come or gone since.
 */
@Composable
private fun ClearOfTheTabs(
    frame: Frame,
    across: Int,
    overTheFoot: Boolean,
    content: @Composable () -> Unit,
) {
    val density = LocalDensity.current
    var taken by remember { mutableIntStateOf(0) }
    val beside = with(density) { across.toDp() }
    val kept = remember(density, beside) { TakenByTabs(beside) { with(density) { taken.toDp() } } }
    val pane = paneWidth(LocalWindow.current.width - beside, density)
    Layout(
        content = {
            Box(Modifier.consumeWindowInsets(kept)) {
                CompositionLocalProvider(LocalPaneWidth provides pane, content = content)
            }
            if (overTheFoot && !frame.isThere) Box(Modifier.clearAndSetSemantics {}) { frame.foot() }
        },
        modifier = Modifier.remeasuredWith(frame.room),
    ) { measurables, constraints ->
        val width = constraints.maxWidth - across
        val away = measurables.getOrNull(1)?.measure(Constraints(width, width, 0, constraints.maxHeight))
        val under = if (overTheFoot) frame.room.taken(away?.height ?: frame.room.foot, this) else 0
        // Not read back here: what's laid out by a state is laid out again when it changes.
        taken = under
        val page = measurables[0].measure(Constraints.fixed(width, maxOf(0, constraints.maxHeight - under)))
        layout(constraints.maxWidth, constraints.maxHeight) { page.placeRelative(across, 0) }
    }
}

/** What an [InkNavigation] tells the pages in it: its look, whether its tabs are there, how wide they are at the side, and what's at the foot. */
private data class Frame(
    val look: Look,
    val isThere: Boolean,
    val across: Int,
    val room: Room,
    val foot: @Composable () -> Unit,
)

private val LocalFrame = compositionLocalOf<Frame?> { null }

/**
 * The room an [InkNavigation] has and what its tabs take of it, as it was last laid out. The pages are inside things that have the same size
 * whatever the tabs do, so nothing would measure them again as these change, and a state that's written while laying out is heard of a
 * frame later. So they're asked here, and it's all one frame.
 */
private class Room(
    private val systemBar: WindowInsets,
) {
    private val pages = mutableSetOf<LayoutModifierNode>()

    /** What something under the whole, the message of what couldn't be saved, keeps clear of. */
    var clearedBelow by mutableStateOf(WindowInsets())

    var whole = IntSize.Zero
        private set

    /** What's taken now at the side, and by what's at the foot. */
    var beside = 0
        private set

    var foot = 0
        private set

    fun laidOut(
        whole: IntSize,
        beside: Int,
        foot: Int,
    ) {
        if (whole == this.whole && beside == this.beside && foot == this.foot) return
        this.whole = whole
        this.beside = beside
        this.foot = foot
        pages.forEach { it.invalidateMeasurement() }
    }

    /**
     * What a foot of [height] takes of the page's room. What's under it keeps clear of the keyboard itself, and lifts it with it. The page
     * stays where it is until the keyboard has come as far as the foot's top, as it does with nothing under it, and it goes down past the
     * window's own foot, where it's clipped.
     */
    fun taken(
        height: Int,
        density: Density,
    ): Int {
        val lifted = maxOf(0, clearedBelow.getBottom(density) - systemBar.getBottom(density))
        return maxOf(0, height - lifted)
    }

    /** How much of the system's bar is under what's lowest here, which goes down behind it: nothing with a message under the whole. */
    fun under(density: Density): Int = maxOf(0, systemBar.getBottom(density) - clearedBelow.getBottom(density))

    fun add(page: LayoutModifierNode) {
        pages += page
    }

    fun remove(page: LayoutModifierNode) {
        pages -= page
    }
}

private fun Modifier.remeasuredWith(room: Room) = this then RemeasuredWith(room)

private data class RemeasuredWith(
    val room: Room,
) : ModifierNodeElement<RemeasuredNode>() {
    override fun create() = RemeasuredNode(room)

    override fun update(node: RemeasuredNode) = node.follow(room)

    override fun InspectorInfo.inspectableProperties() {
        name = "remeasuredWith"
    }
}

private class RemeasuredNode(
    private var room: Room,
) : Modifier.Node(),
    LayoutModifierNode {
    override fun onAttach() = room.add(this)

    override fun onDetach() = room.remove(this)

    fun follow(other: Room) {
        room.remove(this)
        room = other
        room.add(this)
    }

    override fun MeasureScope.measure(
        measurable: Measurable,
        constraints: Constraints,
    ): MeasureResult {
        val held = measurable.measure(constraints)
        return layout(held.width, held.height) { held.place(0, 0) }
    }
}

/** The app's [row] and the [bar] under it. The row is beside the system's buttons where they're at the side, and its ground goes under them. */
@Composable
private fun RowOverTheBar(
    row: @Composable () -> Unit,
    bar: @Composable () -> Unit,
) {
    Column {
        Box(
            Modifier
                .fillMaxWidth()
                .ground()
                .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Horizontal)),
        ) { row() }
        bar()
    }
}

/** The app's [row] by itself at the foot of the page. Its ground goes on down behind the system's bar, and without a row there's none. */
@Composable
private fun RowBesideTheTabs(
    room: Room,
    across: Int,
    row: @Composable () -> Unit,
) {
    val density = LocalDensity.current
    val kept = remember(density, across) { TakenByTabs(with(density) { across.toDp() }) { 0.dp } }
    val sides = WindowInsets.safeDrawing.only(WindowInsetsSides.Horizontal)
    Layout(
        content = {
            Box(Modifier.ground())
            Box(Modifier.consumeWindowInsets(kept).windowInsetsPadding(sides)) { row() }
        },
    ) { (ground, row), constraints ->
        val held = row.measure(constraints.copy(minHeight = 0))
        val height = if (held.height == 0) 0 else held.height + room.under(this)
        val behind = ground.measure(Constraints.fixed(held.width, height))
        layout(held.width, height) {
            behind.place(0, 0)
            held.place(0, 0)
        }
    }
}

/** What the tabs stand on. A page on its way out can be under it, and a touch there that's on none of them isn't for that. */
@Composable
private fun Modifier.ground() = background(Ink.surface.resolve()).pointerInput(Unit) {}

/**
 * On each tab, whether or not it's the one that's [shown]. The first of two quick taps shows the tab with the page that was left open on it,
 * and the second would close that. It's held back on that tab alone: one on another, or on the one just left, is meant.
 */
private fun Modifier.leavesItsPageOpen(shown: Boolean) = ignoringSecondTap(shown, fromTheFirst = false, holds = shown)

@Composable
internal fun Bar(
    destinations: List<InkDestination>,
    selected: Int,
    onSelect: (Int) -> Unit,
    wordless: Boolean,
) {
    val accent = LocalAccent.current.resolve()
    val ink = Ink.text.resolve()
    val edge = Ink.hairline.resolve()
    val colors =
        NavigationBarItemDefaults.colors(
            selectedIconColor = accent,
            selectedTextColor = accent,
            indicatorColor = Ink.track.resolve(),
            unselectedIconColor = ink,
            unselectedTextColor = ink,
        )
    // Four on the narrowest phone get to about half again.
    val fit = rememberOneSize(destinations.map { it.label }, LABEL_SIZE)
    NavigationBar(
        // A card scrolled down to the bar is its own colour, so a line parts them.
        Modifier.drawWithContent {
            drawContent()
            drawRect(edge, size = Size(size.width, 1.dp.toPx()))
        },
        containerColor = Ink.surface.resolve(),
        windowInsets = NavigationBarDefaults.windowInsets.add(BAR_ENDS),
    ) {
        destinations.forEachIndexed { index, place ->
            val on = index == selected
            NavigationBarItem(
                selected = on,
                onClick = { onSelect(index) },
                icon = { Mark(place, spoken = wordless) },
                modifier = Modifier.leavesItsPageOpen(on).testTag(place.tag),
                label = if (wordless) null else ({ Word(place.label, on, LocalContentColor.current, LABEL_SIZE, fit) }),
                colors = colors,
            )
        }
    }
}

/** The tabs down the side, in the [look] of a phone's, of a rail or of a sidebar, which has the app's [row] at its end. */
@Composable
private fun Side(
    look: Look,
    destinations: List<InkDestination>,
    selected: Int,
    onSelect: (Int) -> Unit,
    foot: InkDestination?,
    onFoot: () -> Unit,
    onToggle: (() -> Unit)?,
    row: (@Composable () -> Unit)?,
) {
    val edge = Ink.hairline.resolve()
    val scroll = rememberScrollState()
    val shown = remember { BringIntoViewRequester() }
    LaunchedEffect(selected, look) {
        // Again in a window that has become lower, which the layout says.
        snapshotFlow { scroll.viewportSize to scroll.maxValue }.collect { shown.bringIntoView() }
    }
    val fit = rememberOneSize((destinations + listOfNotNull(foot)).map { it.label }, narrowLabel())
    Column(
        Modifier
            .fillMaxSize()
            // A reader has all of it before the page, the row at its end too, which would be read after what's higher up there.
            .semantics { isTraversalGroup = true }
            .drawWithContent {
                drawContent()
                val line = 1.dp.toPx()
                val left = if (layoutDirection == LayoutDirection.Ltr) size.width - line else 0f
                drawRect(edge, Offset(left, 0f), Size(line, size.height))
            }.ground()
            // The button that makes one of the other is where it was, and would have the second of two taps make it back.
            .ignoringSecondTap(look, fromTheFirst = false)
            .windowInsetsPadding(edges().only(WindowInsetsSides.Start + WindowInsetsSides.Vertical))
            // What's at the window's far end is the page's to clear, and not the row's.
            .consumeWindowInsets(WindowInsets.safeDrawing),
    ) {
        Column(
            Modifier.weight(1f).pageScroll(scroll).padding(vertical = 8.dp),
            verticalArrangement = if (look == Look.SideBar) Arrangement.Center else Arrangement.SpaceBetween,
        ) {
            Column {
                onToggle?.let { Toggle(opens = look == Look.Rail, it) }
                Column(Modifier.selectableGroup(), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    destinations.forEachIndexed { index, place ->
                        val on = index == selected
                        val held = Modifier.leavesItsPageOpen(on)
                        val tab = if (on) held.bringIntoViewRequester(shown) else held
                        if (look == Look.Sidebar) {
                            val before = destinations.getOrNull(index - 1)?.section
                            if (place.section != null && place.section != before) Heading(place.section)
                            Item(place, on, tab) { onSelect(index) }
                        } else {
                            NarrowItem(place, on, fit, tab) { onSelect(index) }
                        }
                    }
                }
            }
            foot?.let {
                val apart = Modifier.padding(top = 8.dp)
                if (look == Look.Sidebar) Item(it, null, apart, onFoot) else NarrowItem(it, null, fit, apart, onFoot)
            }
        }
        row?.invoke()
    }
}

/** What turns a rail into a sidebar and back. It's at one place in both. */
@Composable
private fun Toggle(
    opens: Boolean,
    onToggle: () -> Unit,
) {
    IconButton(onToggle, Modifier.padding(start = 16.dp, bottom = 8.dp).testTag("nav.sidebar")) {
        Icon(
            painterResource(R.drawable.ic_sidebar),
            stringResource(if (opens) R.string.nav_show_sidebar else R.string.nav_hide_sidebar),
            Modifier.size(24.dp),
            tint = Ink.text.resolve(),
        )
    }
}

@Composable
private fun Heading(section: String) =
    Eyebrow(section, Modifier.padding(start = 28.dp, end = 16.dp, top = 16.dp, bottom = 4.dp).semantics { heading() })

/** A place down the side with its word under its drawing. [isShown] is null for one that's no tab. */
@Composable
private fun NarrowItem(
    place: InkDestination,
    isShown: Boolean?,
    fit: TextAutoSize,
    modifier: Modifier,
    onClick: () -> Unit,
) {
    val on = isShown == true
    val colour = colour(on)
    Column(
        modifier
            .fillMaxWidth()
            .testTag(place.tag)
            .pressed(isShown, onClick)
            .heightIn(min = 56.dp)
            .padding(horizontal = 4.dp, vertical = 2.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(4.dp, Alignment.CenterVertically),
    ) {
        Box(Modifier.size(56.dp, 32.dp).mark(on), contentAlignment = Alignment.Center) { Mark(place, tint = colour) }
        Word(place.label, on, colour, narrowLabel(), fit)
    }
}

/** A place in a sidebar, its word beside its drawing. The longest go on to a second line. */
@Composable
private fun Item(
    place: InkDestination,
    isShown: Boolean?,
    modifier: Modifier,
    onClick: () -> Unit,
) {
    val on = isShown == true
    val colour = colour(on)
    Row(
        modifier
            .padding(horizontal = 12.dp)
            .fillMaxWidth()
            .testTag(place.tag)
            .mark(on)
            .pressed(isShown, onClick)
            .heightIn(min = 48.dp)
            .padding(horizontal = 16.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Mark(place, tint = colour)
        BasicText(place.label, style = labelStyle(on, colour, 16.sp))
    }
}

@Composable
private fun colour(on: Boolean): Color = if (on) LocalAccent.current.resolve() else Ink.text.resolve()

/** The mark behind the one shown. */
@Composable
private fun Modifier.mark(on: Boolean): Modifier =
    clip(CircleShape).then(if (on) Modifier.background(Ink.track.resolve()) else Modifier)

private fun Modifier.pressed(
    isShown: Boolean?,
    onClick: () -> Unit,
): Modifier =
    if (isShown == null) {
        clickable(role = Role.Button, onClick = onClick)
    } else {
        selectable(isShown, role = Role.Tab, onClick = onClick)
    }

@Composable
private fun Mark(
    place: InkDestination,
    spoken: Boolean = false,
    tint: Color = LocalContentColor.current,
) = Icon(painterResource(place.icon), place.label.takeIf { spoken }, Modifier.size(24.dp), tint)

@Composable
private fun Word(
    word: String,
    on: Boolean,
    colour: Color,
    size: TextUnit,
    fit: TextAutoSize,
) {
    val style = labelStyle(on, colour, size).copy(textAlign = TextAlign.Center)
    BasicText(word, style = style, maxLines = 1, autoSize = fit)
}

private fun labelStyle(
    on: Boolean,
    colour: Color,
    size: TextUnit,
) = TextStyle(fontSize = size, fontWeight = if (on) FontWeight.Bold else FontWeight.Medium, color = colour)

/** One size for all of [words]. They're bold in it, as the one shown is, so that none changes size as it's picked. */
@Composable
private fun rememberOneSize(
    words: List<String>,
    size: TextUnit,
) = rememberFitTogether(words, TextStyle(fontSize = size, fontWeight = FontWeight.Bold))

/** The size of a word under its drawing at the side, which is no wider at a larger text. */
@Composable
private fun narrowLabel(): TextUnit =
    with(LocalDensity.current) { minOf(LABEL_SIZE.toDp(), LABEL_SIZE.value.dp * MOST_GROWTH).toSp() }

/** What the tabs take at the side in this look, with the system's buttons or the camera there, in pixels. */
@Composable
private fun Look.across(): Int {
    val density = LocalDensity.current
    val direction = LocalLayoutDirection.current
    val width =
        when (this) {
            Look.Bar -> return 0
            Look.SideBar, Look.Rail -> 80.dp
            Look.Sidebar -> 240.dp + 60.dp * (density.fontScale - 1).coerceIn(0f, 1f)
        }
    val start =
        if (direction == LayoutDirection.Ltr) {
            edges().getLeft(density, direction)
        } else {
            edges().getRight(density, direction)
        }
    return with(density) { width.roundToPx() } + start
}

/** What the system has at the window's edges but for the keyboard: that goes over what's at the side. */
@Composable
private fun edges(): WindowInsets = WindowInsets.systemBars.union(WindowInsets.displayCutout)

private val LABEL_SIZE = 12.sp

/** A word under a drawing at the side is as much as this times its usual size. */
private const val MOST_GROWTH = 1.3f

/** As much at the bar's ends as Material has between its tabs. It has none there, and the last word would end at the screen's edge. */
private val BAR_ENDS = WindowInsets(left = 8.dp, right = 8.dp)

/**
 * Whether the keyboard is all the way up: not on its way there, nor on its way down, which begins with where it's headed.
 * (`isImeVisible` stays true until the last of it has gone.) Only that is read here, not each frame of the way.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun keyboardIsUp(): Boolean {
    val now = WindowInsets.ime
    val headed = WindowInsets.imeAnimationTarget
    val density = LocalDensity.current
    val up by remember(now, headed, density) {
        derivedStateOf { headed.getBottom(density).let { it > 0 && now.getBottom(density) >= it } }
    }
    return up
}

/** What the tabs take, as padding: the [bottom] is read as it's needed, so what reads it as it's laid out has it as it is then. */
private class TakenByTabs(
    private val start: Dp,
    private val bottom: () -> Dp,
) : PaddingValues {
    override fun calculateLeftPadding(layoutDirection: LayoutDirection) =
        if (layoutDirection == LayoutDirection.Ltr) start else 0.dp

    override fun calculateTopPadding() = 0.dp

    override fun calculateRightPadding(layoutDirection: LayoutDirection) =
        if (layoutDirection == LayoutDirection.Rtl) start else 0.dp

    override fun calculateBottomPadding() = bottom()
}
