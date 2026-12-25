package dev.svindland.stadig.lift.history

import androidx.annotation.StringRes
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.RoundButton
import dev.svindland.stadig.design.numberLocale
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.lift.DetailFrom
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.dayPatterns
import dev.svindland.stadig.lift.plan.Caption
import dev.svindland.stadig.lift.plan.PlanColumn
import dev.svindland.stadig.lift.plan.RowCard
import dev.svindland.stadig.lift.session.Measure
import dev.svindland.stadig.lift.session.RatingMark
import dev.svindland.stadig.lift.session.ValueLine
import dev.svindland.stadig.lift.shared.DetailCardioView
import dev.svindland.stadig.lift.shared.DetailExerciseView
import dev.svindland.stadig.lift.shared.DetailHeatView
import dev.svindland.stadig.lift.shared.DetailSetView
import dev.svindland.stadig.lift.shared.FeelingView
import dev.svindland.stadig.lift.shared.HistoryText
import dev.svindland.stadig.lift.shared.LiveText
import dev.svindland.stadig.lift.shared.PageState
import dev.svindland.stadig.lift.shared.Rating
import dev.svindland.stadig.lift.shared.SessionDetailScreen
import dev.svindland.stadig.lift.shared.SessionDetailViewModel
import dev.svindland.stadig.lift.today.PageHeading
import dev.svindland.stadig.design.R as DesignR
import dev.svindland.stadig.lift.shared.R as SharedR

/** A finished session in full, for [model], as it was opened [from]. [onRetry] is Try again's. */
@Composable
internal fun SessionDetailPage(
    model: SessionDetailViewModel,
    from: DetailFrom,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
    onRetry: () -> Unit = model::retry,
) {
    val state by model.state.collectAsStateWithLifecycle()
    SessionDetailContent(state, from, onBack, onRetry, modifier)
}

/**
 * How the session felt, every set of every exercise, the cardio, the mobility test and the sauna. One that has been deleted since says so
 * and nothing else, which can't happen on iOS: there the page holds the session it was opened with.
 */
@Composable
internal fun SessionDetailContent(
    state: PageState<SessionDetailScreen>,
    from: DetailFrom,
    onBack: () -> Unit,
    onRetry: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val screen = state.screen
    PlanColumn("sessionDetail.screen", problem = state.problem != null, modifier) {
        RoundButton(
            icon = DesignR.drawable.ic_chevron_left,
            description = stringResource(R.string.session_back),
            tag = "sessionDetail.back",
            onClick = onBack,
        )
        if (screen != null && screen.found) Heading(screen, from)
        if (state.problem != null) DetailProblem(onRetry)
        when {
            screen == null -> Unit
            !screen.found -> Deleted()
            else -> Detail(screen)
        }
    }
}

/** From the summary, which has the session's title over it already, this is its "Every set". */
@Composable
private fun Heading(
    screen: SessionDetailScreen,
    from: DetailFrom,
) = when (from) {
    DetailFrom.HISTORY -> {
        PageHeading(HistoryText.eyebrow(screen.day, strings(), dayPatterns(), textLocale()), screen.title)
    }

    DetailFrom.SUMMARY -> {
        PageHeading(screen.title, stringResource(SharedR.string.summary_every_set))
    }
}

@Composable
private fun Detail(screen: SessionDetailScreen) {
    Figures(screen)
    screen.feeling?.let { Feeling(it) }
    for (exercise in screen.exercises) Exercise(exercise)
    for (cardio in screen.cardio) Cardio(cardio)
    for (test in screen.tests) {
        Named(test.name, listOf { Fact(SharedR.string.session_detail_test, test.words) })
    }
    for (heat in screen.heat) Heat(heat)
}

/** On the ground and not in a card, as the summary's numbers are. */
@Composable
private fun Figures(screen: SessionDetailScreen) {
    FlowRow(
        Modifier.fillMaxWidth().padding(horizontal = 4.dp).testTag("sessionDetail.figures"),
        horizontalArrangement = Arrangement.spacedBy(28.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
        itemVerticalAlignment = Alignment.Bottom,
    ) {
        Figure(stringResource(SharedR.string.session_detail_minutes)) {
            Measure(
                screen.minutes.toString(),
                stringResource(R.string.summary_minutes_unit),
                FIGURE_SP,
                FontWeight.ExtraBold,
            )
        }
        Figure(strings().plural(SharedR.plurals.session_detail_work_sets, screen.workSets)) {
            Measure(screen.workSets.toString(), unit = null, FIGURE_SP, FontWeight.ExtraBold)
        }
        screen.device?.let {
            Figure(stringResource(SharedR.string.session_detail_device)) {
                BasicText(
                    it,
                    style = TextStyle(fontSize = 16.sp, fontWeight = FontWeight.SemiBold, color = Ink.text.resolve()),
                )
            }
        }
    }
}

private const val FIGURE_SP = 44

/** A number with what it counts under it. */
@Composable
private fun Figure(
    label: String,
    value: @Composable () -> Unit,
) = Column(Modifier.semantics(mergeDescendants = true) {}, verticalArrangement = Arrangement.spacedBy(2.dp)) {
    value()
    Caption(label)
}

/** The words Finish asks in, by Swift's place in them. */
private val ENERGIES =
    listOf(
        R.string.feedback_energy_1,
        R.string.feedback_energy_2,
        R.string.feedback_energy_3,
        R.string.feedback_energy_4,
        R.string.feedback_energy_5,
    )

private val SORENESS =
    listOf(
        SharedR.string.session_detail_not_sore,
        R.string.feedback_soreness_1,
        R.string.feedback_soreness_2,
        R.string.feedback_soreness_3,
    )

@Composable
private fun Feeling(feeling: FeelingView) {
    val joints = feeling.jointPain.joinToString(", ").ifEmpty { stringResource(SharedR.string.session_detail_none) }
    RowCard(
        title = stringResource(SharedR.string.session_detail_felt),
        rows =
            listOf(
                { Fact(SharedR.string.session_detail_energy, stringResource(ENERGIES[feeling.energy])) },
                { Fact(SharedR.string.session_detail_soreness, stringResource(SORENESS[feeling.soreness])) },
                { Fact(SharedR.string.session_detail_joints, joints) },
            ),
        modifier = Modifier.testTag("sessionDetail.felt"),
    )
}

@Composable
private fun Exercise(exercise: DetailExerciseView) = Named(exercise.name, exercise.sets.map { set -> { SetDone(set) } })

/** A set as the session's own list has it: its number, what was lifted, and how it felt or what kind it was. */
@Composable
private fun SetDone(set: DetailSetView) {
    val label = set.ratingLabel
    val kind = set.kindLabel
    ValueLine(
        LiveText.setLineRuns(set.line, strings(), numberLocale()),
        quiet = set.quiet,
        gap = 12.dp,
        Modifier
            .fillMaxWidth()
            .heightIn(min = 44.dp)
            .testTag("sessionDetail.set")
            .semantics(mergeDescendants = true) {}
            .padding(vertical = 8.dp),
        lead = { Badge(set) },
        under = 38.dp,
    ) {
        if (label != null) {
            RatingMark(set.rating, label)
        } else if (kind != null) {
            Caption(kind)
        }
    }
}

/** "W" for a warm-up and "F" for a fast set, then 1, 2, 3 for the rest. The value and what's beside it say enough to a reader. */
@Composable
private fun Badge(set: DetailSetView) {
    val words =
        when (set.badge) {
            "warmup" -> stringResource(SharedR.string.session_detail_warmup)
            "fast" -> stringResource(SharedR.string.session_detail_fast)
            else -> set.number?.toString().orEmpty()
        }
    Box(
        Modifier
            .sizeIn(minWidth = 26.dp, minHeight = 26.dp)
            .border(1.5.dp, Ink.track.resolve(), CircleShape)
            .padding(horizontal = 5.dp, vertical = 3.dp)
            .clearAndSetSemantics {},
        contentAlignment = Alignment.Center,
    ) {
        BasicText(
            words,
            style =
                TextStyle(
                    fontSize = 12.sp,
                    fontWeight = FontWeight.SemiBold,
                    fontFeatureSettings = "tnum",
                    color = Ink.text2.resolve(),
                ),
        )
    }
}

@Composable
private fun Cardio(cardio: DetailCardioView) {
    val done = HistoryText.cardio(cardio, strings())
    Named(
        cardio.name,
        listOfNotNull(
            { Fact(SharedR.string.session_detail_done, done) },
            cardio.howItWent?.let { { Fact(SharedR.string.session_detail_went, it) } },
        ),
    )
}

/** The sauna's own words for how it was, which aren't a set's: one that was too much wasn't missed. */
@Composable
private fun Heat(heat: DetailHeatView) {
    val label =
        when (heat.rating) {
            Rating.Easy.raw -> R.string.heat_easy
            Rating.JustRight.raw -> R.string.heat_just_right
            Rating.Missed.raw -> R.string.heat_too_much
            else -> null
        }
    val row: @Composable () -> Unit = {
        Line(
            { RowValue(HistoryText.heat(heat, strings(), numberLocale())) },
            { if (label != null) RatingMark(heat.rating, stringResource(label)) },
        )
    }
    Named(heat.name, listOf(row))
}

/** A card of [rows] with what they're of over it, on the ground. */
@Composable
private fun Named(
    name: String,
    rows: List<@Composable () -> Unit>,
) {
    Column(Modifier.padding(top = 8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        BasicText(
            name,
            modifier = Modifier.padding(horizontal = 4.dp).semantics { heading() },
            style =
                TextStyle(
                    fontSize = 16.sp,
                    lineHeight = 21.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = Ink.text.resolve(),
                ),
        )
        RowCard(title = null, rows = rows)
    }
}

/** What something is called, and what it was. */
@Composable
private fun Fact(
    @StringRes title: Int,
    value: String,
) {
    val name = stringResource(title)
    Line(
        { BasicText(name, style = TextStyle(fontSize = 15.sp, lineHeight = 20.sp, color = Ink.text2.resolve())) },
        { RowValue(value) },
    )
}

/** Two things at the two ends of a row, or under each other where a line can't hold both. */
@Composable
private fun Line(
    start: @Composable () -> Unit,
    end: @Composable () -> Unit,
) {
    FlowRow(
        Modifier
            .fillMaxWidth()
            .heightIn(min = 44.dp)
            .testTag("sessionDetail.fact")
            .semantics(mergeDescendants = true) {}
            .padding(vertical = 10.dp),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalArrangement = Arrangement.spacedBy(2.dp),
        itemVerticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.padding(end = 12.dp)) { start() }
        end()
    }
}

@Composable
private fun RowValue(text: String) =
    BasicText(
        text,
        style =
            TextStyle(
                fontSize = 15.sp,
                lineHeight = 20.sp,
                fontWeight = FontWeight.SemiBold,
                fontFeatureSettings = "tnum",
                color = Ink.text.resolve(),
            ),
    )

@Composable
private fun Deleted() =
    BasicText(
        stringResource(SharedR.string.session_detail_deleted),
        modifier = Modifier.padding(horizontal = 4.dp).testTag("sessionDetail.deleted"),
        style = TextStyle(fontSize = 15.sp, lineHeight = 21.sp, color = Ink.text2.resolve()),
    )

/** The session couldn't be read: what's here is from before, if anything is. */
@Composable
private fun DetailProblem(onRetry: () -> Unit) {
    BasicText(
        stringResource(SharedR.string.session_detail_problem),
        modifier = Modifier.testTag("sessionDetail.problem").semantics { liveRegion = LiveRegionMode.Polite },
        style = TextStyle(fontSize = 15.sp, lineHeight = 21.sp, color = Ink.bad.resolve()),
    )
    InkButton(
        stringResource(SharedR.string.try_again),
        enabled = true,
        testTag = "sessionDetail.retry",
        onClick = onRetry,
    )
}
