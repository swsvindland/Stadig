package dev.svindland.stadig.lift.onboarding

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkSegmented
import dev.svindland.stadig.design.InkTextField
import dev.svindland.stadig.design.StepHeading
import dev.svindland.stadig.design.numberLocale
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.shared.OnboardingScreen
import dev.svindland.stadig.lift.shared.OnboardingState
import dev.svindland.stadig.lift.shared.OnboardingText
import dev.svindland.stadig.lift.shared.OnboardingViewModel
import dev.svindland.stadig.lift.shared.R as SharedR

/**
 * A few basics: the sex the standards use, birth year, height, body weight and the two optional measurements. Each
 * field sends what is typed as it is typed and Swift reads it (any script's digits, one '.', ',' or '٫'); nothing is
 * parsed here. Not focused, a field shows Swift's value in the locale's own format, or, if Swift refused what was
 * typed, the person's own text with the reason under it, until they type that field again.
 */
@Composable
fun BodyStep(
    screen: OnboardingScreen,
    state: OnboardingState,
    viewModel: OnboardingViewModel,
) {
    StepHeading(stringResource(R.string.onboarding_body_title), stringResource(R.string.onboarding_body_detail))
    val answers = screen.answers
    val locale = numberLocale()
    val length = if (answers.lengthUnit == "inch") R.string.onboarding_unit_in else R.string.onboarding_unit_cm
    val weight = if (answers.weightUnit == "lb") SharedR.string.unit_lb else SharedR.string.unit_kg
    val lengthUnit = stringResource(length)
    val weightUnit = stringResource(weight)
    val strings = strings()
    val notANumber = stringResource(R.string.onboarding_body_not_a_number)

    fun field(
        name: String,
        shown: Double?,
    ) = Shown(name, OnboardingText.measurement(shown, locale), state.refused[name])

    Block(stringResource(R.string.onboarding_body_you), null) {
        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
            val standards = stringResource(R.string.onboarding_body_standards_for)
            BasicText(standards, style = TextStyle(fontSize = 15.sp, color = Ink.text2.resolve()))
            InkSegmented(
                options = screen.sexes.map { it.id to it.label },
                selected = answers.sex,
                testTagPrefix = "onboarding.sex",
                onSelect = { picked -> viewModel.change { it.copy(sex = picked) } },
                modifier = Modifier.testTag("onboarding.sex"),
                groupLabel = standards,
            )
        }
        BodyField(
            Shown(
                "birthYear",
                OnboardingText.measurement(answers.birthYear?.toDouble(), locale),
                state.refused["birthYear"],
            ),
            label = stringResource(R.string.onboarding_body_birth_year),
            testTag = "onboarding.birthYear",
            keyboard = KeyboardType.Number,
            suffix = null,
            message = OnboardingText.birthYearRange(screen.birthYears, strings),
            placeholder = stringResource(R.string.onboarding_body_birth_year_hint),
            screen = screen,
            viewModel = viewModel,
        )
        BodyField(
            field("height", screen.shown.height),
            stringResource(R.string.onboarding_body_height),
            "onboarding.height",
            KeyboardType.Decimal,
            lengthUnit,
            OnboardingText.heightRange(screen.heights, answers.lengthUnit, strings),
            screen = screen,
            viewModel = viewModel,
        )
        BodyField(
            field("bodyweight", screen.shown.bodyweight),
            stringResource(R.string.onboarding_body_bodyweight),
            "onboarding.bodyweight",
            KeyboardType.Decimal,
            weightUnit,
            notANumber,
            screen = screen,
            viewModel = viewModel,
        )
    }
    Block(stringResource(R.string.onboarding_body_measurements), stringResource(R.string.onboarding_optional)) {
        BodyField(
            field("waist", screen.shown.waist),
            stringResource(R.string.onboarding_body_waist),
            "onboarding.waist",
            KeyboardType.Decimal,
            lengthUnit,
            notANumber,
            screen = screen,
            viewModel = viewModel,
        )
        BodyField(
            field("shoulders", screen.shown.shoulders),
            stringResource(R.string.onboarding_body_shoulders),
            "onboarding.shoulders",
            KeyboardType.Decimal,
            lengthUnit,
            notANumber,
            screen = screen,
            viewModel = viewModel,
        )
    }
}

/** What a field has to show when it isn't being typed in: Swift's value as text, and the text Swift refused, if any. */
private class Shown(
    val field: String,
    val value: String,
    val refused: String?,
)

/**
 * One field. While it has focus (and until Swift has answered the last thing typed) it shows what the person typed;
 * after, the text Swift refused with its message, or Swift's value.
 */
@Composable
private fun BodyField(
    shown: Shown,
    label: String,
    testTag: String,
    keyboard: KeyboardType,
    suffix: String?,
    message: String,
    placeholder: String = "—",
    screen: OnboardingScreen,
    viewModel: OnboardingViewModel,
) {
    var focused by remember { mutableStateOf(false) }
    var typed by remember { mutableStateOf("") }
    // The screen on show when the text was typed: while it still is, Swift hasn't answered it, so the field shows the
    // typed text. Any answer is a new screen, so this ends however quickly busy came and went.
    var typedOn by remember { mutableStateOf<OnboardingScreen?>(null) }
    val waiting = typedOn != null && typedOn === screen
    val atRest = shown.refused ?: shown.value
    InkTextField(
        value = if (focused || waiting) typed else atRest,
        onValueChange = {
            typed = it
            typedOn = screen
            viewModel.typed(shown.field, it)
        },
        label = label,
        invalid = shown.refused != null,
        keyboard = keyboard,
        testTag = testTag,
        suffix = suffix,
        message = if (shown.refused != null) message else null,
        placeholder = placeholder,
        onFocusChange = { has ->
            if (has && !focused) typed = atRest
            focused = has
        },
        modifier = Modifier.fillMaxWidth(),
    )
}
