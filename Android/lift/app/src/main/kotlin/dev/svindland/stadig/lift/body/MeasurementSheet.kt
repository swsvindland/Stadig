package dev.svindland.stadig.lift.body

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.Footnote
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkSecondaryButton
import dev.svindland.stadig.design.InkTextField
import dev.svindland.stadig.design.OpensMark
import dev.svindland.stadig.design.SheetCard
import dev.svindland.stadig.design.SheetHeading
import dev.svindland.stadig.design.numberLocale
import dev.svindland.stadig.design.rememberLeavingAField
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.lift.dayPatterns
import dev.svindland.stadig.lift.session.CorrectionSave
import dev.svindland.stadig.lift.session.SectionEyebrow
import dev.svindland.stadig.lift.shared.BodyText
import dev.svindland.stadig.lift.shared.MeasurementFieldView
import dev.svindland.stadig.lift.shared.MeasurementScreen
import dev.svindland.stadig.lift.shared.MeasurementViewModel
import dev.svindland.stadig.lift.sheets.DayRow
import dev.svindland.stadig.lift.sheets.TodaySheetPage
import dev.svindland.stadig.lift.sheets.isEnding
import dev.svindland.stadig.lift.shared.R as SharedR

private const val TAG = "measurements"

/** The page of the sheet that says where the tape goes. */
private const val GUIDE = "guide"

/**
 * A check-in with the tape, iOS's `MeasurementEditor`: the day, every size there is a place for, body weight and body fat, each optional.
 * It's open while [tape] has something open, over Body or over the check-in.
 *
 * A number goes to Swift when its field loses the focus, and ahead of a Save. One it refuses holds the first Save, with the reason said
 * ([CorrectionSave]).
 */
@Composable
internal fun MeasurementSheet(tape: MeasurementViewModel) {
    val state = tape.sheet.collectAsStateWithLifecycle().value ?: return
    val typed by tape.typed.collectAsStateWithLifecycle()
    var guide by rememberSaveable(state.opening) { mutableStateOf(false) }
    val refused = remember { BringIntoViewRequester() }
    TodaySheetPage(
        state,
        TAG,
        onClose = { tape.close(of = state.opening) },
        onDismissProblem = tape::dismissProblem,
        page = if (guide) GUIDE else "",
        onBack = if (guide) ({ guide = false }) else null,
        foot = { screen ->
            if (!guide) {
                CorrectionSave(
                    screen = TAG,
                    // Swift hasn't seen what is being typed, and it may be all there is to save.
                    enabled = (screen.canSave || typed.values.any(String::isNotBlank)) && !state.isEnding,
                    news = screen.refusedNews,
                    reason = stringResource(SharedR.string.measurements_refused),
                    refusedStepper = refused,
                    onSave = tape::save,
                )
            }
        },
    ) { screen ->
        if (guide) {
            MeasuringGuide()
        } else {
            Sizes(screen, typed, tape, refused, state.isEnding) { guide = true }
        }
    }
}

@Composable
private fun Sizes(
    screen: MeasurementScreen,
    typed: Map<String, String>,
    tape: MeasurementViewModel,
    refused: BringIntoViewRequester,
    ending: Boolean,
    onGuide: () -> Unit,
) {
    val field: @Composable (MeasurementFieldView) -> Unit = { field ->
        // The first of them, for the page to bring into view.
        val first = screen.fields.firstOrNull { it.refused }?.field == field.field
        SizeField(
            field,
            screen,
            typed[field.field],
            tape,
            enabled = !ending,
            if (first) Modifier.bringIntoViewRequester(refused) else Modifier,
        )
    }
    SheetHeading(
        eyebrow = BodyText.eyebrow(screen, dayPatterns(), strings(), textLocale()),
        title = stringResource(SharedR.string.measurements_title),
        detail = stringResource(SharedR.string.measurements_detail),
    )
    SheetCard(ofRows = true) {
        DayRow(
            stringResource(SharedR.string.measurements_day),
            screen.draft.day,
            "$TAG.day",
            last = screen.latestDay,
            enabled = !ending,
            onPick = tape::pickDay,
        )
    }
    SheetCard(ofRows = true) {
        GuideRow(onGuide)
    }
    Group(screen, TORSO, SharedR.string.measurements_torso, SharedR.string.measurements_torso_footer, field)
    Group(screen, SIDES, SharedR.string.measurements_limbs, SharedR.string.measurements_limbs_footer, field)
    Group(screen, UNSIDED, SharedR.string.measurements_unsided, footer = null, field)
    val weight =
        if (screen.weightFromHealth) {
            SharedR.string.measurements_weight_from_health
        } else {
            SharedR.string.measurements_weight_footer
        }
    Group(screen, WHOLE, title = null, weight, field)
    if (!screen.isNew) {
        InkSecondaryButton(
            stringResource(SharedR.string.body_delete),
            testTag = "$TAG.delete",
            onClick = tape::delete,
            enabled = !ending,
            destructive = true,
        )
    }
}

/** Opens the page on where the tape goes. A number that's being typed is let go of first, as a tap on any row of a sheet does. */
@Composable
private fun GuideRow(onGuide: () -> Unit) {
    val leaveField = rememberLeavingAField()
    Row(
        Modifier
            .fillMaxWidth()
            .testTag("$TAG.guide")
            .clickable(role = Role.Button) {
                leaveField()
                onGuide()
            }.heightIn(min = 52.dp)
            .padding(vertical = 8.dp),
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        BasicText(
            stringResource(SharedR.string.measurements_guide),
            modifier = Modifier.weight(1f),
            style = TextStyle(fontSize = 17.sp, color = Ink.text.resolve()),
        )
        OpensMark()
    }
}

/** Those of [fields] the check-in has, in Swift's order; nothing where it has none. */
@Composable
private fun Group(
    screen: MeasurementScreen,
    fields: Set<String>,
    title: Int?,
    footer: Int?,
    field: @Composable (MeasurementFieldView) -> Unit,
) {
    val shown = screen.fields.filter { it.field in fields }
    if (shown.isEmpty()) return
    SheetCard {
        title?.let { SectionEyebrow(stringResource(it)) }
        shown.forEach { field(it) }
    }
    footer?.let { Footnote(stringResource(it)) }
}

/** One size: what's [typed] until Swift has read it, then the value there is, and why under it when what was typed can't be one. */
@Composable
private fun SizeField(
    field: MeasurementFieldView,
    screen: MeasurementScreen,
    typed: String?,
    tape: MeasurementViewModel,
    enabled: Boolean,
    modifier: Modifier,
) {
    val locale = numberLocale()
    InkTextField(
        value = typed ?: BodyText.typing(field.value, locale),
        onValueChange = { tape.type(field.field, it) },
        label = BodyText.size(field.field, strings()),
        invalid = field.refused,
        keyboard = KeyboardType.Decimal,
        testTag = "$TAG.${field.field.tag()}",
        modifier = modifier,
        suffix = field.unit(screen),
        message = if (field.refused) stringResource(SharedR.string.measurements_refused) else null,
        written = typed ?: BodyText.written(field.value, locale),
        enabled = enabled,
        onFocusChange = { has -> if (!has) tape.leave(field.field) },
    )
}

/** "waist", iOS's identifier, from "waistCm". */
private fun String.tag() = removeSuffix("Cm").removeSuffix("Kg").removeSuffix("Percent")

@Composable
private fun MeasurementFieldView.unit(screen: MeasurementScreen): String =
    when (field) {
        "weightKg" -> stringResource(BodyText.weightSymbol(screen.weightUnit))
        "bodyFatPercent" -> "%"
        else -> stringResource(BodyText.lengthSymbol(screen.lengthUnit))
    }

private val TORSO = setOf("neckCm", "shouldersCm", "chestCm", "waistCm", "naturalWaistCm", "hipsCm", "glutesCm")
private val SIDES = setOf("armLeftCm", "armRightCm", "thighLeftCm", "thighRightCm", "calfLeftCm", "calfRightCm")
private val UNSIDED = setOf("armCm", "thighCm", "calfCm")
private val WHOLE = setOf("weightKg", "bodyFatPercent")
