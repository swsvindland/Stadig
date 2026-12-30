package dev.svindland.stadig.macro.progress

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.BackBar
import dev.svindland.stadig.design.CardLine
import dev.svindland.stadig.design.ChangeDirection
import dev.svindland.stadig.design.ChangeLabel
import dev.svindland.stadig.design.FigureLegend
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.PageFrame
import dev.svindland.stadig.design.ScoreFigure
import dev.svindland.stadig.design.ScoreLine
import dev.svindland.stadig.design.ScoreLineLook
import dev.svindland.stadig.design.SourceChip
import dev.svindland.stadig.design.ignoringSecondTap
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.spokenAs
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.macro.PageHeading
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.plan.bodyStyle
import dev.svindland.stadig.macro.scrollsOnce
import dev.svindland.stadig.macro.shared.MacroPageState
import dev.svindland.stadig.macro.shared.MacroScoreChange
import dev.svindland.stadig.macro.shared.MacroShapeLine
import dev.svindland.stadig.macro.shared.MacroShapeScreen
import dev.svindland.stadig.macro.shared.MacroShapeViewModel
import dev.svindland.stadig.macro.shared.ShapeText
import dev.svindland.stadig.macro.shared.SourcesView
import dev.svindland.stadig.macro.sources.SourcesLink
import dev.svindland.stadig.swift.BridgeResult

/** What the taps on Your shape do. */
class ShapeTaps(
    val back: () -> Unit,
    val retry: () -> Unit,
    /** Which studies the scores rest on, by the name iOS has for the page. */
    val sources: suspend (screen: String) -> BridgeResult<SourcesView>,
)

/** The six scores on a page of their own (iOS's `YourShapeScreen`), opened from the tab that's called [from]. */
@Composable
fun ShapePage(
    model: MacroShapeViewModel,
    from: String,
    onBack: () -> Unit,
    sources: suspend (screen: String) -> BridgeResult<SourcesView>,
    modifier: Modifier = Modifier,
) {
    val state by model.state.collectAsStateWithLifecycle()
    ShapeContent(state, from, ShapeTaps(onBack, model::retry, sources), modifier)
}

/** [ShapePage]'s content for a [state]: nothing to look up, so a test or a preview can host it directly. */
@Composable
fun ShapeContent(
    state: MacroPageState<MacroShapeScreen>,
    from: String,
    taps: ShapeTaps,
    modifier: Modifier = Modifier,
) {
    val title = stringResource(R.string.shape_title)
    PageFrame(
        "progress.shapeScreen",
        bar = { BackBar("shape.back", taps.back) },
        // A page is no window of its own, so a reader hears of it by this.
        modifier.semantics { paneTitle = title },
    ) {
        Column(
            Modifier
                // A failure that's said pushes the rest down, and one that's over takes it up.
                .ignoringSecondTap(state.problem != null, fromTheFirst = false)
                .fillMaxSize()
                .testTag("shape.list")
                .scrollsOnce(answered = state.screen != null || state.problem != null)
                .padding(start = 16.dp, top = 4.dp, end = 16.dp, bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            // What has no card of its own stands a little further in than the cards do.
            val inset = Modifier.padding(horizontal = 4.dp)
            PageHeading(from, eyebrowTag = "shape.place", title, inset)
            if (state.problem != null) {
                BasicText(
                    stringResource(R.string.shape_problem),
                    modifier = inset.semantics { liveRegion = LiveRegionMode.Polite },
                    style = bodyStyle().copy(color = Ink.bad.resolve()),
                )
                InkButton(
                    stringResource(R.string.try_again),
                    enabled = true,
                    testTag = "shape.retry",
                    onClick = taps.retry,
                )
            }
            state.screen?.let { screen ->
                BasicText(
                    ShapeText.summary(screen, strings()),
                    modifier = inset.testTag("shape.summary"),
                    style = bodyStyle().copy(color = Ink.text2.resolve()),
                )
                Figure(screen)
                Column(inset) {
                    screen.rows.forEachIndexed { index, line ->
                        if (index > 0) CardLine()
                        Score(line)
                    }
                }
                SourcesLink("progress.shapeScreen", taps.sources, inset)
            }
        }
    }
}

/** The figure, and what its dashed line is where it has one. */
@Composable
private fun Figure(screen: MacroShapeScreen) =
    Column(
        Modifier.fillMaxWidth(),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        ScoreFigure(
            screen.axes.map { it.drawn() },
            Modifier.widthIn(max = 360.dp).fillMaxWidth().testTag("shape.figure"),
        )
        screen.earlier?.let {
            FigureLegend(ShapeText.month(it, strings(), textLocale()), Modifier.testTag("shape.legend"))
        }
    }

/** A score's row: which app measures it, what it says, and how far it moved this month. It opens nothing, and is read all the same. */
@Composable
private fun Score(line: MacroShapeLine) {
    val strings = strings()
    ScoreLine(
        ShapeText.score(line.score, strings),
        isMeasured = line.score != null,
        line.label,
        ShapeText.says(line, strings),
        LOOK,
        Modifier
            .fillMaxWidth()
            .testTag("progress.shape.${line.stat}")
            .spokenAs(ShapeText.lineSpoken(line, strings, textLocale()))
            .heightIn(min = 50.dp)
            .padding(vertical = 4.dp),
        source = { SourceChip(ShapeText.app(line.app, strings), listOf(appInk(line.app))) },
        moved = {
            line.change?.let {
                ChangeLabel(
                    ShapeText.change(it, strings),
                    ShapeText.changeSpoken(it, strings, textLocale()),
                    it.direction,
                )
            }
        },
    )
}

private val LOOK = ScoreLineLook(name = 15.sp, nameLine = 21.sp, number = 34.dp, says = Ink.text3, gap = 2.dp)

/** Swift has made a change under a point 0 already. */
private val MacroScoreChange.direction: ChangeDirection
    get() =
        when {
            points > 0 -> ChangeDirection.Up
            points < 0 -> ChangeDirection.Down
            else -> ChangeDirection.Steady
        }
