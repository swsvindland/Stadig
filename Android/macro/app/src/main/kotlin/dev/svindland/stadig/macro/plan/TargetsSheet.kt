package dev.svindland.stadig.macro.plan

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Footnote
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkColor
import dev.svindland.stadig.design.InkSecondaryButton
import dev.svindland.stadig.design.LARGE_FONT_SCALE
import dev.svindland.stadig.design.MessageButton
import dev.svindland.stadig.design.PageSheet
import dev.svindland.stadig.design.STACKED_FONT_SCALE
import dev.svindland.stadig.design.SheetCard
import dev.svindland.stadig.design.SheetHeading
import dev.svindland.stadig.design.SheetProblem
import dev.svindland.stadig.design.SheetSave
import dev.svindland.stadig.design.Strings
import dev.svindland.stadig.design.numberLocale
import dev.svindland.stadig.design.numeralStyle
import dev.svindland.stadig.design.rememberLeavingAField
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.macro.LARGE_STEP
import dev.svindland.stadig.macro.Measure
import dev.svindland.stadig.macro.NumberField
import dev.svindland.stadig.macro.NumeralField
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.RoundStep
import dev.svindland.stadig.macro.Typing
import dev.svindland.stadig.macro.amount.isWindowShort
import dev.svindland.stadig.macro.fitting
import dev.svindland.stadig.macro.rememberTyping
import dev.svindland.stadig.macro.savesOnEnter
import dev.svindland.stadig.macro.shared.MacroNumbers
import dev.svindland.stadig.macro.shared.MacroOnboardingText
import dev.svindland.stadig.macro.shared.MacroProblem
import dev.svindland.stadig.macro.shared.MacroTargetFields
import dev.svindland.stadig.macro.shared.MacroTargetSources
import dev.svindland.stadig.macro.shared.MacroTargetsDraft
import dev.svindland.stadig.macro.shared.MacroTargetsField
import dev.svindland.stadig.macro.shared.MacroTargetsScreen
import dev.svindland.stadig.macro.shared.MacroTargetsViewModel
import dev.svindland.stadig.macro.shared.MacroTodayText
import dev.svindland.stadig.macro.shared.ReceiptText
import dev.svindland.stadig.macro.shared.TargetsText
import java.util.Locale

/** What the sheet's pieces are drawn by: what it shows, how it's written, and whether a save is out, when nothing is taken. */
private class Sheet(
    val screen: MacroTargetsScreen,
    val saving: Boolean,
    val strings: Strings,
    val locale: Locale,
    val model: MacroTargetsViewModel,
    /** Null while there's nothing that can be saved. */
    private val onSave: (() -> Unit)?,
) {
    /**
     * Enter in the field with this [typing]: Save, with the field's number the model's to say from there, as it is once the button's tap has
     * left the field. The focus stays until the save is out: let go of after a key it goes to the first thing in the window
     * (`rememberLeavingAField`), which is Cancel, and a second Enter would press that.
     */
    fun onEnter(typing: Typing): (() -> Unit)? =
        onSave?.let { save ->
            {
                typing.letGo()
                save()
            }
        }

    fun percent(field: MacroTargetsField): String = MacroOnboardingText.percent(field.percent ?: 0, locale)
}

/**
 * The person's own targets: the calories as the big number, and protein, carbs and fat in grams with each one's share of them, kept in
 * step by Swift. What the plan sets is beside them, or the assessment's maintenance, or setup's starting point, with the way back to it
 * while the person's own are on. Nothing while [model] hasn't it open.
 */
@Composable
internal fun TargetsSheet(model: MacroTargetsViewModel) {
    val shown by model.state.collectAsStateWithLifecycle()
    val state = shown ?: return
    val screen = state.screen?.screen
    // It comes up with the numbers in it, or not until it's known why it can't.
    if (screen == null && state.problem == null) return
    val setup = screen?.source == MacroTargetSources.STARTING_POINT
    val canSave = screen?.canSave == true && state.showsAllThatsSet && !state.saving
    // With the keyboard up there's little left on a phone on its side, so there Save comes last in what scrolls.
    val short = isWindowShort()
    val save: @Composable () -> Unit = {
        SheetSave(
            stringResource(if (setup) R.string.onboarding_start_logging else R.string.targets_use_these),
            "targets.save",
            enabled = canSave,
            onSave = model::save,
        )
    }
    PageSheet(
        tag = "targets.sheet",
        barLabel = stringResource(R.string.targets_cancel),
        barTag = "targets.cancel",
        onBar = model::close,
        onDismiss = model::close,
        done = state.done,
        step = listOf(state.problem),
        foot = { if (!short) save() },
    ) { close ->
        SheetHeading(
            eyebrow = stringResource(if (setup) R.string.targets_from_setup else R.string.targets_from_plan),
            title = stringResource(R.string.targets_title),
            detail = stringResource(R.string.targets_detail),
        )
        state.problem?.let { problem ->
            // Before there's anything else on the sheet, that's what there is to let go of.
            Failed(problem, state.saving, model) { if (screen == null) close(model::close) else model.dismiss(problem) }
        }
        if (screen == null) return@PageSheet
        val onSave = if (canSave) model::save else null
        val sheet = Sheet(screen, state.saving, strings(), numberLocale(), model, onSave)
        Calories(sheet)
        Grams(sheet)
        Reference(sheet)
        if (screen.canGoBack) {
            InkSecondaryButton(
                TargetsText.back(screen.source, sheet.strings),
                testTag = "targets.usePlans",
                enabled = !state.saving,
                onClick = model::goBack,
            )
        }
        if (short) save()
    }
}

@Composable
private fun Failed(
    problem: MacroProblem,
    saving: Boolean,
    model: MacroTargetsViewModel,
    onDismiss: () -> Unit,
) = SheetProblem(
    about = problem,
    words = ReceiptText.failed(problem, planShows = true, strings()) ?: stringResource(R.string.targets_problem),
    testTag = "targets.problem",
    trying = saving,
    tryAgain =
        MessageButton(stringResource(R.string.try_again), "targets.tryAgain") { model.tryAgain(problem) }
            .takeIf { problem.again != null },
    dismiss = MessageButton(stringResource(R.string.root_dismiss), "targets.dismiss", onDismiss),
)

/** What a field has when nobody is typing in it: grouped, "2,100", unless someone has just come into it to type over. */
private fun written(
    field: MacroTargetsField,
    draft: MacroTargetsDraft,
    locale: Locale,
): String =
    if (draft.field == field.id) {
        draft.text ?: MacroNumbers.marked("${field.amount}", locale)
    } else {
        MacroNumbers.whole(field.amount, locale)
    }

/** − or +: 50 kcal or 5 g, onto round numbers. Whoever is in a field is out of it first, so that its number shows again. */
@Composable
private fun Step(
    sheet: Sheet,
    field: String,
    by: Int,
    large: Boolean = false,
) {
    val leaveField = rememberLeavingAField()
    val now = sheet.screen.fields.first { it.id == field }
    RoundStep(
        by,
        TargetsText.step(field, by, sheet.strings),
        TargetsText.now(now, sheet.strings, sheet.locale),
        "targets.$field.${if (by < 0) "less" else "more"}",
        size = if (large) LARGE_STEP else 36.dp,
    ) {
        leaveField()
        sheet.model.nudge(field, by)
    }
}

/** A window as wide as this has room for a number's steps beside it at somewhat larger text. The smallest phones' aren't. */
private val ROOM_FOR_STEPS = 360.dp

/**
 * What's beside a number is over or under it [from] this font scale on, and on the smallest phones as soon as the text is larger than usual:
 * the calories would be under half their size there, and a macro's name in two pieces.
 */
@Composable
private fun isStacked(from: Float): Boolean {
    val density = LocalDensity.current
    val width =
        with(density) {
            LocalWindowInfo.current.containerSize.width
                .toDp()
        }
    return density.fontScale >= from || (density.fontScale > 1f && width < ROOM_FOR_STEPS)
}

/** The calories between − and +, or over them at the larger text sizes; how the grams split them, and whether they can be saved. */
@Composable
private fun Calories(sheet: Sheet) {
    val screen = sheet.screen
    val kcal = screen.fields.first { it.id == MacroTargetFields.KCAL }
    val typing = rememberTyping()
    val field: @Composable (Modifier) -> Unit = { modifier ->
        NumeralField(
            written(kcal, screen.draft, sheet.locale),
            nothing = "0",
            stringResource(R.string.targets_kcal),
            label = TargetsText.label(kcal.id, sheet.strings),
            tag = "targets.kcal",
            base = 56,
            KeyboardType.Number,
            enabled = !sheet.saving,
            typing,
            onType = { sheet.model.type(kcal.id, it) },
            modifier,
            field = Modifier.savesOnEnter(sheet.onEnter(typing)),
            onFocus = { sheet.model.focus(kcal.id, it) },
        )
    }
    SheetCard {
        if (isStacked(from = STACKED_FONT_SCALE)) {
            field(Modifier.fillMaxWidth())
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                Step(sheet, kcal.id, by = -1, large = true)
                Step(sheet, kcal.id, by = 1, large = true)
            }
        } else {
            Row(
                Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                Step(sheet, kcal.id, by = -1, large = true)
                field(Modifier.weight(1f))
                Step(sheet, kcal.id, by = 1, large = true)
            }
        }
        val (protein, carbs, fat) = screen.fields.drop(1)
        MacroSplitBar(
            protein.share ?: 0.0,
            carbs.share ?: 0.0,
            fat.share ?: 0.0,
            MacroOnboardingText.split(
                protein.percent ?: 0,
                carbs.percent ?: 0,
                fat.percent ?: 0,
                sheet.strings,
                sheet.locale,
            ),
        )
    }
    BasicText(
        TargetsText.note(screen, sheet.strings, sheet.locale),
        modifier =
            Modifier
                .padding(horizontal = 4.dp)
                .testTag("targets.note")
                // Why they can't be saved is said when it comes, with the keyboard still up.
                .semantics { if (screen.problem != null) liveRegion = LiveRegionMode.Polite },
        style = noteStyle().copy(color = (if (screen.problem == null) Ink.text3 else Ink.ok).resolve()),
    )
}

/** A card's name, and what else there is to say of it at its other end. */
@Composable
private fun Heading(
    title: String,
    detail: String,
) = Row(
    Modifier.fillMaxWidth().padding(horizontal = 4.dp).padding(top = 8.dp),
    horizontalArrangement = Arrangement.SpaceBetween,
) {
    Eyebrow(title, Modifier.weight(1f).alignByBaseline().semantics { heading() })
    BasicText(
        detail,
        Modifier.weight(1f, fill = false).alignByBaseline(),
        style = captionStyle().copy(color = Ink.text3.resolve(), textAlign = TextAlign.End),
    )
}

private fun color(field: String): InkColor =
    when (field) {
        MacroTargetFields.PROTEIN -> Ink.protein
        MacroTargetFields.CARBS -> Ink.carbs
        else -> Ink.fat
    }

@Composable
private fun Dot(
    field: String,
    small: Boolean = false,
) = Box(Modifier.size(if (small) 6.dp else 8.dp).background(color(field).resolve(), CircleShape))

@Composable
private fun Grams(sheet: Sheet) {
    Heading(stringResource(R.string.targets_grams_a_day), stringResource(R.string.targets_share))
    SheetCard {
        for (field in sheet.screen.fields.drop(1)) GramsRow(field, sheet)
    }
    Footnote(stringResource(R.string.targets_follow))
}

/** A macro's name with its share of the calories, and its grams between − and +; under the name at large text. */
@Composable
private fun GramsRow(
    field: MacroTargetsField,
    sheet: Sheet,
) {
    val name: @Composable (Modifier) -> Unit = { modifier ->
        Row(modifier, Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
            Dot(field.id)
            Column {
                BasicText(
                    MacroTodayText.macro(field.id, sheet.strings),
                    style =
                        TextStyle(
                            fontSize = 16.sp,
                            lineHeight = 21.sp,
                            fontWeight = FontWeight.SemiBold,
                            color = Ink.text.resolve(),
                        ),
                )
                BasicText(
                    sheet.percent(field),
                    style = captionStyle().copy(color = Ink.text3.resolve(), fontFeatureSettings = "tnum"),
                )
            }
        }
    }
    if (isStacked(from = LARGE_FONT_SCALE)) {
        Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            name(Modifier)
            GramsField(field, sheet)
        }
    } else {
        Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
            name(Modifier.weight(1f))
            GramsField(field, sheet)
        }
    }
}

@Composable
private fun GramsField(
    field: MacroTargetsField,
    sheet: Sheet,
) = Row(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically) {
    val typing = rememberTyping()
    val style = numeralStyle(24.sp, FontWeight.Bold)
    // Room for three digits as large as they're drawn, and more are smaller, so that nothing beside them moves as they're typed.
    val density = LocalDensity.current
    val room = with(density) { style.fontSize.toDp() } * 2.4f
    val number = written(field, sheet.screen.draft, sheet.locale)
    val shown = (typing.text ?: number).ifEmpty { "0" }
    // Without what the caret takes.
    val sized = style.fitting(shown, with(density) { (room - 6.dp).roundToPx() })
    Step(sheet, field.id, by = -1)
    Row(horizontalArrangement = Arrangement.spacedBy(2.dp)) {
        NumberField(
            number,
            nothing = "0",
            label = TargetsText.label(field.id, sheet.strings),
            tag = "targets.${field.id}",
            sized.copy(color = Ink.text.resolve(), textAlign = TextAlign.End),
            KeyboardType.Number,
            enabled = !sheet.saving,
            typing,
            onType = { sheet.model.type(field.id, it) },
            Modifier
                .width(room)
                .heightIn(min = TOUCH_TARGET)
                .alignByBaseline()
                .savesOnEnter(sheet.onEnter(typing)),
            onFocus = { sheet.model.focus(field.id, it) },
        )
        BasicText(
            stringResource(R.string.targets_grams),
            Modifier.alignByBaseline(),
            style = TextStyle(fontSize = 16.sp, fontWeight = FontWeight.SemiBold, color = Ink.text2.resolve()),
        )
    }
    Step(sheet, field.id, by = 1)
}

/** The numbers these are set beside, how far off the calories are, and the way to start again from them. */
@Composable
private fun Reference(sheet: Sheet) {
    val screen = sheet.screen
    val beside = screen.reference
    val leaveField = rememberLeavingAField()
    Heading(
        TargetsText.reference(screen.source, sheet.strings),
        TargetsText.difference(screen.gap, sheet.strings, sheet.locale),
    )
    SheetCard {
        Column(
            Modifier.fillMaxWidth().testTag("targets.reference").semantics(mergeDescendants = true) {},
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Measure(
                MacroNumbers.whole(beside.kcal, sheet.locale),
                stringResource(R.string.targets_kcal),
                base = 24f,
            )
            FlowRow(
                horizontalArrangement = Arrangement.spacedBy(14.dp),
                verticalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                for ((field, grams) in listOf(
                    MacroTargetFields.PROTEIN to beside.protein,
                    MacroTargetFields.CARBS to beside.carbs,
                    MacroTargetFields.FAT to beside.fat,
                )) {
                    ReferenceGrams(field, grams, sheet)
                }
            }
        }
        if (screen.canStartFrom) {
            InkSecondaryButton(
                stringResource(R.string.targets_start_from_these),
                testTag = "targets.startFromReference",
                enabled = !sheet.saving,
                onClick = {
                    leaveField()
                    sheet.model.startFromReference()
                },
            )
        }
    }
    Footnote(TargetsText.about(screen.source, sheet.strings))
}

@Composable
private fun ReferenceGrams(
    field: String,
    grams: Int,
    sheet: Sheet,
) = Row(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically) {
    Dot(field, small = true)
    BasicText(
        MacroNumbers.whole(grams, sheet.locale) + " " + stringResource(R.string.targets_grams),
        style =
            bodyStyle().copy(
                fontWeight = FontWeight.SemiBold,
                fontFeatureSettings = "tnum",
                color = Ink.text.resolve(),
            ),
    )
    BasicText(TargetsText.inASentence(field, sheet.strings), style = captionStyle().copy(color = Ink.text3.resolve()))
}
