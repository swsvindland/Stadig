package dev.svindland.stadig.lift.body

import androidx.compose.foundation.background
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.text.BasicText
import androidx.compose.material3.DropdownMenu
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.CoversThePage
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.MenuItem
import dev.svindland.stadig.design.NumeralText
import dev.svindland.stadig.design.RoundButton
import dev.svindland.stadig.design.Ruler
import dev.svindland.stadig.design.ScaleLabels
import dev.svindland.stadig.design.UndoPlace
import dev.svindland.stadig.design.ignoringSecondTap
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.numberLocale
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.spokenAs
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.tellsOfEnter
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.dayPatterns
import dev.svindland.stadig.lift.exercise.Hairline
import dev.svindland.stadig.lift.history.InItsCard
import dev.svindland.stadig.lift.history.RowsFocus
import dev.svindland.stadig.lift.history.followedBy
import dev.svindland.stadig.lift.history.rememberRowsFocus
import dev.svindland.stadig.lift.plan.Caption
import dev.svindland.stadig.lift.plan.CardTitle
import dev.svindland.stadig.lift.plan.OpensMark
import dev.svindland.stadig.lift.plan.RowCard
import dev.svindland.stadig.lift.plan.RowName
import dev.svindland.stadig.lift.progress.LinkRow
import dev.svindland.stadig.lift.progress.MovedChip
import dev.svindland.stadig.lift.shared.BodyScreen
import dev.svindland.stadig.lift.shared.BodyText
import dev.svindland.stadig.lift.shared.BodyViewModel
import dev.svindland.stadig.lift.shared.CheckInRowView
import dev.svindland.stadig.lift.shared.DayText
import dev.svindland.stadig.lift.shared.PageState
import dev.svindland.stadig.lift.shared.StatLineView
import dev.svindland.stadig.lift.shared.TapeReadingView
import dev.svindland.stadig.lift.shared.WaistToHeightView
import dev.svindland.stadig.lift.shared.formatNumber
import dev.svindland.stadig.lift.shared.without
import dev.svindland.stadig.lift.sources.SourcesLink
import dev.svindland.stadig.lift.today.MAX_CONTENT_WIDTH
import dev.svindland.stadig.lift.today.PageHeading
import dev.svindland.stadig.lift.today.asSuffix
import dev.svindland.stadig.lift.today.stacksForLargeText
import dev.svindland.stadig.design.R as DesignR
import dev.svindland.stadig.lift.shared.R as SharedR

/** What a tap on Body does. */
internal class OnBody(
    val retry: () -> Unit = {},
    val proportions: () -> Unit = {},
    val photos: () -> Unit = {},
    /** The tape's sheet, on a check-in there is or, with null, on a new one. */
    val measure: (id: String?) -> Unit = {},
    val delete: (id: String) -> Unit = {},
)

/** Body, for [model]: Physique, the waist over the weeks, the latest tape and every check-in. [onMeasure] opens the tape's sheet. */
@Composable
internal fun BodyPage(
    model: BodyViewModel,
    onProportions: () -> Unit,
    onPhotos: () -> Unit,
    onMeasure: (id: String?) -> Unit,
    modifier: Modifier = Modifier,
    onRetry: () -> Unit = model::retry,
) {
    val state by model.state.collectAsStateWithLifecycle()
    val away by model.away.collectAsStateWithLifecycle()
    BodyContent(state, away, OnBody(onRetry, onProportions, onPhotos, onMeasure, model::delete), modifier)
}

/**
 * The list is lazy, since a check-in a week is hundreds of rows after some years. "Add check-in" stands at the foot, and a message with an
 * Undo above it.
 */
@Composable
internal fun BodyContent(
    state: PageState<BodyScreen>,
    away: Set<String>,
    onBody: OnBody,
    modifier: Modifier = Modifier,
) {
    val screen = remember(state.screen, away) { state.screen?.without(away) }
    val problem = state.problem != null
    val list = rememberLazyListState()
    val focus = rememberRowsFocus()
    val add = remember { FocusRequester() }
    val none = screen?.checkIns?.isEmpty() == true
    // What there is to do on a page with no check-ins is what a keyboard is on once the last of them has gone.
    LaunchedEffect(none) { if (none && focus.isFree()) add.requestFocus() }
    Column(
        modifier.fillMaxSize().background(Ink.ground.resolve()).safeDrawingPadding(),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        UndoPlace(Modifier.weight(1f)) {
            // Without an answer there's nothing to draw, and a page made again has its place to keep until there is.
            if (screen == null && !problem) return@UndoPlace
            LazyColumn(
                Modifier
                    .align(Alignment.TopCenter)
                    .widthIn(max = MAX_CONTENT_WIDTH)
                    .fillMaxSize()
                    .testTag("body.screen")
                    // Another row is under the finger once one goes, comes back or is read at last.
                    .ignoringSecondTap(problem to screen?.checkIns?.map { it.id }, fromTheFirst = false),
                state = list,
                contentPadding = PaddingValues(start = 16.dp, top = 8.dp, end = 16.dp, bottom = 12.dp),
                verticalArrangement = Arrangement.Top,
            ) {
                item("heading") { Heading(screen, onBody.photos) }
                if (problem) item("problem") { BodyProblem(onBody.retry, Modifier.padding(top = 12.dp)) }
                if (screen != null) cards(screen, focus, onBody)
            }
        }
        if (screen != null) {
            Box(Modifier.widthIn(max = MAX_CONTENT_WIDTH).padding(horizontal = 16.dp, vertical = 8.dp)) {
                InkButton(
                    stringResource(SharedR.string.body_add_check_in),
                    enabled = true,
                    testTag = "body.addMeasurements",
                    onClick = { onBody.measure(null) },
                    modifier = Modifier.focusRequester(add),
                    icon = DesignR.drawable.ic_plus,
                )
            }
        }
    }
}

@Composable
private fun Heading(
    screen: BodyScreen?,
    onPhotos: () -> Unit,
) = PageHeading(
    screen?.lastCheckIn?.let { BodyText.lastCheckIn(it, dayPatterns(), strings(), textLocale()) },
    stringResource(SharedR.string.body_title),
    eyebrowTag = "body.lastCheckIn",
) {
    RoundButton(R.drawable.ic_camera, stringResource(SharedR.string.photos_title), "body.openPhotos", onPhotos)
}

private fun LazyListScope.cards(
    screen: BodyScreen,
    focus: RowsFocus,
    onBody: OnBody,
) {
    fun card(
        key: String,
        content: @Composable () -> Unit,
    ) = item(key) { Box(Modifier.padding(top = 12.dp)) { content() } }
    if (screen.physique?.score != null || screen.waistToHeight != null) {
        card("physique") { PhysiqueCard(screen.physique, screen.waistToHeight) }
    }
    screen.waist?.let { waist -> card("waist") { WaistCard(waist, screen.lengthUnit) } }
    if (screen.tape.isNotEmpty()) card("tape") { TapeCard(screen.tape) }
    card("rows") {
        val strings = strings()
        val rows =
            buildList<@Composable () -> Unit> {
                screen.proportions?.let {
                    val line = BodyText.proportions(it, strings)
                    add {
                        LinkRow(
                            stringResource(SharedR.string.body_proportions),
                            line,
                            "body.proportions",
                            onBody.proportions,
                        )
                    }
                }
                val line = BodyText.photos(screen.photos, strings)
                add { LinkRow(stringResource(SharedR.string.photos_title), line, "body.photos", onBody.photos) }
            }
        RowCard(title = null, rows)
    }
    if (screen.checkIns.isEmpty()) return
    item("check-ins") {
        Box(Modifier.padding(top = 12.dp)) {
            InItsCard(first = true, last = false) {
                CardTitle(
                    stringResource(SharedR.string.body_check_ins),
                    Modifier.padding(start = 14.dp, top = 14.dp, end = 14.dp, bottom = 6.dp),
                )
            }
        }
    }
    itemsIndexed(screen.checkIns, key = { _, row -> row.id }, contentType = { _, _ -> "check-in" }) { index, row ->
        InItsCard(first = false, last = index == screen.checkIns.lastIndex, line = index > 0) {
            CheckInRow(row, screen, focus, onBody)
        }
    }
}

/** Physique's score on a ruler, and waist to height against the healthy line. */
@Composable
private fun PhysiqueCard(
    physique: StatLineView?,
    waistToHeight: WaistToHeightView?,
) {
    Column(
        Modifier.fillMaxWidth().inkCard().padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(11.dp),
    ) {
        val score = physique?.score
        if (physique != null && score != null) {
            Physique(physique, score)
            if (waistToHeight != null) Hairline()
        }
        if (waistToHeight != null) {
            WaistToHeight(waistToHeight)
            SourcesLink("body")
        }
    }
}

@Composable
private fun Physique(
    line: StatLineView,
    score: Int,
) {
    Column(
        Modifier
            .fillMaxWidth()
            .testTag("body.physique")
            .spokenAs(BodyText.physique(line, score, strings(), textLocale())),
        verticalArrangement = Arrangement.spacedBy(11.dp),
    ) {
        FlowRow(
            Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
            itemVerticalAlignment = Alignment.Bottom,
        ) {
            Column(Modifier.padding(end = 8.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Eyebrow(line.label)
                NumeralText(score.toString(), 60.sp, weight = FontWeight.ExtraBold)
            }
            MovedChip(line, Modifier.padding(bottom = 4.dp))
        }
        Ruler((line.fraction ?: 0.0).toFloat(), LocalAccent.current.resolve())
    }
}

/** The ratio on a ruler from 0.40 to 0.60, with the line where the healthy range ends. */
@Composable
private fun WaistToHeight(ratio: WaistToHeightView) {
    val written = BodyText.ratio(ratio.ratio, numberLocale())
    val color = (if (ratio.healthy) Ink.good else Ink.ok).resolve()
    Column(
        Modifier
            .fillMaxWidth()
            .padding(top = 6.dp)
            .testTag("body.waistToHeight")
            .spokenAs(stringResource(SharedR.string.body_waist_to_height_spoken, written)),
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        FlowRow(
            Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
            itemVerticalAlignment = Alignment.CenterVertically,
        ) {
            Column(Modifier.padding(end = 8.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                RowName(stringResource(SharedR.string.body_waist_to_height))
                Caption(stringResource(SharedR.string.body_waist_to_height_range), ink = Ink.text2.resolve())
            }
            NumeralText(written, base = 30.sp, color = color)
        }
        Ruler(ratio.fraction.toFloat(), color, marker = MIDDLE)
        ScaleLabels(BodyText.scale(numberLocale())) { index -> index / 2f }
    }
}

/** Where 0.50 is on the ruler, which the healthy range ends before. */
private const val MIDDLE = 0.5f

/** The last reading of each size, across, or a line each where the text is large; each with its change since the first. */
@Composable
private fun TapeCard(tape: List<TapeReadingView>) {
    val card =
        Modifier
            .fillMaxWidth()
            .inkCard()
            .padding(horizontal = 16.dp, vertical = 12.dp)
            .testTag("body.latest")
    if (stacksForLargeText()) {
        Column(card, verticalArrangement = Arrangement.spacedBy(10.dp)) {
            for (reading in tape) {
                Column(Modifier.oneReading(reading), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                    Caption(stringResource(reading.name))
                    FlowRow(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        Size(reading, Modifier.alignByBaseline())
                        Change(reading, Modifier.alignByBaseline())
                    }
                }
            }
        }
    } else {
        Row(card, Arrangement.spacedBy(4.dp, Alignment.Start)) {
            for (reading in tape) {
                Column(Modifier.weight(1f).oneReading(reading), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                    Caption(stringResource(reading.name))
                    Size(reading)
                    Change(reading)
                }
            }
        }
    }
}

/** A size with its name and its change, which a reader hears as one. */
private fun Modifier.oneReading(reading: TapeReadingView) =
    testTag("body.latest${reading.field.asSuffix()}").semantics(mergeDescendants = true) {}

private val TapeReadingView.name: Int
    get() =
        when (field) {
            "chest" -> SharedR.string.body_tape_chest
            "waist" -> SharedR.string.body_waist
            "hips" -> SharedR.string.body_tape_hips
            "arm" -> SharedR.string.body_tape_arm
            else -> SharedR.string.body_tape_thigh
        }

@Composable
private fun Size(
    reading: TapeReadingView,
    modifier: Modifier = Modifier,
) = NumeralText(formatNumber(reading.value, 1, numberLocale()), base = 18.sp, modifier)

@Composable
private fun Change(
    reading: TapeReadingView,
    modifier: Modifier = Modifier,
) {
    val change = reading.change ?: return
    val ink = if (reading.good) Ink.words(Ink.good) else Ink.text3
    Caption(BodyText.change(change, strings(), numberLocale()), modifier, ink.resolve())
}

/** A check-in, which opens to be corrected; a long press has Edit and Delete, as on iOS. A reader has both as the row's actions. */
@Composable
private fun CheckInRow(
    row: CheckInRowView,
    screen: BodyScreen,
    focus: RowsFocus,
    onBody: OnBody,
) {
    var menu by remember { mutableStateOf(false) }
    val edit = { onBody.measure(row.id) }
    val delete = {
        focus.leave(row.id, screen.checkIns.map { it.id })
        onBody.delete(row.id)
    }
    val deleteWord = stringResource(SharedR.string.body_delete)
    Box(Modifier.followedBy(focus, row.id)) {
        Row(
            Modifier
                .fillMaxWidth()
                .testTag("body.measurement")
                .combinedClickable(role = Role.Button, onLongClick = { menu = true }, onClick = edit)
                .semantics(mergeDescendants = true) {
                    customActions = listOf(CustomAccessibilityAction(deleteWord) { true.also { delete() } })
                }.heightIn(min = 48.dp)
                .padding(horizontal = 14.dp, vertical = 8.dp),
            horizontalArrangement = Arrangement.spacedBy(12.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(1.dp)) {
                RowName(DayText.date(row.day, dayPatterns(), textLocale()))
                val what = BodyText.checkIn(row, screen.lengthUnit, screen.weightUnit, strings(), numberLocale())
                if (what.isNotEmpty()) Caption(what)
            }
            OpensMark()
        }
        if (menu) CoversThePage()
        DropdownMenu(expanded = menu, onDismissRequest = { menu = false }, Modifier.tellsOfEnter()) {
            MenuItem(SharedR.string.body_edit, "body.menu.edit") {
                menu = false
                edit()
            }
            MenuItem(SharedR.string.body_delete, "body.menu.delete", destructive = true) {
                menu = false
                delete()
            }
        }
    }
}

/** The measurements couldn't be read, or what [words] says: what's here is from before, if anything is. */
@Composable
internal fun BodyProblem(
    onRetry: () -> Unit,
    modifier: Modifier = Modifier,
    words: Int = SharedR.string.body_problem,
) {
    Column(modifier, verticalArrangement = Arrangement.spacedBy(12.dp)) {
        BasicText(
            stringResource(words),
            modifier = Modifier.testTag("body.problem").semantics { liveRegion = LiveRegionMode.Polite },
            style = TextStyle(fontSize = 15.sp, lineHeight = 21.sp, color = Ink.bad.resolve()),
        )
        InkButton(stringResource(SharedR.string.try_again), enabled = true, testTag = "body.retry", onClick = onRetry)
    }
}
