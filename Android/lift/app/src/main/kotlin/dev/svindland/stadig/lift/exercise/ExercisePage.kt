package dev.svindland.stadig.lift.exercise

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.InkSmallButton
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.RoundButton
import dev.svindland.stadig.design.ignoringSecondTap
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.nameAndHint
import dev.svindland.stadig.design.numberLocale
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.spokenAs
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.dayPatterns
import dev.svindland.stadig.lift.session.ValueLine
import dev.svindland.stadig.lift.session.largeText
import dev.svindland.stadig.lift.shared.BestSetView
import dev.svindland.stadig.lift.shared.BestSetsView
import dev.svindland.stadig.lift.shared.DayText
import dev.svindland.stadig.lift.shared.ExerciseScreen
import dev.svindland.stadig.lift.shared.ExerciseText
import dev.svindland.stadig.lift.shared.ExerciseViewModel
import dev.svindland.stadig.lift.shared.InjurySayView
import dev.svindland.stadig.lift.shared.LiveText
import dev.svindland.stadig.lift.shared.StandingView
import dev.svindland.stadig.lift.shared.SubstituteView
import dev.svindland.stadig.lift.today.MAX_CONTENT_WIDTH
import dev.svindland.stadig.design.R as DesignR
import dev.svindland.stadig.lift.shared.R as SharedR

/**
 * An exercise in full: what it is and how to do it, the person's record with it, what could replace it, and whether blocks may use it.
 * It's pushed over what it was opened from. The first over a session [closes], back to the set, and any other goes back; both are
 * [onBack]. A substitute opens its own page over this one ([onExercise]). Once it isn't [onTop] it changes nothing: it goes on fading
 * over the page that comes back, and a tap by then is meant for that one.
 */
@Composable
internal fun ExercisePage(
    model: ExerciseViewModel,
    closes: Boolean,
    onTop: () -> Boolean,
    onBack: () -> Unit,
    onExercise: (String) -> Unit,
    modifier: Modifier = Modifier,
) {
    val state by model.state.collectAsStateWithLifecycle()
    val screen = state.screen
    // Everything below the bar moves when the page's words come, when a problem is said over them, and when the card on where it stands
    // gets a line or changes places. The tap that opened the page can be the first of two, as well.
    val places = listOf(screen != null, state.problem, screen?.standing, screen?.standingFirst)
    // As Plan's column, it has the place it was left at back with its first answer.
    val answered = state.screen != null || state.problem != null
    val scrolls = if (answered) Modifier.verticalScroll(rememberScrollState()) else Modifier
    Box(
        modifier.fillMaxSize().background(Ink.ground.resolve()).ignoringSecondTap(places),
        contentAlignment = Alignment.TopCenter,
    ) {
        Column(
            Modifier
                .safeDrawingPadding()
                .widthIn(max = MAX_CONTENT_WIDTH)
                .fillMaxSize()
                .testTag("library.detail"),
        ) {
            Bar(screen?.action, closes, onBack, onAside = { if (onTop()) model.setAside(it) })
            Column(
                Modifier.fillMaxSize().then(scrolls).padding(top = 4.dp, bottom = 24.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                if (state.problem != null) Unread(model::retry)
                if (screen != null) {
                    val ruleOut = { period: String, out: Boolean -> if (onTop()) model.ruleOut(period, out) }
                    Page(screen, onTop, ruleOut, onExercise)
                }
            }
        }
    }
}

/** Close or Back, and Set aside or Allow back opposite it. The page scrolls under it, so both stay in reach. */
@Composable
private fun Bar(
    action: String?,
    closes: Boolean,
    onBack: () -> Unit,
    onAside: (Boolean) -> Unit,
) {
    Row(
        Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.SpaceBetween,
    ) {
        if (closes) {
            RoundButton(R.drawable.ic_close, stringResource(R.string.exercise_close), "library.close", onBack)
        } else {
            RoundButton(DesignR.drawable.ic_chevron_left, stringResource(R.string.session_back), "library.back", onBack)
        }
        if (action != null) {
            val aside = action != "allowBack"
            InkSmallButton(
                ExerciseText.action(action, strings()),
                testTag = if (aside) "library.setAside" else "library.allowBack",
                onClick = { onAside(aside) },
                // The one becomes the other where it stands, and a second tap would take back what the first asked for.
                modifier = Modifier.ignoringSecondTap(action),
            )
        }
    }
}

/** The page couldn't be read: what's under this is from before, if anything is. */
@Composable
private fun Unread(onRetry: () -> Unit) {
    Column(Modifier.padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        BasicText(
            stringResource(R.string.exercise_problem),
            modifier = Modifier.testTag("library.problem").semantics { liveRegion = LiveRegionMode.Polite },
            style = TextStyle(fontSize = 15.sp, lineHeight = 21.sp, color = Ink.bad.resolve()),
        )
        InkButton(
            stringResource(SharedR.string.try_again),
            enabled = true,
            testTag = "library.retry",
            onClick = onRetry,
        )
    }
}

@Composable
private fun ColumnScope.Page(
    screen: ExerciseScreen,
    onTop: () -> Boolean,
    ruleOut: (periodID: String, out: Boolean) -> Unit,
    onExercise: (String) -> Unit,
) {
    val across = Modifier.padding(horizontal = 16.dp)
    Header(screen, across)
    if (screen.steps.isNotEmpty()) {
        ExerciseSteps(screen.steps, across)
        DrawingCredit(onTop, across.padding(horizontal = 4.dp))
    }
    // Set aside, or an injury's say, matters before anything else; where it is in the block is a quiet line further down.
    val standing: @Composable () -> Unit = { screen.standing?.let { StandingCard(it, ruleOut, across) } }
    if (screen.standingFirst) standing()
    screen.estimate?.let { EstimateCard(screen, it, across) }
    if (!screen.done) NotDone(across)
    screen.best?.let { BestSets(it, across) }
    Substitutes(screen.substitutes, onExercise)
    if (!screen.standingFirst) standing()
    ExerciseFactsCard(screen.facts, across)
}

/** What it is, its name, a line on how to do it, and what it works. */
@Composable
private fun Header(
    screen: ExerciseScreen,
    modifier: Modifier,
) {
    val strings = strings()
    Column(modifier.padding(horizontal = 4.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Eyebrow(ExerciseText.eyebrow(screen, strings), color = LocalAccent.current.resolve())
        BasicText(
            screen.name,
            modifier = Modifier.testTag("library.name").semantics { heading() },
            style =
                TextStyle(
                    fontSize = 30.sp,
                    lineHeight = 34.sp,
                    fontWeight = FontWeight.Bold,
                    letterSpacing = (-0.8).sp,
                    color = Ink.text.resolve(),
                ),
        )
        screen.cue?.let { Line(it, Modifier.testTag("library.cue")) }
        if (screen.muscles.isNotEmpty()) {
            val worked = stringResource(SharedR.string.exercise_muscles_spoken)
            FlowRow(
                Modifier
                    .padding(top = 6.dp)
                    .testTag("library.muscles")
                    .spokenAs(nameAndHint(worked, ExerciseText.musclesSpoken(screen, strings))),
                horizontalArrangement = Arrangement.spacedBy(6.dp),
                verticalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                for (muscle in screen.muscles) {
                    val ink = if (muscle.primary) Ink.ground else Ink.text2
                    val fill = if (muscle.primary) Ink.text else Ink.raised
                    Capsule(muscle.label, ink.resolve(), fill.resolve(), height = 28.dp, padding = 11.dp)
                }
            }
        }
    }
}

/** A line of quiet text, as most of what the page says is. */
@Composable
private fun Line(
    text: String,
    modifier: Modifier = Modifier,
) = BasicText(
    text,
    modifier = modifier,
    style = TextStyle(fontSize = 15.sp, lineHeight = 20.sp, color = Ink.text2.resolve()),
)

/** Where it stands: the block's days that have it, that it's set aside, and what an injury says, with the button that has it otherwise. */
@Composable
private fun StandingCard(
    standing: StandingView,
    ruleOut: (periodID: String, out: Boolean) -> Unit,
    modifier: Modifier,
) {
    val strings = strings()
    Column(
        modifier
            .fillMaxWidth()
            .inkCard()
            .padding(14.dp)
            .testTag("library.standing"),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        ExerciseText.inBlock(standing, strings)?.let { Marked(R.drawable.ic_welcome_calendar, it) }
        if (standing.aside) Marked(R.drawable.ic_set_aside, stringResource(SharedR.string.exercise_aside))
        for (injury in standing.injuries) InjurySays(injury, ruleOut)
    }
}

@Composable
private fun InjurySays(
    injury: InjurySayView,
    ruleOut: (periodID: String, out: Boolean) -> Unit,
) {
    val strings = strings()
    val says: @Composable (Modifier) -> Unit = {
        Marked(DesignR.drawable.ic_bandage, ExerciseText.injury(injury, strings), it.testTag("library.injury"))
    }
    val button: @Composable () -> Unit = {
        InkSmallButton(
            ExerciseText.injuryButton(injury, strings),
            testTag = "library.injuryOverride",
            onClick = { ruleOut(injury.periodID, !injury.out) },
            // "Allow It Anyway" becomes "Rule It Out" under the finger.
            modifier = Modifier.ignoringSecondTap(injury.out),
        )
    }
    if (largeText()) {
        Column {
            says(Modifier)
            button()
        }
    } else {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            says(Modifier.weight(1f))
            button()
        }
    }
}

/** A line with a mark in front of it, for the eye alone. */
@Composable
private fun Marked(
    icon: Int,
    text: String,
    modifier: Modifier = Modifier,
) {
    Row(modifier, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Image(
            painterResource(icon),
            contentDescription = null,
            colorFilter = ColorFilter.tint(Ink.text2.resolve()),
            // A line's height, beside the first.
            modifier = Modifier.size(with(LocalDensity.current) { 20.sp.toDp() }),
        )
        Line(text, Modifier.weight(1f))
    }
}

/** In the estimate's place, for one that has been in no session. */
@Composable
private fun NotDone(modifier: Modifier) {
    Box(
        modifier
            .fillMaxWidth()
            .inkCard()
            .padding(16.dp)
            .testTag("library.notDone"),
    ) {
        Line(stringResource(SharedR.string.exercise_not_done))
    }
}

/** The best set of each of its best sessions, and how many there have been. */
@Composable
private fun BestSets(
    best: BestSetsView,
    modifier: Modifier,
) {
    val sessions = ExerciseText.sessions(best, strings(), dayPatterns(), textLocale())
    val count: @Composable () -> Unit = {
        BasicText(sessions, style = TextStyle(fontSize = 12.sp, lineHeight = 16.sp, color = Ink.text3.resolve()))
    }
    Column(
        modifier
            .fillMaxWidth()
            .inkCard()
            .padding(horizontal = 14.dp, vertical = 12.dp)
            .testTag("library.bestSets"),
    ) {
        val title: @Composable () -> Unit = {
            Eyebrow(stringResource(SharedR.string.exercise_best_sets), Modifier.semantics { heading() })
        }
        if (largeText()) {
            title()
            count()
        } else {
            Row(
                Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween,
            ) {
                title()
                count()
            }
        }
        best.sets.forEachIndexed { index, set ->
            if (index > 0) Hairline()
            BestSet(set)
        }
    }
}

@Composable
private fun BestSet(best: BestSetView) {
    val runs = LiveText.setLineRuns(best.line, strings(), numberLocale())
    val day = DayText.dayAndMonth(best.day, dayPatterns(), textLocale())
    ValueLine(
        runs,
        quiet = false,
        gap = 8.dp,
        Modifier
            .fillMaxWidth()
            .heightIn(min = 36.dp)
            .testTag("library.bestSet")
            .semantics(mergeDescendants = true) {}
            // Inside the 36 dp: a line of the ordinary size is no taller for it, and a date under its set keeps clear of the next.
            .padding(vertical = 6.dp),
    ) {
        BasicText(day, style = TextStyle(fontSize = 12.sp, lineHeight = 16.sp, color = Ink.text3.resolve()))
    }
}

/** What could replace it in the person's gym, side by side in a row that scrolls out to the page's edges. Each opens its own page. */
@Composable
private fun Substitutes(
    substitutes: List<SubstituteView>,
    onExercise: (String) -> Unit,
) {
    val spoken = stringResource(SharedR.string.exercise_substitutes_spoken)
    Column(
        Modifier.fillMaxWidth().testTag("library.substitutes"),
        verticalArrangement = Arrangement.spacedBy(2.dp),
    ) {
        val across = Modifier.padding(horizontal = 20.dp)
        Box(across.spokenAs(spoken) { heading() }) { Eyebrow(stringResource(SharedR.string.exercise_substitutes)) }
        if (substitutes.isEmpty()) {
            Line(
                stringResource(SharedR.string.exercise_no_substitutes),
                across.padding(top = 6.dp).testTag("library.noSubstitutes"),
            )
        } else {
            Row(
                Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).then(across),
                horizontalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                for (substitute in substitutes) Substitute(substitute) { onExercise(substitute.exerciseID) }
            }
        }
    }
}

@Composable
private fun Substitute(
    substitute: SubstituteView,
    onClick: () -> Unit,
) {
    // A fingertip's height to hit, round a slimmer chip.
    Box(
        Modifier
            .heightIn(min = 48.dp)
            .testTag("library.substitute")
            .clickable(role = Role.Button, onClick = onClick)
            .spokenAs(nameAndHint(substitute.name, substitute.kindLine)),
        contentAlignment = Alignment.Center,
    ) {
        Box(
            Modifier
                .heightIn(min = 36.dp)
                .clip(CircleShape)
                .background(Ink.surface.resolve())
                .padding(horizontal = 14.dp),
            contentAlignment = Alignment.Center,
        ) {
            BasicText(
                substitute.name,
                maxLines = 1,
                style = TextStyle(fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = Ink.text.resolve()),
            )
        }
    }
}
