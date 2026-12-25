package dev.svindland.stadig.macro.plan

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.RoundButton
import dev.svindland.stadig.design.ignoringSecondTap
import dev.svindland.stadig.design.numberLocale
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.macro.MAX_CONTENT_WIDTH
import dev.svindland.stadig.macro.Measure
import dev.svindland.stadig.macro.PageHeading
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.dayPatterns
import dev.svindland.stadig.macro.shared.CheckInText
import dev.svindland.stadig.macro.shared.DayText
import dev.svindland.stadig.macro.shared.MacroAnsweringWeek
import dev.svindland.stadig.macro.shared.MacroCheckInRow
import dev.svindland.stadig.macro.shared.MacroCheckInsScreen
import dev.svindland.stadig.macro.shared.MacroCheckInsViewModel
import dev.svindland.stadig.macro.shared.MacroGivenAnswer
import dev.svindland.stadig.macro.shared.MacroNumbers
import dev.svindland.stadig.macro.shared.MacroPageState
import dev.svindland.stadig.macro.shared.MacroWeekAnswersViewModel
import dev.svindland.stadig.macro.shared.MacroWeekQuestion
import dev.svindland.stadig.macro.shared.with
import dev.svindland.stadig.design.R as DesignR

/** Each week's check-in with its reason, and the maintenance they're built on, over the Plan tab (iOS's `CheckInsScreen`). */
@Composable
fun CheckInsPage(
    model: MacroCheckInsViewModel,
    week: MacroWeekAnswersViewModel,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val state by model.state.collectAsStateWithLifecycle()
    val given by week.given.collectAsStateWithLifecycle()
    CheckInsContent(
        state,
        given,
        onBack = onBack,
        onRetry = model::retry,
        onAnswer = { checkIn, question, choice -> week.answer(checkIn, question, choice, model::readAgain) },
        modifier = modifier,
    )
}

/** [CheckInsPage]'s content for a [state], with the answers [given] since it was read. */
@Composable
fun CheckInsContent(
    state: MacroPageState<MacroCheckInsScreen>,
    given: Map<MacroAnsweringWeek, MacroGivenAnswer>,
    onBack: () -> Unit,
    onRetry: () -> Unit,
    onAnswer: (checkIn: String, question: MacroWeekQuestion, choice: String) -> Unit,
    modifier: Modifier = Modifier,
) {
    Box(
        modifier.fillMaxSize().background(Ink.ground.resolve()),
        contentAlignment = Alignment.TopCenter,
    ) {
        val screen = state.screen
        // What pushes the chips down, or puts others in their place: a failure said, and another week's check-in.
        val places = listOf(state.problem, screen?.rows?.firstOrNull()?.id)
        Column(
            Modifier
                .ignoringSecondTap(places, fromTheFirst = false)
                .safeDrawingPadding()
                .widthIn(max = MAX_CONTENT_WIDTH)
                .fillMaxSize()
                .testTag("checkIns.screen")
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 16.dp, vertical = 8.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            val inset = Modifier.padding(horizontal = 4.dp)
            RoundButton(
                DesignR.drawable.ic_chevron_left,
                description = stringResource(R.string.check_ins_back),
                tag = "checkIns.back",
                onClick = onBack,
            )
            PageHeading(
                stringResource(R.string.plan_title),
                eyebrowTag = "checkIns.place",
                stringResource(R.string.check_ins_title),
                inset,
            )
            if (state.problem != null) {
                BasicText(
                    stringResource(R.string.check_ins_problem),
                    modifier = inset.semantics { liveRegion = LiveRegionMode.Polite },
                    style = bodyStyle().copy(color = Ink.bad.resolve()),
                )
                InkButton(
                    stringResource(R.string.try_again),
                    enabled = true,
                    testTag = "checkIns.retry",
                    onClick = onRetry,
                )
            }
            if (screen != null) {
                screen.maintenance?.let { MaintenanceCard(it) }
                if (screen.rows.isNotEmpty()) History(screen, given, onAnswer)
            }
        }
    }
}

/** The check-ins as rows of one card, the newest first. */
@Composable
private fun History(
    screen: MacroCheckInsScreen,
    given: Map<MacroAnsweringWeek, MacroGivenAnswer>,
    onAnswer: (checkIn: String, question: MacroWeekQuestion, choice: String) -> Unit,
) = Column(
    Modifier
        .fillMaxWidth()
        .testTag("checkIns.history")
        .background(Ink.surface.resolve(), RoundedCornerShape(18.dp))
        .padding(horizontal = 14.dp, vertical = 2.dp),
) {
    LineOrStack(Modifier.padding(top = 12.dp, bottom = 2.dp)) {
        CardEyebrow(stringResource(R.string.check_ins_history))
        CheckInText.howMany(screen, strings())?.let {
            BasicText(it, style = captionStyle().copy(color = Ink.text3.resolve()))
        }
    }
    screen.rows.forEachIndexed { index, row ->
        key(row.id) {
            if (index > 0) Box(Modifier.fillMaxWidth().height(1.dp).background(Ink.hairline.resolve()))
            Column(
                Modifier.fillMaxWidth().heightIn(min = 52.dp).padding(vertical = 8.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Week(row, Modifier.testTag("checkIns.week.$index"))
                row.questions?.with(given, screen.revision)?.let { questions ->
                    WeekQuestions(
                        questions,
                        onAnswer = { question, choice -> onAnswer(questions.checkIn, question, choice) },
                    )
                }
            }
        }
    }
}

/** One week's: its day, whose its numbers are and how many calories, why, and how the week felt. One thing to a screen reader. */
@Composable
private fun Week(
    row: MacroCheckInRow,
    modifier: Modifier = Modifier,
) = Column(
    modifier.fillMaxWidth().semantics(mergeDescendants = true) {},
    verticalArrangement = Arrangement.spacedBy(3.dp),
) {
    LineOrStack {
        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            BasicText(
                DayText.weekdayAndDay(row.day, dayPatterns(), textLocale()),
                modifier = Modifier.alignByBaseline(),
                style = bodyStyle().copy(fontWeight = FontWeight.SemiBold, color = Ink.text.resolve()),
            )
            if (row.own) Pill(stringResource(R.string.check_in_yours), Ink.text2, Modifier.alignByBaseline())
        }
        Measure(MacroNumbers.whole(row.kcal, numberLocale()), stringResource(R.string.check_in_kcal), base = 17f)
    }
    BasicText(row.reason, style = captionStyle().copy(color = Ink.text3.resolve()))
    row.said?.let { BasicText(it, style = captionStyle().copy(color = Ink.text2.resolve())) }
}
