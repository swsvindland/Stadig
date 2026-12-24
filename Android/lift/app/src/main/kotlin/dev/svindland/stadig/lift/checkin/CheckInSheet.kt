package dev.svindland.stadig.lift.checkin

import androidx.compose.foundation.Image
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkTextField
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.spokenAs
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.session.CorrectionSave
import dev.svindland.stadig.lift.session.HoldControls
import dev.svindland.stadig.lift.session.HurtRow
import dev.svindland.stadig.lift.session.PainNeedsResult
import dev.svindland.stadig.lift.session.RatingMenu
import dev.svindland.stadig.lift.session.SectionEyebrow
import dev.svindland.stadig.lift.session.SheetHeading
import dev.svindland.stadig.lift.session.holdStep
import dev.svindland.stadig.lift.shared.Bounds
import dev.svindland.stadig.lift.shared.CheckInScreen
import dev.svindland.stadig.lift.shared.CheckInText
import dev.svindland.stadig.lift.shared.MobilityTestView
import dev.svindland.stadig.lift.shared.TodaySheetsViewModel
import dev.svindland.stadig.lift.sheets.Footnote
import dev.svindland.stadig.lift.sheets.MenuRow
import dev.svindland.stadig.lift.sheets.OptionsMenu
import dev.svindland.stadig.lift.sheets.RowDetail
import dev.svindland.stadig.lift.sheets.SheetCard
import dev.svindland.stadig.lift.sheets.SwitchRow
import dev.svindland.stadig.lift.sheets.TodaySheetPage
import dev.svindland.stadig.lift.sheets.isEnding
import dev.svindland.stadig.lift.today.asSuffix
import dev.svindland.stadig.design.R as DesignR
import dev.svindland.stadig.lift.shared.R as SharedR

private const val TAG = "checkIn"

/** A hold's clock here, among other tests: a little larger than the dock's, as iOS has it. */
private const val CLOCK_SP = 44

/**
 * The check-in at the end of a deload: each mobility test, held or rated as the session has it, and the conditioning benchmark. iOS's
 * `CheckInView` but for the tape, which waits for the page that has the measurements (P127).
 *
 * A number in its field goes to Swift when the field loses the focus, and ahead of a Save. One it refuses holds the first Save, with
 * the reason said ([CorrectionSave]).
 */
@Composable
internal fun CheckInSheet(sheets: TodaySheetsViewModel) {
    val state = sheets.checkIn.collectAsStateWithLifecycle().value ?: return
    // What's typed for the benchmark and hasn't been sent; null for nothing. Kept, as the rest of the sheet is.
    var typed by rememberSaveable { mutableStateOf<String?>(null) }
    // What was sent last. It's shown until Swift has read it, which it may not have when the page is made again.
    var sent by rememberSaveable { mutableStateOf<String?>(null) }
    LaunchedEffect(sent, state.waiting) { if (!state.waiting) sent = null }
    val field = remember { BringIntoViewRequester() }
    TodaySheetPage(
        state,
        TAG,
        onClose = sheets::close,
        step = { screen -> screen.tests.map { it.holdStep } },
        foot = { screen ->
            CorrectionSave(
                screen = TAG,
                // Swift hasn't seen what is being typed, and it may be all there is to save. It can't make up for a test that's under way.
                enabled = screen.testsSettled && (screen.canSave || !typed.isNullOrBlank()) && !state.isEnding,
                news = screen.refusedNews,
                reason = if (screen.benchmarkRefused) stringResource(R.string.logger_refused) else null,
                refusedStepper = field,
                onSave = sheets::saveCheckIn,
            )
        },
    ) { screen ->
        SheetHeading(
            eyebrow = stringResource(SharedR.string.check_in_eyebrow),
            title = stringResource(SharedR.string.check_in_title),
            detail = stringResource(SharedR.string.check_in_detail),
        )
        for ((test, entry) in screen.tests.zip(screen.draft.tests)) {
            // What was tapped is in the draft at once, and Swift's page of it only once it has answered.
            key(test.test) { Test(test.copy(rating = entry.rating, painful = entry.painful), sheets) }
        }
        SheetCard {
            Benchmark(screen, sheets) {
                val benchmark = screen.draft.benchmark

                fun send(text: String) {
                    sent = text
                    sheets.typeBenchmark(text, benchmark)
                }
                BenchmarkValue(
                    screen,
                    typed ?: sent.takeIf { state.waiting },
                    onType = {
                        // An emptied field is known at once for what it is, and there may be nothing left to save.
                        if (it.isBlank()) send(it)
                        typed = it
                    },
                    onLeave = {
                        typed?.takeIf { it.isNotBlank() }?.let(::send)
                        typed = null
                    },
                    modifier = Modifier.bringIntoViewRequester(field),
                )
            }
        }
        Footnote(stringResource(SharedR.string.check_in_benchmark_footer))
    }
}

/** One test: how it's done, its clock or its ratings, and whether it hurt. */
@Composable
private fun Test(
    test: MobilityTestView,
    sheets: TodaySheetsViewModel,
) {
    val name = test.test
    val tag = "$TAG.$name"
    SheetCard {
        SectionEyebrow(test.label)
        RowDetail(test.instructions)
        if (test.timed) {
            HoldControls(
                test,
                tag,
                onStart = { sheets.startHold(name) },
                onStop = { sheets.stopHold(name) },
                clockSp = CLOCK_SP,
                prominent = false,
            )
        } else {
            RatingMenu(CheckInText.rating(name, strings()), test, tag) { sheets.rate(name, it) }
        }
        HurtRow(test, "$tag.hurt") { sheets.hurt(name, it) }
        PainNeedsResult(test, "$tag.needsResult")
    }
}

/** Which benchmark and how it's done, its time or its [value], and whether Save keeps it. */
@Composable
private fun Benchmark(
    screen: CheckInScreen,
    sheets: TodaySheetsViewModel,
    value: @Composable () -> Unit,
) {
    val draft = screen.draft
    SectionEyebrow(stringResource(SharedR.string.check_in_benchmark))
    MenuRow(
        stringResource(SharedR.string.check_in_benchmark_pick),
        options = screen.benchmarks.map { it.id to it.label },
        selected = draft.benchmark,
        tag = "$TAG.benchmark",
        optionTag = { "$TAG.benchmark" + it.asSuffix() },
        onPick = sheets::pickBenchmark,
    )
    screen.benchmarks
        .firstOrNull { it.id == draft.benchmark }
        ?.detail
        ?.let { RowDetail(it) }
    if (screen.benchmarkMeasure == "timeSeconds") Time(screen, sheets) else value()
    // Shows exactly what Save will do.
    SwitchRow(
        stringResource(SharedR.string.check_in_record),
        draft.recordTime,
        "$TAG.record",
        onChange = sheets::recordIt,
    )
}

/** The time as two menus, its minutes and its seconds, which go under "Time" where they don't fit beside it. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun Time(
    screen: CheckInScreen,
    sheets: TodaySheetsViewModel,
) {
    val strings = strings()
    val draft = screen.draft
    FlowRow(
        Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.SpaceBetween,
        itemVerticalAlignment = Alignment.CenterVertically,
    ) {
        BasicText(
            CheckInText.measure(screen.benchmarkMeasure, strings),
            style = TextStyle(fontSize = 17.sp, color = Ink.text.resolve()),
        )
        Row(horizontalArrangement = Arrangement.spacedBy(16.dp)) {
            val minutes = stringResource(SharedR.string.check_in_minutes_spoken)
            val seconds = stringResource(SharedR.string.check_in_seconds_spoken)
            Part(
                minutes,
                screen.minutes,
                draft.minutes,
                "$TAG.minutes",
                { CheckInText.minutes(it, strings) },
                sheets::setMinutes,
            )
            Part(
                seconds,
                screen.seconds,
                draft.seconds,
                "$TAG.seconds",
                { CheckInText.seconds(it, strings) },
                sheets::setSeconds,
            )
        }
    }
}

/** The minutes or the seconds: the one picked, which opens a menu of them all. */
@Composable
private fun Part(
    spoken: String,
    bounds: Bounds,
    picked: Int,
    tag: String,
    words: (Int) -> String,
    onPick: (Int) -> Unit,
) {
    var open by remember { mutableStateOf(false) }
    val accent = LocalAccent.current.resolve()
    Box {
        Row(
            Modifier
                .heightIn(min = 48.dp)
                .testTag(tag)
                .clickable(role = Role.DropdownList) { open = true }
                .spokenAs(spoken) { stateDescription = words(picked) },
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            BasicText(words(picked), style = TextStyle(fontSize = 17.sp, color = accent))
            Image(
                painterResource(DesignR.drawable.ic_chevron_down),
                contentDescription = null,
                colorFilter = ColorFilter.tint(accent),
                modifier = Modifier.size(with(LocalDensity.current) { 14.sp.toDp() }),
            )
        }
        OptionsMenu(
            open,
            options = (bounds.lower..bounds.upper step bounds.step).map { it to words(it) },
            selected = picked,
            optionTag = { "$tag$it" },
            onPick = onPick,
        ) { open = false }
    }
}

/**
 * The metres or floors, a field: what is [typed] until Swift has read it, and then the number there is, with the reason under it when what
 * was typed can't be one. [onType] is each edit, and [onLeave] the field being done with.
 */
@Composable
private fun BenchmarkValue(
    screen: CheckInScreen,
    typed: String?,
    onType: (String) -> Unit,
    onLeave: () -> Unit,
    modifier: Modifier,
) {
    val draft = screen.draft
    val locale = textLocale()
    var typing by remember { mutableStateOf(false) }
    // Until a pick is answered the value is still the one before's.
    val value = draft.benchmarkValue.takeIf { draft.enteredFor == draft.benchmark }
    // Typed before the page was made again: nobody is in the field any more.
    LaunchedEffect(Unit) { onLeave() }
    InkTextField(
        value = typed ?: if (typing) CheckInText.typing(value, locale) else CheckInText.value(value, locale),
        onValueChange = onType,
        label = CheckInText.measure(screen.benchmarkMeasure, strings()),
        invalid = screen.benchmarkRefused,
        keyboard = KeyboardType.Decimal,
        testTag = "$TAG.benchmarkValue",
        modifier = modifier,
        message = if (screen.benchmarkRefused) stringResource(R.string.logger_refused) else null,
        onFocusChange = { has ->
            typing = has
            if (!has) onLeave()
        },
    )
}
