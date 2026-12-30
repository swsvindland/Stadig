package dev.svindland.stadig.design

import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.ProvidableCompositionLocal
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.runtime.compositionLocalWithComputedDefaultOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.DpRect
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.window.layout.DisplayFeature
import androidx.window.layout.FoldingFeature
import androidx.window.layout.WindowInfoTracker
import androidx.window.layout.WindowMetricsCalculator
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.flow.map

// The one place that reads the size and the fold of the window an app has. Every layout goes by this and nothing else: never by what the
// device is, or which way it's held, since a window changes while the app runs. OneReadingOfTheWindowTest holds the sources to it.

/** What a window has room for, by its size alone. */
enum class WindowShape {
    /** A phone held upright: the phone's design, with its tabs at the foot. */
    Narrow,

    /** Hardly any height: a phone on its side, or half of one. The phone's design, with what's pinned at the foot beside the page. */
    Low,

    /** An unfolded phone, a tablet or a desktop's window: the iPad's design and the Mac's. */
    Wide,
}

/** Too little height goes first: by its width alone, a phone on its side would be a small tablet. */
fun windowShape(
    width: Dp,
    height: Dp,
): WindowShape =
    when {
        height < LOW -> WindowShape.Low
        width < WIDE -> WindowShape.Narrow
        else -> WindowShape.Wide
    }

/** The app's window: its size, what that has room for, and the [fold] across it, if there is one. */
@Immutable
data class Window(
    val width: Dp,
    val height: Dp,
    val shape: WindowShape,
    val fold: Fold?,
) {
    /** Whether the tabs go down its side. With little across as well, as in a phone's split screen, that would take too much from the page. */
    val sideBar: Boolean get() = shape == WindowShape.Low && width >= WIDE

    /** Whether there's room for the sidebar, and so for a button that opens it. */
    val sidebarFits: Boolean get() = shape == WindowShape.Wide && width >= SIDEBAR

    /** Whether it's open by itself, for whoever hasn't said. */
    val sidebarOpens: Boolean get() = shape == WindowShape.Wide && width >= OPEN_SIDEBAR
}

/** How a phone with a hinge stands: like a laptop, with the hinge across, or like a book, with it upright. */
enum class Posture { Tabletop, Book }

/**
 * Where the window folds, from its own corner. It has a [posture] while it's half open, and one that's always in two parts has too, with
 * a gap between its screens: nothing is to be laid across it then ([separating]). Opened flat, a fold is only a line in the glass.
 */
@Immutable
data class Fold(
    val bounds: DpRect,
    val posture: Posture?,
    val separating: Boolean,
)

/**
 * The app's window, the same in a sheet or a dialog, which would know its size but not where it folds. [ProvideWindow] at the root gives
 * it. Without that, as where a test shows a page alone, it's read where it's asked for, and has no fold.
 */
val LocalWindow: ProvidableCompositionLocal<Window> =
    compositionLocalWithComputedDefaultOf {
        window(LocalWindowInfo.currentValue.containerSize, LocalDensity.currentValue, emptyList())
    }

/**
 * How much there is across for a page: what's left beside the tabs and an inspector, which give it, and without any the whole window. It's
 * divided by the text's scale, if that's over 1: at twice the size words need twice the room.
 */
val LocalPaneWidth: ProvidableCompositionLocal<Dp> =
    compositionLocalWithComputedDefaultOf { paneWidth(LocalWindow.currentValue.width, LocalDensity.currentValue) }

/** What [width] is worth to a page, as [LocalPaneWidth] has it. */
fun paneWidth(
    width: Dp,
    density: Density,
): Dp = width / density.fontScale.coerceAtLeast(1f)

/** Whether the page has room for what takes [columns] across. */
@Composable
@ReadOnlyComposable
fun lookAtLeast(columns: Dp): Boolean = LocalPaneWidth.current >= columns

/**
 * Reads the window for all of [content] as [LocalWindow]. Each app's activity has it around everything. The [features] are what Android
 * says there is across the screen, for as long as the app is in sight; a test gives its own.
 */
@Composable
fun ProvideWindow(
    features: Flow<List<DisplayFeature>> = displayFeatures(),
    content: @Composable () -> Unit,
) {
    val size = windowSize()
    val density = LocalDensity.current
    val across by features.collectAsStateWithLifecycle(emptyList())
    val window = remember(size, density, across) { window(size, density, across) }
    CompositionLocalProvider(LocalWindow provides window, content = content)
}

/**
 * The size as Android has it, asked for again when either of what Compose says of it has changed. Compose's own isn't enough: before
 * Android 13 it hears of a turn from the application, which can be before the activity has its new size, and then keeps the old one.
 */
@Composable
private fun windowSize(): IntSize {
    val said = LocalWindowInfo.current.containerSize
    val activity = LocalContext.current.activity() ?: return said
    val configuration = LocalConfiguration.current
    return remember(activity, configuration, said) {
        val bounds = WindowMetricsCalculator.getOrCreate().computeCurrentWindowMetrics(activity).bounds
        IntSize(bounds.width(), bounds.height())
    }
}

@Composable
private fun displayFeatures(): Flow<List<DisplayFeature>> {
    val context = LocalContext.current
    return remember(context) {
        val activity = context.activity() ?: return@remember flowOf(emptyList())
        WindowInfoTracker.getOrCreate(activity).windowLayoutInfo(activity).map { it.displayFeatures }
    }
}

/** The activity a page is in. With the debug `-locale` its context is one around the activity. */
private tailrec fun Context.activity(): Activity? =
    when (this) {
        is Activity -> this
        is ContextWrapper -> baseContext.activity()
        else -> null
    }

private fun window(
    size: IntSize,
    density: Density,
    features: List<DisplayFeature>,
): Window {
    val (width, height) = with(density) { size.width.toDp() to size.height.toDp() }
    return Window(width, height, windowShape(width, height), features.firstNotNullOfOrNull { it.fold(size, density) })
}

private fun DisplayFeature.fold(
    window: IntSize,
    density: Density,
): Fold? {
    if (this !is FoldingFeature || !crosses(window)) return null
    val isInTwoParts = state == FoldingFeature.State.HALF_OPENED || isSeparating
    val posture = if (orientation == FoldingFeature.Orientation.HORIZONTAL) Posture.Tabletop else Posture.Book
    val across =
        with(density) { DpRect(bounds.left.toDp(), bounds.top.toDp(), bounds.right.toDp(), bounds.bottom.toDp()) }
    return Fold(across, posture.takeIf { isInTwoParts }, isSeparating)
}

/**
 * A fold goes from one edge of the window to the other, or androidx.window doesn't give it. The size and the folds come one after the other,
 * so a fold that doesn't is the one from before, where the window has just been folded, turned or dragged.
 */
private fun FoldingFeature.crosses(window: IntSize): Boolean {
    val isInside = bounds.left >= 0 && bounds.top >= 0 && bounds.right <= window.width && bounds.bottom <= window.height
    return isInside && (bounds.width() == window.width || bounds.height() == window.height)
}

/** Under this height a window is low, as Android's own size classes have it: nearly every phone on its side is. */
private val LOW = 480.dp

/** From this width it's a wide one, or a low one with its tabs down the side. */
private val WIDE = 600.dp

/** From this width a sidebar leaves the page a column's room. */
private val SIDEBAR = 840.dp

/** From this width there are two columns beside it. */
private val OPEN_SIDEBAR = 1200.dp
