package dev.svindland.stadig.lift.body

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.Mark
import dev.svindland.stadig.design.RoundButton
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.numberLocale
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.plan.Caption
import dev.svindland.stadig.lift.plan.CardText
import dev.svindland.stadig.lift.plan.PlanColumn
import dev.svindland.stadig.lift.plan.RowName
import dev.svindland.stadig.lift.session.SectionEyebrow
import dev.svindland.stadig.lift.shared.AdviceLineView
import dev.svindland.stadig.lift.shared.BodyScreen
import dev.svindland.stadig.lift.shared.BodyText
import dev.svindland.stadig.lift.shared.BodyViewModel
import dev.svindland.stadig.lift.shared.PageState
import dev.svindland.stadig.lift.shared.ProportionsView
import dev.svindland.stadig.lift.shared.SidesView
import dev.svindland.stadig.lift.sources.SourcesLink
import dev.svindland.stadig.lift.today.PageHeading
import dev.svindland.stadig.lift.today.stacksForLargeText
import dev.svindland.stadig.design.R as DesignR
import dev.svindland.stadig.lift.shared.R as SharedR

/** The ratios against their targets, left against right and what the program does about them, over Body and from the same screen. */
@Composable
internal fun ProportionsPage(
    model: BodyViewModel,
    onBack: () -> Unit,
    onMeasure: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val state by model.state.collectAsStateWithLifecycle()
    ProportionsContent(state, onBack, model::retry, onMeasure, modifier)
}

@Composable
internal fun ProportionsContent(
    state: PageState<BodyScreen>,
    onBack: () -> Unit,
    onRetry: () -> Unit,
    onMeasure: () -> Unit,
    modifier: Modifier = Modifier,
) {
    PlanColumn("body.proportionsPage", state, modifier) {
        RoundButton(
            icon = DesignR.drawable.ic_chevron_left,
            description = stringResource(R.string.session_back),
            tag = "body.back",
            onClick = onBack,
        )
        PageHeading(stringResource(SharedR.string.body_title), stringResource(SharedR.string.body_proportions))
        if (state.problem != null) BodyProblem(onRetry)
        val screen = state.screen ?: return@PlanColumn
        val proportions = screen.proportions ?: return@PlanColumn
        Ratios(proportions, screen.lengthUnit, onMeasure)
        if (proportions.sides.isNotEmpty()) Sides(proportions, screen.lengthUnit)
        if (proportions.gaps.isNotEmpty()) Gaps(proportions)
    }
}

/** A card of this page's. */
@Composable
private fun Card(
    tag: String,
    space: Int = 10,
    content: @Composable ColumnScope.() -> Unit,
) = Column(
    Modifier
        .fillMaxWidth()
        .inkCard()
        .padding(16.dp)
        .testTag(tag),
    verticalArrangement = Arrangement.spacedBy(space.dp),
    content = content,
)

/** The ratios, body fat, FFMI and the waist, or how to start measuring. */
@Composable
private fun Ratios(
    proportions: ProportionsView,
    unit: String,
    onMeasure: () -> Unit,
) = Card("body.ratios", space = 12) {
    val strings = strings()
    val locale = numberLocale()
    val targets =
        proportions.targets?.let { stringResource(SharedR.string.body_targets, it) }
            ?: stringResource(SharedR.string.proportions_targets_off)
    // Beside a line as long as "V-taper targets" the title would have no room for its word.
    val stacks = stacksForLargeText()
    SectionEyebrow(stringResource(SharedR.string.proportions_ratios), targets.takeUnless { stacks })
    if (stacks) Eyebrow(targets)
    if (!proportions.measured) {
        CardText(stringResource(SharedR.string.proportions_begin))
        val add = stringResource(SharedR.string.proportions_add)
        InkButton(add, enabled = true, "body.proportionsAdd", onMeasure, icon = R.drawable.ic_ruler)
        return@Card
    }
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        for (ratio in proportions.ratios) {
            Reading(ratio.label, BodyText.ratio(ratio.value, locale), BodyText.caption(ratio, strings))
        }
        proportions.bodyFat?.let {
            val percent = stringResource(SharedR.string.body_percent, BodyText.decimal(it.percent, locale))
            Reading(stringResource(SharedR.string.proportions_body_fat), percent, BodyText.source(it, strings))
        }
        proportions.ffmi?.let {
            val value = BodyText.decimal(it.value, locale)
            Reading(stringResource(SharedR.string.proportions_ffmi), value, BodyText.ffmi(it, strings))
        }
        val since = proportions.waistChange?.let { BodyText.sinceFirst(it, unit, strings, locale) }
        val size = proportions.waist?.let { BodyText.length(it, unit, strings, locale) }
        Reading(stringResource(SharedR.string.body_waist), size ?: stringResource(SharedR.string.body_none), since)
    }
}

/** What's measured, the number, and what it's against: in three columns, or under each other where the text is large. */
@Composable
private fun Reading(
    name: String,
    value: String,
    against: String?,
) {
    val row = Modifier.fillMaxWidth().testTag("body.reading").semantics(mergeDescendants = true) {}
    if (stacksForLargeText()) {
        Column(row, verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Cell(name, color = Ink.text2.resolve())
            FlowRow(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Cell(value, modifier = Modifier.alignByBaseline())
                if (against != null) Caption(against, Modifier.alignByBaseline(), Ink.text2.resolve())
            }
        }
    } else {
        Row(row, Arrangement.spacedBy(12.dp)) {
            Cell(name, Modifier.weight(NAME).alignByBaseline(), Ink.text2.resolve())
            Cell(value, Modifier.weight(VALUE).alignByBaseline())
            Caption(against.orEmpty(), Modifier.weight(AGAINST).alignByBaseline(), Ink.text2.resolve())
        }
    }
}

// How the three columns share the card, so that each starts at one place down it.
private const val NAME = 1.3f
private const val VALUE = 0.8f
private const val AGAINST = 1.2f

@Composable
private fun Cell(
    text: String,
    modifier: Modifier = Modifier,
    color: Color = Ink.text.resolve(),
    weight: FontWeight = FontWeight.Normal,
) = BasicText(
    text,
    modifier = modifier,
    style =
        TextStyle(
            fontSize = 15.sp,
            lineHeight = 20.sp,
            fontWeight = weight,
            fontFeatureSettings = "tnum",
            color = color,
        ),
)

/** Left against right for each limb measured on both sides, and any side that's lagging. */
@Composable
private fun Sides(
    proportions: ProportionsView,
    unit: String,
) = Card("body.sides") {
    SectionEyebrow(stringResource(SharedR.string.proportions_sides))
    for (sides in proportions.sides) Limb(sides, unit)
    if (proportions.lagging.isEmpty()) {
        Caption(stringResource(SharedR.string.proportions_even), ink = Ink.text2.resolve())
    }
    for (line in proportions.lagging) Advice(line)
}

/** A limb with both its sizes, the one that lags in bold. */
@Composable
private fun Limb(
    sides: SidesView,
    unit: String,
) {
    val strings = strings()
    val locale = numberLocale()
    FlowRow(
        Modifier.fillMaxWidth().testTag("body.limb").semantics(mergeDescendants = true) {},
        horizontalArrangement = Arrangement.SpaceBetween,
        itemVerticalAlignment = Alignment.CenterVertically,
    ) {
        Cell(sides.limb, Modifier.padding(end = 12.dp), Ink.text2.resolve())
        FlowRow(horizontalArrangement = Arrangement.spacedBy(16.dp)) {
            Side(
                SharedR.string.proportions_left,
                BodyText.length(sides.left, unit, strings, locale),
                sides.laggingLeft,
            )
            Side(
                SharedR.string.proportions_right,
                BodyText.length(sides.right, unit, strings, locale),
                sides.laggingRight,
            )
        }
    }
}

@Composable
private fun Side(
    name: Int,
    size: String,
    lagging: Boolean,
) = Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
    Caption(stringResource(name), Modifier.alignByBaseline(), Ink.text2.resolve())
    val weight = if (lagging) FontWeight.SemiBold else FontWeight.Normal
    Cell(size, Modifier.alignByBaseline(), weight = weight)
}

@Composable
private fun Gaps(proportions: ProportionsView) =
    Card("body.gaps") {
        SectionEyebrow(stringResource(SharedR.string.proportions_program))
        for (gap in proportions.gaps) Advice(gap)
        if (proportions.autoPrioritiseOff) {
            Caption(stringResource(SharedR.string.proportions_auto_off), ink = Ink.text2.resolve())
        }
        SourcesLink("body.proportions")
    }

/** What was found, and what the program does about it. */
@Composable
private fun Advice(line: AdviceLineView) =
    Column(
        Modifier.fillMaxWidth().testTag("body.advice").semantics(mergeDescendants = true) {},
        verticalArrangement = Arrangement.spacedBy(2.dp),
    ) {
        line.title?.let { RowName(it) }
        Caption(line.finding, ink = Ink.text2.resolve())
        line.action?.let {
            Row(Modifier.padding(top = 2.dp), Arrangement.spacedBy(6.dp), Alignment.CenterVertically) {
                Mark(R.drawable.ic_do_next, Ink.text.resolve(), 15.sp)
                Caption(it, ink = Ink.text.resolve())
            }
        }
    }
