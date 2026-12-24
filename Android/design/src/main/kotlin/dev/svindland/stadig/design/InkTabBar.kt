package dev.svindland.stadig.design

import androidx.annotation.DrawableRes
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.imeAnimationTarget
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.onConsumedWindowInsetsChanged
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.foundation.text.modifiers.TextAutoSizeLayoutScope
import androidx.compose.material3.Icon
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.NavigationBarItemDefaults
import androidx.compose.runtime.Composable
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
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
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
 * An app's tabs under its [content], at every width. [onSelect] is called for the tab already shown too, which is how an app goes
 * back to that tab's root. The one shown has a mark behind its icon and a bolder word as well as the accent, since a colour alone
 * says nothing to someone who doesn't see it.
 *
 * While the bar is there it keeps clear of the system's, and what's inside [content] is told so: a page that pads for the window's
 * insets (`safeDrawing`, `ime`) ends at the bar, or at a keyboard that comes up higher than it. With [visible] false the page has the
 * bar's room and pads for the system's bar itself. It goes and comes back at once, with no motion of its own, so a page moves once.
 *
 * An app hides it on a page that isn't a tab's root, and while [keyboardIsUp]. The bar then stays for the keyboard to slide over, and
 * is gone once that's up: taken away before it, the foot of the page would drop to the window's edge and come up again.
 */
@Composable
fun InkTabBar(
    tabs: List<InkTab>,
    selected: Int,
    onSelect: (Int) -> Unit,
    visible: Boolean,
    modifier: Modifier = Modifier,
    content: @Composable () -> Unit,
) {
    val rising = keyboardIsRising()
    var there by remember { mutableStateOf(visible) }
    if (visible) {
        there = true
    } else if (!rising) {
        there = false
    }

    // What the bar takes of the page's room, worked out as they are laid out: the bar first, so the page is never a frame behind it.
    var taken by remember { mutableIntStateOf(0) }
    val density = LocalDensity.current
    val underThePage = remember(density) { BottomPadding { with(density) { taken.toDp() } } }
    var clearedBelow by remember { mutableStateOf(WindowInsets()) }
    val systemBar = WindowInsets.navigationBars
    Layout(
        content = {
            Box(Modifier.consumeWindowInsets(underThePage)) { content() }
            if (there) Bar(tabs, selected, onSelect)
        },
        modifier = modifier.clipToBounds().onConsumedWindowInsetsChanged { clearedBelow = it },
    ) { measurables, constraints ->
        val bar = measurables.getOrNull(1)?.measure(constraints.copy(minHeight = 0))
        // Something under all this (the message of what couldn't be saved) keeps clear of the keyboard itself, and lifts the bar with
        // it. The page stays where it is until the keyboard has come as far as the bar's top, as it does with nothing under it, and
        // the bar goes down past the foot, where it's clipped.
        val lifted = maxOf(0, clearedBelow.getBottom(this) - systemBar.getBottom(this))
        val room = maxOf(0, (bar?.height ?: 0) - lifted)
        taken = room
        val height = maxOf(0, constraints.maxHeight - room)
        val page = measurables[0].measure(Constraints.fixed(constraints.maxWidth, height))
        layout(constraints.maxWidth, constraints.maxHeight) {
            page.place(0, 0)
            bar?.place(0, height)
        }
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
 * Whether the keyboard is up or on its way, for an app's `visible`. It goes by where the keyboard is headed: `isImeVisible` stays true
 * until the last of it has gone, and a bar that came back only then would push up a page that had just come down.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun keyboardIsUp(): Boolean = WindowInsets.imeAnimationTarget.getBottom(LocalDensity.current) > 0

/** Whether the keyboard is coming up, and isn't there yet. Only that is read here, not each frame of the way. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun keyboardIsRising(): Boolean {
    val now = WindowInsets.ime
    val target = WindowInsets.imeAnimationTarget
    val density = LocalDensity.current
    val rising by remember(now, target, density) {
        derivedStateOf { now.getBottom(density) < target.getBottom(density) }
    }
    return rising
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
