package dev.svindland.stadig.macro.progress

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.onPlaced
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.LifecycleStartEffect
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.RoundButton
import dev.svindland.stadig.design.ignoringSecondTap
import dev.svindland.stadig.design.readersPlace
import dev.svindland.stadig.design.rememberReadersFocus
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.macro.MAX_CONTENT_WIDTH
import dev.svindland.stadig.macro.PageHeading
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.composer.ClearOfTheComposer
import dev.svindland.stadig.macro.composer.LocalFootRoom
import dev.svindland.stadig.macro.scrollsOnce
import dev.svindland.stadig.macro.shared.MacroPageState
import dev.svindland.stadig.macro.shared.MacroProgressScreen
import dev.svindland.stadig.macro.shared.MacroProgressViewModel
import dev.svindland.stadig.macro.shared.MacroRange
import dev.svindland.stadig.macro.shared.ProgressText
import dev.svindland.stadig.macro.shared.SourcesView
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.flow.filterNotNull
import kotlinx.coroutines.flow.first
import kotlin.math.roundToInt

/** What the taps on Progress do. */
class ProgressTaps(
    val retry: () -> Unit,
    val range: (MacroRange) -> Unit,
    val weighIn: () -> Unit,
    val shape: () -> Unit,
    /** Which studies the numbers of a page rest on, by the name iOS has for it. */
    val sources: suspend (screen: String) -> BridgeResult<SourcesView>,
)

/**
 * The Progress tab: the way to Your shape, the weight's trend and what it means, four weeks of calories and nutrition discipline. With
 * [goesToWeight] it scrolls to the weight's card as soon as that's there, and says so ([onWentToWeight]).
 */
@Composable
fun ProgressPage(
    model: MacroProgressViewModel,
    onWeighIn: () -> Unit,
    onShape: () -> Unit,
    sources: suspend (screen: String) -> BridgeResult<SourcesView>,
    modifier: Modifier = Modifier,
    goesToWeight: Boolean = false,
    onWentToWeight: () -> Unit = {},
) {
    val state by model.state.collectAsStateWithLifecycle()
    val range by model.range.collectAsStateWithLifecycle()
    ProgressContent(
        state,
        range,
        ProgressTaps(model::retry, model::show, onWeighIn, onShape, sources),
        modifier,
        goesToWeight,
        onWentToWeight,
    )
}

/** [ProgressPage]'s content for a [state] and the [range] that's picked: nothing to look up, so a test or a preview can host it directly. */
@Composable
fun ProgressContent(
    state: MacroPageState<MacroProgressScreen>,
    range: MacroRange,
    taps: ProgressTaps,
    modifier: Modifier = Modifier,
    goesToWeight: Boolean = false,
    onWentToWeight: () -> Unit = {},
) {
    val scroll = rememberScrollState()
    val places = remember { WeightsPlace() }
    if (goesToWeight) {
        LaunchedEffect(state.isEmpty) {
            if (state.isEmpty) return@LaunchedEffect
            if (state.screen?.weight != null) scroll.scrollTo(scroll.value + places.cardFromTheTop().roundToInt())
            onWentToWeight()
        }
        // Left before the card is there, it's not to be moved to when somebody comes back.
        LifecycleStartEffect(Unit) { onStopOrDispose { onWentToWeight() } }
    }
    Box(
        modifier
            .fillMaxSize()
            .background(Ink.ground.resolve()),
        contentAlignment = Alignment.TopCenter,
    ) {
        ClearOfTheComposer {
            Column(
                Modifier
                    // What's said of a failed read pushes the cards down, and a range that has no chart takes the picker's place up.
                    .ignoringSecondTap(state.places(), fromTheFirst = false)
                    .safeDrawingPadding()
                    .padding(LocalFootRoom.current.composer)
                    .widthIn(max = MAX_CONTENT_WIDTH)
                    .fillMaxSize()
                    .testTag("progress.screen")
                    .onPlaced { places.page = it }
                    .scrollsOnce(answered = !state.isEmpty, scroll)
                    .padding(LocalFootRoom.current.fade)
                    .padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(BETWEEN),
            ) {
                // What has no card of its own stands a little further in than the cards do.
                val inset = Modifier.padding(horizontal = 4.dp)
                Header(state, taps.weighIn, inset)
                if (state.problem != null) {
                    BasicText(
                        stringResource(R.string.progress_problem),
                        modifier = inset.semantics { liveRegion = LiveRegionMode.Polite },
                        style = TextStyle(fontSize = 15.sp, lineHeight = 21.sp, color = Ink.bad.resolve()),
                    )
                    InkButton(
                        stringResource(R.string.try_again),
                        enabled = true,
                        testTag = "progress.retry",
                        onClick = taps.retry,
                    )
                }
                state.screen?.let { screen ->
                    ShapeRow(screen.shape, "progress.shape", taps.shape)
                    if (screen.weight != null) {
                        WeightCard(state, range, taps, Modifier.onPlaced { places.card = it })
                    }
                    screen.calories?.let { CaloriesCard(it) }
                    screen.discipline?.let { DisciplineCard(it) }
                }
            }
        }
    }
}

private val BETWEEN = 12.dp

private val MacroPageState<*>.isEmpty get() = screen == null && problem == null

private fun MacroPageState<MacroProgressScreen>.places(): Any = listOf(problem, screen?.weight?.chart != null)

/** Where the page and the weight's card on it have been laid out. */
private class WeightsPlace {
    var page by mutableStateOf<LayoutCoordinates?>(null)
    var card by mutableStateOf<LayoutCoordinates?>(null)

    /** How far the card is below the page's top, once both are there: less when the page is scrolled past it. */
    suspend fun cardFromTheTop(): Float = snapshotFlow { fromTheTop() }.filterNotNull().first()

    private fun fromTheTop(): Float? {
        val page = page?.takeIf { it.isAttached } ?: return null
        val card = card?.takeIf { it.isAttached } ?: return null
        return page.localPositionOf(card, Offset.Zero).y
    }
}

/** What the weigh-in's button is called to a screen reader's focus. Nobody hears it. */
private const val WEIGH_IN = "weighIn"

/** Where the plan is, then "Progress", and the weigh-in beside them. It's there before the first answer, which only the line over it waits for. */
@Composable
private fun Header(
    state: MacroPageState<MacroProgressScreen>,
    onWeighIn: () -> Unit,
    modifier: Modifier = Modifier,
) = Row(
    modifier.fillMaxWidth(),
    verticalAlignment = Alignment.CenterVertically,
    horizontalArrangement = Arrangement.spacedBy(12.dp),
) {
    val place = if (state.isEmpty) null else ProgressText.eyebrow(state.screen?.place, strings())
    PageHeading(place, eyebrowTag = "progress.place", stringResource(R.string.tab_progress), Modifier.weight(1f))
    val reader = rememberReadersFocus()
    RoundButton(
        R.drawable.ic_scale,
        stringResource(R.string.weight_weigh_in),
        "progress.weighIn",
        onClick = {
            reader.comesBackTo(WEIGH_IN)
            onWeighIn()
        },
        Modifier.readersPlace(WEIGH_IN),
    )
}
