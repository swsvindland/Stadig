package dev.svindland.stadig.lift.lifemodes

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.CARD_RADIUS
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.SheetFrame
import dev.svindland.stadig.design.SheetHeading
import dev.svindland.stadig.design.ignoringSecondTap
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.lift.plan.Caption
import dev.svindland.stadig.lift.plan.PlanRow
import dev.svindland.stadig.lift.plan.RowName
import dev.svindland.stadig.lift.shared.InjuryExerciseView
import dev.svindland.stadig.lift.shared.LifeModeScreen
import dev.svindland.stadig.lift.shared.LifeModeText
import dev.svindland.stadig.lift.shared.SheetState
import dev.svindland.stadig.lift.shared.TodaySheetsViewModel
import dev.svindland.stadig.lift.sheets.ProblemOnSheet
import dev.svindland.stadig.lift.sheets.SEARCH_DELAY_MILLIS
import dev.svindland.stadig.lift.sheets.SearchField
import dev.svindland.stadig.lift.sheets.isEnding
import dev.svindland.stadig.lift.today.stacksForLargeText
import kotlinx.coroutines.delay
import dev.svindland.stadig.lift.shared.R as SharedR

/** What's before the rows: the heading, and then the search. */
private const val SEARCH_ITEM = 1

/**
 * What an injury touches, over its form: iOS's `InjuryOverrides`. Each exercise is set aside or allowed, and a tap turns it to the other, by
 * hand. That's in the form's draft from then on, and Save keeps it with the rest.
 *
 * There are a hundred of them for a knee, so the list composes what shows. [form] is the state of the sheet under it, whose problem is said
 * here too: this covers it.
 */
@Composable
internal fun InjuryExercisesSheet(
    sheets: TodaySheetsViewModel,
    form: SheetState<LifeModeScreen>,
) {
    val list = sheets.injuryList.collectAsStateWithLifecycle().value ?: return
    // Swift hears of it once the typing stops for a moment.
    var typed by rememberSaveable { mutableStateOf(list.query) }
    LaunchedEffect(typed) {
        if (typed.isNotEmpty()) delay(SEARCH_DELAY_MILLIS)
        sheets.searchInjuryList(typed)
    }
    val problem = form.problem
    val scroll = rememberLazyListState()
    val says = problem != null && !form.isEnding
    LaunchedEffect(problem, says) { if (says) scroll.animateScrollToItem(SEARCH_ITEM) }
    // At large text the heading and the field leave no room over the keyboard for what's found. A search that was there as the phone was
    // turned has nothing new to show, and the list stays where they left it.
    var scrolledFor by rememberSaveable { mutableStateOf(typed) }
    LaunchedEffect(typed) {
        val news = typed != scrolledFor
        scrolledFor = typed
        if (news && typed.isNotEmpty()) scroll.animateScrollToItem(SEARCH_ITEM)
    }
    SheetFrame(
        tag = "injury.sheet",
        barLabel = stringResource(SharedR.string.injury_list_done),
        barTag = "injury.done",
        onBar = sheets::closeInjuryList,
        onDismiss = sheets::closeInjuryList,
        step = list.places to problem,
    ) {
        LazyColumn(
            // As tall whatever is found: a sheet that shrank would take the field from under the finger.
            Modifier.fillMaxHeight().testTag("injury.list"),
            scroll,
            contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = 12.dp),
        ) {
            item(key = "heading") {
                SheetHeading(
                    eyebrow = stringResource(SharedR.string.injury_list_eyebrow),
                    title = stringResource(SharedR.string.injury_list_title),
                    detail = stringResource(SharedR.string.injury_list_detail),
                )
            }
            item(key = "search") {
                Box(Modifier.padding(vertical = 12.dp)) {
                    SearchField(
                        typed,
                        stringResource(SharedR.string.injury_list_search),
                        "injury.search",
                    ) { typed = it }
                }
            }
            if (problem != null) {
                item(key = "problem") {
                    Column(Modifier.padding(bottom = 12.dp)) {
                        ProblemOnSheet(problem, "injury", trying = form.isEnding, onDismiss = sheets::dismissProblem)
                    }
                }
            }
            val rows = list.exercises.orEmpty()
            itemsIndexed(rows, key = { _, row -> row.exerciseID }) { index, row ->
                Column(Modifier.inTheCard(first = index == 0, last = index == rows.lastIndex)) {
                    if (index > 0) Hairline()
                    ExerciseRow(row) { sheets.ruleOut(row.exerciseID, out = !row.out) }
                }
            }
        }
    }
}

/** One card made of the list's rows: its corners are the first's and the last's. */
@Composable
private fun Modifier.inTheCard(
    first: Boolean,
    last: Boolean,
): Modifier {
    fun corner(on: Boolean): Dp = if (on) CARD_RADIUS else 0.dp
    val shape = RoundedCornerShape(corner(first), corner(first), corner(last), corner(last))
    return fillMaxWidth().background(Ink.surface.resolve(), shape).padding(horizontal = 14.dp)
}

@Composable
private fun Hairline() = Box(Modifier.fillMaxWidth().height(1.dp).background(Ink.hairline.resolve()))

/**
 * An exercise, how hard it loads what hurts, and whether it's set aside. It's as Swift has it: the second tap of two finds the first one's
 * answer there, and would turn it back.
 */
@Composable
private fun ExerciseRow(
    row: InjuryExerciseView,
    onTurn: () -> Unit,
) {
    val strings = strings()
    val standing = LifeModeText.standing(row, strings)
    val stacked = stacksForLargeText()
    val words: @Composable (Modifier) -> Unit = {
        BasicText(
            standing,
            // The row says it as its state.
            modifier = it.clearAndSetSemantics {},
            style =
                TextStyle(
                    fontSize = 12.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = (if (row.out) Ink.ok else Ink.good).resolve(),
                ),
        )
    }
    PlanRow(
        Modifier
            .testTag("injury.exercise")
            .ignoringSecondTap(row.out, fromTheFirst = false)
            .toggleable(value = row.out, role = Role.Checkbox) { onTurn() }
            .semantics { stateDescription = standing },
    ) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(1.dp)) {
            RowName(row.name)
            LifeModeText.loads(row, strings)?.let { Caption(it) }
            if (stacked) words(Modifier.padding(top = 2.dp))
        }
        if (!stacked) words(Modifier)
    }
}
