package dev.svindland.stadig.macro.plan

import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.key
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.FirstBaseline
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.Measurable
import androidx.compose.ui.layout.MeasureResult
import androidx.compose.ui.layout.MeasureScope
import androidx.compose.ui.semantics.hideFromAccessibility
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.design.AnswerChip
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.ignoringSecondTap
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.macro.shared.CheckInText
import dev.svindland.stadig.macro.shared.MacroWeekQuestion
import dev.svindland.stadig.macro.shared.MacroWeekQuestions

/** Less than iOS's 6: four answers just miss a line with that in Up next's card on a phone of 360 dp. */
private val CHIP_GAP = 4.dp
private val QUESTION_GAP = 6.dp
private val BESIDE_GAP = 12.dp

/**
 * How the week felt, one tap a question, each optional. All of them are laid out the same way: beside their answers where a line has
 * room for that, else over them, and where a line hasn't room for the answers (the largest text sizes) those go one over another.
 */
@Composable
internal fun WeekQuestions(
    questions: MacroWeekQuestions,
    onAnswer: (question: MacroWeekQuestion, choice: String) -> Unit,
    modifier: Modifier = Modifier,
) = Layout(
    modifier = modifier,
    content = {
        for (question in questions.questions) {
            key(question.id) {
                // Each answer says it.
                BasicText(
                    question.text,
                    modifier = Modifier.semantics { hideFromAccessibility() },
                    style = bodyStyle().copy(color = Ink.text2.resolve()),
                )
                Answers(question) { onAnswer(question, it) }
            }
        }
    },
) { measurables, constraints ->
    val pairs = measurables.chunked(2) { (text, answers) -> text to answers }
    val room = constraints.maxWidth
    val texts = pairs.maxOfOrNull { (text, _) -> text.maxIntrinsicWidth(Constraints.Infinity) } ?: 0
    val answers = pairs.maxOfOrNull { (_, answers) -> answers.maxIntrinsicWidth(Constraints.Infinity) } ?: 0
    val beside = texts + BESIDE_GAP.roundToPx()
    if (beside + answers <= room) {
        beside(pairs, room, beside)
    } else {
        over(pairs, room, inARow = answers <= room)
    }
}

/** Each question on a line with its answers, which begin [at] the same place. */
private fun MeasureScope.beside(
    pairs: List<Pair<Measurable, Measurable>>,
    room: Int,
    at: Int,
): MeasureResult {
    val lines = pairs.map { (text, answers) -> text.measure(Constraints()) to answers.measure(Constraints()) }
    return layout(room, lines.sumOf { (_, answers) -> answers.height }) {
        var y = 0
        for ((text, answers) in lines) {
            answers.placeRelative(at, y)
            text.placeRelative(0, y + answers[FirstBaseline] - text[FirstBaseline])
            y += answers.height
        }
    }
}

/** Each question over its answers, which are [in a row][inARow] or one over another. */
private fun MeasureScope.over(
    pairs: List<Pair<Measurable, Measurable>>,
    room: Int,
    inARow: Boolean,
): MeasureResult {
    val within = Constraints(maxWidth = room)
    val stacks =
        pairs.map { (text, answers) ->
            text.measure(within) to answers.measure(if (inARow) Constraints() else within)
        }
    val gaps = QUESTION_GAP.roundToPx() * (stacks.size - 1).coerceAtLeast(0)
    return layout(room, stacks.sumOf { (text, answers) -> text.height + answers.height } + gaps) {
        var y = 0
        for ((text, answers) in stacks) {
            text.placeRelative(0, y)
            answers.placeRelative(0, y + text.height)
            y += text.height + answers.height + QUESTION_GAP.roundToPx()
        }
    }
}

/**
 * A question's answers: in a row when their width has no bound, and one over another within one. [WeekQuestions] says which by that, since
 * it's the same for all of its questions.
 *
 * The second half of a double tap would take back what the first gave, so each chip that has turned lets it go by. Another answer is
 * another chip, and takes its tap at once, unless it has just turned itself: one, another and the first again, that fast, leaves the
 * other.
 */
@Composable
private fun Answers(
    question: MacroWeekQuestion,
    onAnswer: (choice: String) -> Unit,
) {
    val strings = strings()
    Layout(
        modifier = Modifier.selectableGroup(),
        content = {
            for (choice in question.choices) {
                val on = choice.id == question.chosen
                key(choice.id) {
                    AnswerChip(
                        choice.label,
                        on = on,
                        spoken = CheckInText.spoken(question, choice, strings),
                        testTag = "checkIn.${question.id}.${choice.id}",
                        onClick = { onAnswer(choice.id) },
                        modifier = Modifier.ignoringSecondTap(on, fromTheFirst = false),
                    )
                }
            }
        },
    ) { measurables, constraints ->
        val chips = measurables.map { it.measure(Constraints(maxWidth = constraints.maxWidth)) }
        if (constraints.hasBoundedWidth) {
            layout(chips.maxOf { it.width }, chips.sumOf { it.height }) {
                var y = 0
                for (chip in chips) {
                    chip.placeRelative(0, y)
                    y += chip.height
                }
            }
        } else {
            val gap = CHIP_GAP.roundToPx()
            layout(chips.sumOf { it.width } + gap * (chips.size - 1), chips.maxOf { it.height }) {
                var x = 0
                for (chip in chips) {
                    chip.placeRelative(x, 0)
                    x += chip.width + gap
                }
            }
        }
    }
}
