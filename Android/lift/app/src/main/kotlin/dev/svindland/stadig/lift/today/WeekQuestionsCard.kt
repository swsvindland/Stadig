package dev.svindland.stadig.lift.today

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.hideFromAccessibility
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.AnswerChip
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkSmallButton
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.nameAndHint
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.lift.dayPatterns
import dev.svindland.stadig.lift.shared.ChoiceOption
import dev.svindland.stadig.lift.shared.TodayText
import dev.svindland.stadig.lift.shared.WeekClassView
import dev.svindland.stadig.lift.shared.WeekQuestionsView
import dev.svindland.stadig.design.R as DesignR
import dev.svindland.stadig.lift.shared.R as SharedR

/** What the card's taps do, each for the week it shows. */
internal class WeekAnswers(
    val effort: (sessionID: String, effort: String) -> Unit,
    val recovered: (String) -> Unit,
    val went: (WeekClassView, Boolean) -> Unit,
    val logOther: () -> Unit,
    val done: () -> Unit,
)

/**
 * The week's questions: how hard each of its sessions was, whether the person recovered between them, and each regular class with nothing
 * logged near it. A tap saves at once, and one on the chosen answer takes it back, so each question stays optional. Went logs the class as
 * it was declared. Done puts the week away, and so does the last answer.
 */
@Composable
internal fun WeekQuestionsCard(
    questions: WeekQuestionsView,
    answers: WeekAnswers,
    modifier: Modifier = Modifier,
) {
    val strings = strings()
    val locale = textLocale()
    Column(
        modifier
            .fillMaxWidth()
            .testTag("today.week")
            .inkCard()
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
            FlowRow(
                Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                itemVerticalAlignment = Alignment.CenterVertically,
            ) {
                Eyebrow(stringResource(SharedR.string.today_questions), Modifier.semantics { heading() })
                Caption(TodayText.questionsRange(questions, strings, dayPatterns(), locale))
            }
            Caption(stringResource(SharedR.string.today_questions_why))
        }
        if (questions.sessions.isNotEmpty()) {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Question(stringResource(SharedR.string.today_questions_effort))
                questions.sessions.forEachIndexed { index, session ->
                    AnswerRow(
                        title = TodayText.sessionRow(session, strings, locale),
                        spoken = TodayText.sessionSpoken(session, strings, locale),
                        choices = questions.efforts,
                        chosen = session.effort,
                        tag = "week.effort.$index",
                    ) { answers.effort(session.id, it) }
                }
            }
        }
        questions.recoveredQuestion?.let { question ->
            AnswerRow(
                title = question,
                spoken = stringResource(SharedR.string.today_questions_recovered_spoken),
                choices = questions.recoveredChoices,
                chosen = questions.recovered,
                tag = "week.recovered",
                onTap = answers.recovered,
            )
        }
        if (questions.classes.isNotEmpty()) {
            val went = ChoiceOption(WENT, stringResource(SharedR.string.today_questions_went), detail = null)
            val didnt = ChoiceOption("didnt", stringResource(SharedR.string.today_questions_didnt), detail = null)
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Question(stringResource(SharedR.string.today_questions_classes))
                questions.classes.forEachIndexed { index, missed ->
                    AnswerRow(
                        title = TodayText.classRow(missed, strings, locale),
                        spoken = TodayText.classSpoken(missed, strings, locale),
                        choices = listOf(went, didnt),
                        chosen = null,
                        tag = "week.class.$index",
                    ) { answers.went(missed, it == WENT) }
                }
            }
        }
        FlowRow(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            InkSmallButton(
                stringResource(SharedR.string.today_questions_log_other),
                "week.logOther",
                answers.logOther,
                icon = DesignR.drawable.ic_plus,
            )
            val done = stringResource(SharedR.string.today_questions_done)
            InkSmallButton(
                done,
                "week.done",
                answers.done,
                description = nameAndHint(done, stringResource(SharedR.string.today_questions_done_spoken)),
            )
        }
    }
}

private const val WENT = "went"

/** A question, or what it's about, over its answers, which wrap at the card's width. Each answer says the question to a screen reader. */
@Composable
private fun AnswerRow(
    title: String,
    spoken: String,
    choices: List<ChoiceOption>,
    chosen: String?,
    tag: String,
    onTap: (String) -> Unit,
) {
    val strings = strings()
    Column {
        BasicText(
            title,
            modifier = Modifier.semantics { hideFromAccessibility() },
            style =
                TextStyle(
                    fontSize = 15.sp,
                    lineHeight = 20.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = Ink.text.resolve(),
                ),
        )
        FlowRow(Modifier.selectableGroup(), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            for (choice in choices) {
                AnswerChip(
                    choice.label,
                    on = choice.id == chosen,
                    spoken = TodayText.answerSpoken(spoken, choice.label, strings),
                    testTag = "$tag.${choice.id}",
                    onClick = { onTap(choice.id) },
                )
            }
        }
    }
}

@Composable
private fun Question(text: String) {
    BasicText(text, style = TextStyle(fontSize = 15.sp, lineHeight = 20.sp, color = Ink.text2.resolve()))
}

@Composable
private fun Caption(text: String) {
    BasicText(text, style = TextStyle(fontSize = 12.sp, lineHeight = 16.sp, color = Ink.text3.resolve()))
}
