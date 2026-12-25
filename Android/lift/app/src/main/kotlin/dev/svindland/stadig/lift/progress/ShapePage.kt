package dev.svindland.stadig.lift.progress

import android.os.SystemClock
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.DashedKey
import dev.svindland.stadig.design.FigureAxis
import dev.svindland.stadig.design.FigureLegend
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.NumeralText
import dev.svindland.stadig.design.ScoreFigure
import dev.svindland.stadig.design.nameAndHint
import dev.svindland.stadig.design.openPage
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.spokenAs
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.lift.plan.Caption
import dev.svindland.stadig.lift.plan.CardText
import dev.svindland.stadig.lift.shared.PageState
import dev.svindland.stadig.lift.shared.ProgressText
import dev.svindland.stadig.lift.shared.ScoreText
import dev.svindland.stadig.lift.shared.ShapeRowView
import dev.svindland.stadig.lift.shared.ShapeScreen
import dev.svindland.stadig.lift.shared.ShapeViewModel
import dev.svindland.stadig.lift.sources.SourcesLink
import dev.svindland.stadig.lift.today.asSuffix
import dev.svindland.stadig.lift.today.stacksForLargeText
import dev.svindland.stadig.design.R as DesignR
import dev.svindland.stadig.lift.shared.R as SharedR

/** What a tap on Your shape does. */
internal class OnShape(
    val back: () -> Unit = {},
    val retry: () -> Unit = {},
    /** Strength is Progress itself, under this. */
    val strength: () -> Unit = {},
    val score: (stat: String) -> Unit = {},
    /** Physique is Body's. */
    val body: () -> Unit = {},
)

/** Your shape, over Progress: the six scores as one figure, with what they were some months ago behind it, and a row each. */
@Composable
internal fun ShapePage(
    model: ShapeViewModel,
    onBack: () -> Unit,
    onScore: (stat: String) -> Unit,
    onBody: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val state by model.state.collectAsStateWithLifecycle()
    ShapeContent(state, OnShape(onBack, model::retry, onBack, onScore, onBody), modifier)
}

@Composable
internal fun ShapeContent(
    state: PageState<ShapeScreen>,
    onShape: OnShape,
    modifier: Modifier = Modifier,
) {
    ProgressSubpage(
        "progress.shapePage",
        eyebrow = stringResource(SharedR.string.progress_title),
        title = stringResource(SharedR.string.progress_shape),
        state = state,
        onBack = onShape.back,
        onRetry = onShape.retry,
        modifier = modifier,
    ) {
        val shape = state.screen?.takeIf { it.rows.isNotEmpty() } ?: return@ProgressSubpage
        CardText(
            ProgressText.intro(shape, strings()),
            Modifier.padding(horizontal = 4.dp).testTag("progress.shapeIntro"),
        )
        Figure(shape)
        Column(Modifier.padding(start = 4.dp, top = 4.dp, end = 4.dp)) {
            shape.rows.forEachIndexed { index, row ->
                if (index > 0) Box(Modifier.fillMaxWidth().height(1.dp).background(Ink.hairline.resolve()))
                if (row.getMacro) ScoreToGet(row) else ScoreRow(row, onShape.opening(row))
            }
        }
        SourcesLink("progress.shape", Modifier.padding(horizontal = 4.dp))
    }
}

/** What a tap on a row opens; null for one that opens nothing. */
private fun OnShape.opening(row: ShapeRowView): (() -> Unit)? =
    when (row.opens) {
        "strength" -> strength
        "score" -> ({ score(row.line.stat) })
        "body" -> body
        else -> null
    }

/** The figure, what its dashed line is, and what the corner that's open waits for. */
@Composable
private fun Figure(shape: ShapeScreen) {
    val before =
        shape.earlier
            ?.scores
            .orEmpty()
            .associate { it.stat to it.score }
    val axes =
        shape.rows.map { row ->
            val apps = row.line.apps
            val ink = if (apps.size > 1) Ink.text else appInk(apps.firstOrNull().orEmpty())
            FigureAxis(row.line.label, row.line.score, before[row.line.stat], ink.resolve())
        }
    Column(
        Modifier.fillMaxWidth(),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        ScoreFigure(axes, Modifier.widthIn(max = 320.dp).fillMaxWidth().testTag("progress.figure"))
        shape.earlier?.let { FigureLegend(ScoreText.month(it, textLocale()), Modifier.testTag("progress.legend")) }
        if (shape.waiting) {
            // Over the figure and on Vitality's row it's said to a reader already.
            Row(
                Modifier.clearAndSetSemantics {},
                horizontalArrangement = Arrangement.spacedBy(6.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                DashedKey(LocalAccent.current.resolve())
                Caption(stringResource(SharedR.string.shape_waiting), ink = Ink.text2.resolve())
            }
        }
    }
}

/** A score's row. One that opens nothing is no button, and is read all the same. */
@Composable
private fun ScoreRow(
    row: ShapeRowView,
    onOpen: (() -> Unit)?,
) {
    val said = nameAndHint(row.line.label, ProgressText.rowSpoken(row, strings(), textLocale()))
    val tap = if (onOpen == null) Modifier else Modifier.clickable(role = Role.Button, onClick = onOpen)
    RowWords(
        row,
        Modifier
            .fillMaxWidth()
            .testTag(row.tag)
            .then(tap)
            .spokenAs(said)
            .heightIn(min = ROW_HEIGHT),
    )
}

private val ShapeRowView.tag: String get() = "progress.score${line.stat.asSuffix()}"

private val ROW_HEIGHT = 54.dp

/** Vitality's, for someone without Stadig Macro, which measures it: nothing here to open, but where to get it. */
@Composable
private fun ScoreToGet(row: ShapeRowView) {
    val context = LocalContext.current
    var noApp by rememberSaveable { mutableStateOf(false) }
    // The browser takes a moment to come up, and a second tap would open the page twice.
    var opened by remember { mutableLongStateOf(-ONE_TAP_MILLIS) }
    val said = nameAndHint(row.line.label, ProgressText.rowSpoken(row, strings(), textLocale()))
    Row(
        Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        RowWords(
            row,
            Modifier
                .weight(1f)
                .testTag(row.tag)
                .spokenAs(said)
                .heightIn(min = ROW_HEIGHT),
        )
        Box(
            Modifier
                .testTag("progress.getMacro")
                .clickable(role = Role.Button) {
                    if (SystemClock.uptimeMillis() - opened >= ONE_TAP_MILLIS) {
                        noApp = !context.openPage(MACRO_PAGE)
                        if (!noApp) opened = SystemClock.uptimeMillis()
                    }
                }.heightIn(min = 48.dp)
                .widthIn(min = 48.dp),
            contentAlignment = Alignment.Center,
        ) {
            BasicText(
                stringResource(SharedR.string.shape_get_macro),
                style =
                    TextStyle(
                        fontSize = 12.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = Ink.words(LocalAccent.current).resolve(),
                    ),
            )
        }
    }
    if (noApp) {
        BasicText(
            stringResource(DesignR.string.sources_no_app, MACRO_PAGE),
            modifier =
                Modifier
                    .padding(bottom = 12.dp)
                    .testTag("progress.noApp")
                    .semantics { liveRegion = LiveRegionMode.Polite },
            style = TextStyle(fontSize = 13.sp, lineHeight = 17.sp, color = Ink.bad.resolve()),
        )
    }
}

/** Stadig Macro's page on the site. */
private const val MACRO_PAGE = "https://stadig.dev/macro"

private const val ONE_TAP_MILLIS = 500L

/** The score, its name with the app that measures it, a line on what moves it, and how it has moved. Large text stacks them. */
@Composable
private fun RowWords(
    row: ShapeRowView,
    modifier: Modifier,
) {
    val line = row.line
    val caption = ProgressText.caption(row.caption, strings())
    val number: @Composable (Modifier) -> Unit = { place ->
        val ink = (if (line.score == null) Ink.text3 else Ink.text).resolve()
        NumeralText(ScoreText.score(line.score, strings()), 20.sp, place, ink)
    }
    val name: @Composable (Modifier) -> Unit = { place ->
        BasicText(
            line.label,
            modifier = place,
            style =
                TextStyle(
                    fontSize = 17.sp,
                    lineHeight = 22.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = (if (line.score == null) Ink.text2 else Ink.text).resolve(),
                ),
        )
    }
    if (stacksForLargeText()) {
        Column(modifier.padding(vertical = 6.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            FlowRow(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                number(Modifier.alignByBaseline())
                name(Modifier.alignByBaseline())
                if (line.score != null) Box(Modifier.alignByBaseline()) { Moved(line.change, line.trend) }
            }
            SourceChip(line.apps)
            Caption(caption, ink = Ink.text2.resolve())
        }
    } else {
        Row(
            modifier.padding(vertical = 6.dp),
            horizontalArrangement = Arrangement.spacedBy(12.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Box(Modifier.width(40.dp)) { number(Modifier) }
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                FlowRow(
                    horizontalArrangement = Arrangement.spacedBy(7.dp),
                    itemVerticalAlignment = Alignment.CenterVertically,
                ) {
                    name(Modifier)
                    SourceChip(line.apps)
                }
                Caption(caption, ink = Ink.text2.resolve())
            }
            if (line.score != null) Moved(line.change, line.trend)
        }
    }
}
