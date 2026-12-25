package dev.svindland.stadig.lift.sheets

import androidx.compose.runtime.Composable
import dev.svindland.stadig.lift.shared.Bounds
import dev.svindland.stadig.design.StepperRow as SharedStepperRow

/** `:design`'s stepper within [bounds], as Swift gives them. */
@Composable
internal fun StepperRow(
    text: String,
    bounds: Bounds,
    value: Int,
    tagPrefix: String,
    lowerLabel: String,
    higherLabel: String,
    onChange: (Int) -> Unit,
) = SharedStepperRow(
    text,
    bounds.lower..bounds.upper,
    bounds.step,
    value,
    tagPrefix,
    lowerLabel,
    higherLabel,
    onChange,
)
