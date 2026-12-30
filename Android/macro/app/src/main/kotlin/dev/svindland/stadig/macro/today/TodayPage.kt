package dev.svindland.stadig.macro.today

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.ignoringSecondTap
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.macro.MAX_CONTENT_WIDTH
import dev.svindland.stadig.macro.PageHeading
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.composer.ClearOfTheComposer
import dev.svindland.stadig.macro.composer.LocalFootRoom
import dev.svindland.stadig.macro.progress.ShapeRow
import dev.svindland.stadig.macro.scrollsOnce
import dev.svindland.stadig.macro.shared.MacroAnsweringWeek
import dev.svindland.stadig.macro.shared.MacroChangePlanViewModel
import dev.svindland.stadig.macro.shared.MacroChangingPlan
import dev.svindland.stadig.macro.shared.MacroChoice
import dev.svindland.stadig.macro.shared.MacroDayState
import dev.svindland.stadig.macro.shared.MacroGivenAnswer
import dev.svindland.stadig.macro.shared.MacroTodayPlace
import dev.svindland.stadig.macro.shared.MacroTodayState
import dev.svindland.stadig.macro.shared.MacroTodayText
import dev.svindland.stadig.macro.shared.MacroTodayViewModel
import dev.svindland.stadig.macro.shared.MacroUpNextActions
import dev.svindland.stadig.macro.shared.MacroUpNextKinds
import dev.svindland.stadig.macro.shared.MacroWeekAnswersViewModel
import dev.svindland.stadig.macro.shared.heldOn
import dev.svindland.stadig.macro.shortDate

/**
 * Today: the date and where the plan is, what's left of the day's calories and macros, what's waiting and the weight, this week, the way to
 * Your shape, and whether the day's logging is done. It pads itself for the system bars (`safeDrawingPadding`, which a parent's consumed
 * insets reduce).
 *
 * [changing] and [week] do what the plan's rows ask for. [onOpenDay] shows a day on the Log tab, [onWeighIn] opens the weigh-in, [onTrend]
 * shows the weight's trend on Progress, [onShape] opens Your shape, [onPlan] shows the Plan tab, [onReplan] opens Replan and [onLogger] the
 * logger.
 */
@Composable
fun TodayPage(
    model: MacroTodayViewModel,
    changing: MacroChangePlanViewModel,
    week: MacroWeekAnswersViewModel,
    onOpenDay: (String) -> Unit,
    onWeighIn: () -> Unit,
    onTrend: () -> Unit,
    onShape: () -> Unit,
    onPlan: () -> Unit,
    onReplan: () -> Unit,
    onLogger: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val state by model.state.collectAsStateWithLifecycle()
    val changed by changing.sent.collectAsStateWithLifecycle()
    val given by week.given.collectAsStateWithLifecycle()
    val revision = state.more?.revision ?: 0
    TodayContent(
        state,
        changed.heldOn(revision),
        given,
        TodayTaps(
            retry = model::retry,
            openDay = onOpenDay,
            weighIn = onWeighIn,
            trend = onTrend,
            shape = onShape,
            mark = model::mark,
            upNext =
                UpNextTaps(
                    act = { row, does ->
                        when (does) {
                            MacroUpNextActions.REVIEW, MacroUpNextActions.SEE_PLAN -> {
                                onPlan()
                            }

                            MacroUpNextActions.REPLAN -> {
                                onReplan()
                            }

                            MacroUpNextActions.CATCH_UP -> {
                                row.day?.let(onOpenDay)
                            }

                            // A row that names its foods logs them, and one that's short of protein can't say which.
                            MacroUpNextActions.LOG -> {
                                when (row.kind) {
                                    MacroUpNextKinds.WHAT_FITS -> model.log(row)
                                    MacroUpNextKinds.PROTEIN -> onLogger()
                                }
                            }

                            MacroUpNextActions.PUT_AWAY -> {
                                model.putAway(row)
                            }

                            // The rest change the plan or put the check-in away, by the names those changes have.
                            else -> {
                                row.of?.let {
                                    // Replan is worked out as it opens, so the new goal is saved first.
                                    val then = if (does == MacroUpNextActions.CHANGE_GOAL) onReplan else ({})
                                    changing.change(
                                        MacroChangingPlan(does, it),
                                        revision,
                                        onRefused = model::retry,
                                        onSaved = then,
                                    )
                                }
                            }
                        }
                    },
                    answer = { checkIn, question, choice ->
                        week.answer(checkIn, question, choice, onRefused = model::retry)
                    },
                ),
        ),
        modifier,
    )
}

/** What the page's buttons do. */
class TodayTaps(
    val retry: () -> Unit,
    val openDay: (String) -> Unit,
    /** The Weight tile's, before today's reading and after it. */
    val weighIn: () -> Unit,
    val trend: () -> Unit,
    val shape: () -> Unit,
    val mark: (MacroDayState, MacroChoice) -> Unit,
    val upNext: UpNextTaps,
)

/** [TodayPage]'s content for a [state]: nothing to look up, so a test or a preview can host it directly. */
@Composable
fun TodayContent(
    state: MacroTodayState,
    held: Set<MacroChangingPlan>,
    given: Map<MacroAnsweringWeek, MacroGivenAnswer>,
    taps: TodayTaps,
    modifier: Modifier = Modifier,
) {
    val more = state.more
    // What a tap can put under the finger that made it, or take from there.
    val step = listOf(state.problem, more?.upNext?.map { it.id to it.actions }, more?.dayState?.chosen)
    Box(
        modifier
            .fillMaxSize()
            .background(Ink.ground.resolve()),
        contentAlignment = Alignment.TopCenter,
    ) {
        ClearOfTheComposer {
            Column(
                Modifier
                    .safeDrawingPadding()
                    .padding(LocalFootRoom.current.composer)
                    .widthIn(max = MAX_CONTENT_WIDTH)
                    .fillMaxSize()
                    .testTag("today.screen")
                    .ignoringSecondTap(step, fromTheFirst = false)
                    .scrollsOnce(answered = state.screen != null || state.problem != null)
                    .padding(LocalFootRoom.current.fade)
                    .padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                // What has no card of its own stands a little further in than the cards do.
                val inset = Modifier.padding(horizontal = 4.dp)
                if (state.problem != null) {
                    BasicText(
                        stringResource(R.string.today_problem),
                        modifier = inset.semantics { liveRegion = LiveRegionMode.Polite },
                        style = TextStyle(fontSize = 15.sp, lineHeight = 21.sp, color = Ink.bad.resolve()),
                    )
                    InkButton(
                        stringResource(R.string.try_again),
                        enabled = true,
                        testTag = "today.retry",
                        onClick = taps.retry,
                    )
                }
                state.screen?.let { screen ->
                    Header(screen.day, screen.place, inset)
                    Hero(screen.hero, inset)
                    more?.let {
                        UpNext(it, held, state.holdsFits, given, taps.upNext)
                        it.weight?.let { tile -> WeightTile(tile, taps.weighIn, taps.trend) }
                    }
                    WeekCard(screen.week, taps.openDay)
                    more?.let { ShapeRow(it.shape, "today.shape", taps.shape) }
                    more?.dayState?.let { day ->
                        DayState(day, isToday = true, onChoose = { taps.mark(day, it) }, Modifier.padding(top = 6.dp))
                    }
                }
            }
        }
    }
}

/** The date and where the plan is as an eyebrow, then "Today". [today] is the day Swift says it is, as "2026-12-14". */
@Composable
private fun Header(
    today: String,
    place: MacroTodayPlace,
    modifier: Modifier = Modifier,
) {
    val locale = textLocale()
    val date = remember(today, locale) { shortDate(today, locale) }
    val line = MacroTodayText.eyebrow(date, place, strings())
    PageHeading(line, eyebrowTag = "today.date", stringResource(R.string.today_title), modifier)
}
