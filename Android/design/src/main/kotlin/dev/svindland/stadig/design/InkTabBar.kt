package dev.svindland.stadig.design

import androidx.annotation.DrawableRes
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.add
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.imeAnimationTarget
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.onConsumedWindowInsetsChanged
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.foundation.text.modifiers.TextAutoSizeLayoutScope
import androidx.compose.material3.Icon
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarDefaults
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.NavigationBarItemDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Size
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
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

/** One of the bar's tabs: its word, the drawing over it (black, for the bar to tint) and its test tag. */
data class InkTab(
    val label: String,
    @DrawableRes val icon: Int,
    val testTag: String,
)

/**
 * An app's tabs at the foot of its [pages], at every width, with [row] over them. [onSelect] is called for the tab already shown too,
 * which is how an app goes back to that tab's root. The one shown has a mark behind its icon and a bolder word as well as the accent,
 * since a colour alone says nothing to someone who doesn't see it.
 *
 * They're there [atRoot], where the page is a tab's own first one, and an app takes them away on a page pushed over that. They come and
 * go at once, with no motion of their own, over whatever is moving. [pages] has the whole room all the while, so a page over the tabs
 * keeps its size as it opens and closes and pads for the system's bar itself; a tab's own first page goes in a [TabPage], which keeps
 * clear of the bars:
 *
 *     InkTabBar(tabs, selected, onSelect, atRoot, row = { SessionBar() }) {
 *         NavDisplay(entryProvider { entry<Today> { TabPage { TodayPage() } }; entry<Summary> { SummaryPage() } })
 *     }
 *
 * [row] is whatever an app has to say on each of its tabs, a session that's running; it may be nothing, and come, go and change its height
 * as it likes. It's clear of the system's bars at the sides, on the tabs' ground. It's made only while a tab's page is in sight, and anew
 * each time, so what it shows is held outside it and has to be there from the first: an answer it waited for would move the page's foot.
 *
 * Both are away while the keyboard is up, too, and that is their own doing. They stay for the keyboard to slide over, and are back as soon
 * as that starts down: taken away before the one, or brought back after the other, they would have the foot of the page move twice.
 */
@Composable
fun InkTabBar(
    tabs: List<InkTab>,
    selected: Int,
    onSelect: (Int) -> Unit,
    atRoot: Boolean,
    modifier: Modifier = Modifier,
    row: @Composable () -> Unit,
    pages: @Composable () -> Unit,
) {
    val there = atRoot && !keyboardIsUp()
    val systemBar = WindowInsets.navigationBars
    val room = remember(systemBar) { BarsRoom(systemBar) }
    val bars: @Composable () -> Unit = { Bars(tabs, selected, onSelect, row) }
    Layout(
        content = {
            // The snackbar's place ends where the bars begin; the pages in it go on under them.
            UndoPlace {
                CompositionLocalProvider(LocalTabBars provides TabBars(atRoot, room, bars)) {
                    Layout(pages, Modifier.remeasuredWith(room)) { measurables, constraints ->
                        val whole = Constraints.fixed(constraints.maxWidth, room.whole)
                        val held = measurables.map { it.measure(whole) }
                        layout(constraints.maxWidth, constraints.maxHeight) { held.forEach { it.place(0, 0) } }
                    }
                }
            }
            if (there) bars()
        },
        modifier = modifier.clipToBounds().onConsumedWindowInsetsChanged { room.clearedBelow = it },
    ) { measurables, constraints ->
        val shown = measurables.getOrNull(1)?.measure(constraints.copy(minHeight = 0))
        val height = shown?.height ?: 0
        room.laidOut(constraints.maxHeight, height)
        val foot = maxOf(0, constraints.maxHeight - room.taken(height, this))
        val page = measurables[0].measure(Constraints.fixed(constraints.maxWidth, foot))
        layout(constraints.maxWidth, constraints.maxHeight) {
            page.place(0, 0)
            shown?.place(0, foot)
        }
    }
}

/** As the other, for an app whose pages aren't in [TabPage]s yet: all of [content] ends at the bar, pages on their way out too. */
@Composable
fun InkTabBar(
    tabs: List<InkTab>,
    selected: Int,
    onSelect: (Int) -> Unit,
    atRoot: Boolean,
    modifier: Modifier = Modifier,
    content: @Composable () -> Unit,
) = InkTabBar(tabs, selected, onSelect, atRoot, modifier, row = {}) {
    ClearOfTheBars(whileAway = null) {
        // A page in a [TabPage] already has nothing more to keep clear of.
        CompositionLocalProvider(LocalTabBars provides null, content = content)
    }
}

/**
 * A tab's own first page in an [InkTabBar]'s pages: it ends where the bars begin. What's inside [content] is told so: a page that pads for
 * the window's insets (`safeDrawing`, `ime`) ends at the bars, or at a keyboard that comes up higher than them.
 *
 * With another page over it the bars are away, and it keeps their room all the same, so it's where it will be when they're back: as the
 * other page opens, and under a finger that draws that page back.
 */
@Composable
fun TabPage(content: @Composable () -> Unit) {
    val bars = LocalTabBars.current
    ClearOfTheBars(whileAway = bars?.content.takeIf { bars?.atRoot == false }, content)
}

/**
 * [whileAway] is the bars for their height alone, laid out and never placed: how high they'd be is nowhere else to be had. They may not
 * have been there yet, on a launch that opened another page, or the row has come or gone since.
 */
@Composable
private fun ClearOfTheBars(
    whileAway: (@Composable () -> Unit)?,
    content: @Composable () -> Unit,
) {
    val bars = LocalTabBars.current ?: return content()
    val density = LocalDensity.current
    var taken by remember { mutableIntStateOf(0) }
    val underThePage = remember(density) { BottomPadding { with(density) { taken.toDp() } } }
    Layout(
        content = {
            Box(Modifier.consumeWindowInsets(underThePage)) { content() }
            if (whileAway != null) Box(Modifier.clearAndSetSemantics {}) { whileAway() }
        },
        modifier = Modifier.remeasuredWith(bars.room),
    ) { measurables, constraints ->
        val away = measurables.getOrNull(1)?.measure(constraints.copy(minHeight = 0))
        val under = bars.room.taken(away?.height ?: bars.room.bars, this)
        // Not read back here: what's laid out by a state is laid out again when it changes.
        taken = under
        val foot = maxOf(0, constraints.maxHeight - under)
        val page = measurables[0].measure(Constraints.fixed(constraints.maxWidth, foot))
        layout(constraints.maxWidth, constraints.maxHeight) { page.place(0, 0) }
    }
}

/** What an [InkTabBar] tells the pages in it: whether its bars are there, their room, and the bars themselves. */
private data class TabBars(
    val atRoot: Boolean,
    val room: BarsRoom,
    val content: @Composable () -> Unit,
)

private val LocalTabBars = compositionLocalOf<TabBars?> { null }

/**
 * The room an [InkTabBar] has and what its bars take of it, as it was last laid out. The pages are inside things that have the same size
 * whatever the bars do, so nothing would measure them again as these change, and a state that's written while laying out is heard of a
 * frame later. So they're asked here, and it's all one frame.
 */
private class BarsRoom(
    private val systemBar: WindowInsets,
) {
    private val pages = mutableSetOf<LayoutModifierNode>()

    /** What something under the whole, the message of what couldn't be saved, keeps clear of. */
    var clearedBelow by mutableStateOf(WindowInsets())

    var whole = 0
        private set

    var bars = 0
        private set

    fun laidOut(
        whole: Int,
        bars: Int,
    ) {
        if (whole == this.whole && bars == this.bars) return
        this.whole = whole
        this.bars = bars
        pages.forEach { it.invalidateMeasurement() }
    }

    /**
     * What bars of [height] take of the page's room. What's under them keeps clear of the keyboard itself, and lifts them with it. The page
     * stays where it is until the keyboard has come as far as the bars' top, as it does with nothing under them, and they go down past
     * the foot, where they're clipped.
     */
    fun taken(
        height: Int,
        density: Density,
    ): Int {
        val lifted = maxOf(0, clearedBelow.getBottom(density) - systemBar.getBottom(density))
        return maxOf(0, height - lifted)
    }

    fun add(page: LayoutModifierNode) {
        pages += page
    }

    fun remove(page: LayoutModifierNode) {
        pages -= page
    }
}

private fun Modifier.remeasuredWith(room: BarsRoom) = this then RemeasuredWith(room)

private data class RemeasuredWith(
    val room: BarsRoom,
) : ModifierNodeElement<RemeasuredNode>() {
    override fun create() = RemeasuredNode(room)

    override fun update(node: RemeasuredNode) = node.follow(room)

    override fun InspectorInfo.inspectableProperties() {
        name = "remeasuredWith"
    }
}

private class RemeasuredNode(
    private var room: BarsRoom,
) : Modifier.Node(),
    LayoutModifierNode {
    override fun onAttach() = room.add(this)

    override fun onDetach() = room.remove(this)

    fun follow(other: BarsRoom) {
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

/** The app's [row] and the tabs under it. The row is beside the system's buttons where they're at the side, and its ground goes under them. */
@Composable
private fun Bars(
    tabs: List<InkTab>,
    selected: Int,
    onSelect: (Int) -> Unit,
    row: @Composable () -> Unit,
) {
    Column {
        Box(
            Modifier
                .fillMaxWidth()
                .background(Ink.surface.resolve())
                // A page on its way out can be under it, and a touch beside the row isn't for that.
                .pointerInput(Unit) {}
                .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Horizontal)),
        ) { row() }
        Bar(tabs, selected, onSelect)
    }
}

@Composable
private fun Bar(
    tabs: List<InkTab>,
    selected: Int,
    onSelect: (Int) -> Unit,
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
    val measurer = rememberTextMeasurer()
    val fit = remember(tabs, measurer) { FitTogether(tabs.map { it.label }, measurer) }
    NavigationBar(
        // A card scrolled down to the bar is its own colour, so a line parts them.
        Modifier.drawWithContent {
            drawContent()
            drawRect(edge, size = Size(size.width, 1.dp.toPx()))
        },
        containerColor = Ink.surface.resolve(),
        windowInsets = NavigationBarDefaults.windowInsets.add(BAR_ENDS),
    ) {
        tabs.forEachIndexed { index, tab ->
            val on = index == selected
            NavigationBarItem(
                selected = on,
                onClick = { onSelect(index) },
                icon = { Icon(painterResource(tab.icon), contentDescription = null, Modifier.size(24.dp)) },
                modifier = Modifier.testTag(tab.testTag),
                label = {
                    BasicText(
                        tab.label,
                        style =
                            TextStyle(
                                fontSize = LABEL_SIZE,
                                fontWeight = if (on) FontWeight.Bold else FontWeight.Medium,
                                color = LocalContentColor.current,
                                textAlign = TextAlign.Center,
                            ),
                        maxLines = 1,
                        autoSize = fit,
                    )
                },
                colors = colors,
            )
        }
    }
}

private val LABEL_SIZE = 12.sp

/** As much at the bar's ends as Material has between its tabs. It has none there, and the last word would end at the screen's edge. */
private val BAR_ENDS = WindowInsets(left = 8.dp, right = 8.dp)

/**
 * The size of the bar's words: they grow with the text size until the longest is as wide as its tab, and all stop there, so that they
 * stay whole, on one line and of one size. (Four on the narrowest phone get to about half again.) The words are measured bold, as the
 * one shown is, so none changes size as it's picked. They are measured here, since a text's own `performLayout` lays out that text
 * whichever it's given.
 */
private class FitTogether(
    private val words: List<String>,
    private val measurer: TextMeasurer,
) : TextAutoSize {
    override fun TextAutoSizeLayoutScope.getFontSize(
        constraints: Constraints,
        text: AnnotatedString,
    ): TextUnit {
        val widest = widest(LABEL_SIZE, this)
        if (widest <= constraints.maxWidth) return LABEL_SIZE
        var pixels = LABEL_SIZE.toPx() * constraints.maxWidth / widest
        // Letters are placed on whole pixels, so a word's width isn't quite its size's.
        while (pixels > 1 && widest(pixels.toSp(), this) > constraints.maxWidth) pixels -= 0.5f
        return pixels.toSp()
    }

    private fun widest(
        size: TextUnit,
        density: Density,
    ): Int {
        val style = TextStyle(fontSize = size, fontWeight = FontWeight.Bold)
        return words.maxOf { measurer.measure(it, style, maxLines = 1, density = density).size.width }
    }

    override fun equals(other: Any?) = other is FitTogether && other.words == words && other.measurer == measurer

    override fun hashCode() = 31 * words.hashCode() + measurer.hashCode()
}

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

/** Padding at the bottom alone, read as it's needed, so what reads it as it's laid out has it as it is then. */
private class BottomPadding(
    private val bottom: () -> Dp,
) : PaddingValues {
    override fun calculateLeftPadding(layoutDirection: LayoutDirection) = 0.dp

    override fun calculateTopPadding() = 0.dp

    override fun calculateRightPadding(layoutDirection: LayoutDirection) = 0.dp

    override fun calculateBottomPadding() = bottom()
}
