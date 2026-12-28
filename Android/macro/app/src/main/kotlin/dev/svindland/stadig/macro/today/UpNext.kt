package dev.svindland.stadig.macro.today

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.key
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.text
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkSmallButton
import dev.svindland.stadig.design.STACKED_FONT_SCALE
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.numberLocale
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.plan.WeekQuestions
import dev.svindland.stadig.macro.shared.MacroAnsweringWeek
import dev.svindland.stadig.macro.shared.MacroChangingPlan
import dev.svindland.stadig.macro.shared.MacroGivenAnswer
import dev.svindland.stadig.macro.shared.MacroTodayMore
import dev.svindland.stadig.macro.shared.MacroUpNextActions
import dev.svindland.stadig.macro.shared.MacroUpNextItem
import dev.svindland.stadig.macro.shared.MacroUpNextKinds
import dev.svindland.stadig.macro.shared.MacroWeekQuestion
import dev.svindland.stadig.macro.shared.MacroWeekQuestions
import dev.svindland.stadig.macro.shared.TodayMoreText
import dev.svindland.stadig.macro.shared.UpNextAction
import dev.svindland.stadig.macro.shared.UpNextWords
import dev.svindland.stadig.macro.shared.with

private val INSET = 16.dp
private val ROW_HEIGHT = 62.dp

/** A caption is two lines, but for text large enough to break one into a column. */
private const val CAPTION_LINES = 2

/**
 * What's waiting on Today, two at most: each a sentence with what there is to do about it, in a card under the eyebrow. Not there at all
 * while nothing is. The first row's first button is the page's one accent, and the rest are quiet. [held] are the buttons that take no
 * tap, since what they were tapped for is on its way or isn't on the page yet, and [holdsFits] is the same for What fits. The week's
 * check-in has its questions with what has been [given] since the page was read.
 */
@Composable
internal fun UpNext(
    more: MacroTodayMore,
    held: Set<MacroChangingPlan>,
    holdsFits: Boolean,
    given: Map<MacroAnsweringWeek, MacroGivenAnswer>,
    taps: UpNextTaps,
    modifier: Modifier = Modifier,
) {
    val items = more.upNext
    if (items.isEmpty()) return
    Column(modifier.fillMaxWidth().testTag("today.upNext"), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Eyebrow(
            stringResource(R.string.up_next_title),
            Modifier.padding(horizontal = 4.dp).semantics { heading() },
        )
        Column(Modifier.fillMaxWidth().inkCard()) {
            items.forEachIndexed { index, item ->
                key(item.id) {
                    if (index > 0) {
                        Box(
                            Modifier
                                .fillMaxWidth()
                                .padding(start = INSET)
                                .height(1.dp)
                                .background(Ink.hairline.resolve()),
                        )
                    }
                    val questions = item.questions?.with(given, more.revision)
                    val changes = item.of != null && held.any { it.of == item.of }
                    val fits = item.kind == MacroUpNextKinds.WHAT_FITS && holdsFits
                    UpNextRow(item, index, questions, isHeld = changes || fits, taps)
                }
            }
        }
    }
}

/** What the rows ask of the page. */
class UpNextTaps(
    /** A button of a row: one of [MacroUpNextActions]. */
    val act: (MacroUpNextItem, does: String) -> Unit,
    val answer: (checkIn: String, question: MacroWeekQuestion, choice: String) -> Unit,
)

/**
 * What it is over a line saying more, with its button beside them, or under them where the text is too large to share a line. Two buttons
 * go under them either way, and so do the week's questions.
 */
@Composable
private fun UpNextRow(
    item: MacroUpNextItem,
    index: Int,
    questions: MacroWeekQuestions?,
    isHeld: Boolean,
    taps: UpNextTaps,
) {
    val strings = strings()
    val numbers = numberLocale()
    val words = TodayMoreText.words(item, strings, numbers, textLocale())
    val actions = TodayMoreText.actions(item, strings, numbers)
    if (actions.isEmpty()) return
    val button: @Composable (Int) -> Unit = { place ->
        val action = actions[place]
        InkSmallButton(
            action.title,
            action.tag ?: "today.upNext.$index.action",
            onClick = { taps.act(item, action.does) },
            description = action.spoken,
            primary = index == 0 && place == 0,
            enabled = !isHeld,
        )
    }
    val isLarge = LocalDensity.current.fontScale >= STACKED_FONT_SCALE
    val lines = if (isLarge || words.inFull) Int.MAX_VALUE else CAPTION_LINES
    val tag = WORDS_TAGS[item.kind] ?: "today.upNext.$index.words"
    Column(
        Modifier
            .fillMaxWidth()
            .testTag("today.upNext.$index")
            .heightIn(min = ROW_HEIGHT)
            .padding(horizontal = INSET, vertical = 7.dp),
        verticalArrangement = Arrangement.spacedBy(4.dp, Alignment.CenterVertically),
    ) {
        if (isLarge || actions.size > 1) {
            Words(words, tag, lines)
            FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) { actions.indices.forEach { button(it) } }
        } else {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                Words(words, tag, lines, Modifier.weight(1f))
                button(0)
            }
        }
        if (questions != null) {
            WeekQuestions(
                questions,
                onAnswer = { question, choice -> taps.answer(questions.checkIn, question, choice) },
            )
        }
    }
}

/** iOS's own names for what a row does and says, where a test looks for it by that and not by its place. */
private val UpNextAction.tag: String?
    get() =
        when (does) {
            MacroUpNextActions.KEEP_CUTTING,
            MacroUpNextActions.CHANGE_GOAL,
            MacroUpNextActions.NOT_NOW,
            -> {
                "upNext.$does"
            }

            else -> {
                null
            }
        }

private val WORDS_TAGS =
    mapOf(MacroUpNextKinds.DECISION to "upNext.decision", MacroUpNextKinds.GOALS_CHANGED to "upNext.goalsChanged")

/** A reader hears the two as one, with what the line's signs stand for. */
@Composable
private fun Words(
    words: UpNextWords,
    testTag: String,
    lines: Int,
    modifier: Modifier = Modifier,
) {
    val spoken = stringResource(R.string.up_next_spoken, words.title, words.spoken)
    Column(
        modifier
            .testTag(testTag)
            .clearAndSetSemantics { text = AnnotatedString(spoken) },
        verticalArrangement = Arrangement.spacedBy(2.dp),
    ) {
        BasicText(
            words.title,
            style =
                TextStyle(
                    fontSize = 16.sp,
                    lineHeight = 21.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = Ink.text.resolve(),
                ),
        )
        BasicText(
            words.caption,
            style = TextStyle(fontSize = 12.sp, lineHeight = 16.sp, color = Ink.text3.resolve()),
            maxLines = lines,
            overflow = TextOverflow.Ellipsis,
        )
    }
}
