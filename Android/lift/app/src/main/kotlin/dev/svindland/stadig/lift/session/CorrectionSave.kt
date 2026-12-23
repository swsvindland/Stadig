package dev.svindland.stadig.lift.session

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.res.stringResource
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.shared.RefusedNumber

/**
 * Save, at the foot of a correction: a set's or a cardio piece's. A tap doesn't take the focus from a field in touch mode, so it lets go
 * of it first, and what is typed there is sent in the queue before the Save. The sheet stays until Swift's answer closes the correction.
 *
 * Swift holds a Save over a number it [refused]. The keyboard may cover that field, or the page be scrolled past it, so the [reason] is
 * said and its stepper ([refusedStepper]) brought into view: when one is refused, and again at each Save while there is one.
 */
@Composable
internal fun CorrectionSave(
    screen: String,
    enabled: Boolean,
    refused: List<RefusedNumber>,
    reason: String?,
    refusedStepper: BringIntoViewRequester,
    onSave: () -> Unit,
) {
    val focus = LocalFocusManager.current
    // A page made again has said what it had.
    var before by remember { mutableStateOf(refused) }
    var saves by remember { mutableIntStateOf(0) }
    var announcement by remember { mutableStateOf(Announcement("", 0)) }

    suspend fun tell() {
        reason?.let { announcement = announcement.say(it) }
        // The reason under the stepper is part of what is brought into view, once it's laid out.
        withFrameNanos {}
        refusedStepper.bringIntoView()
    }
    LaunchedEffect(refused) {
        val isNews = refused.any { it !in before }
        before = refused
        if (isNews) tell()
    }
    LaunchedEffect(saves) {
        if (saves > 0 && refused.isNotEmpty()) tell()
    }
    Box {
        InkButton(
            stringResource(R.string.edit_save),
            enabled = enabled,
            testTag = "$screen.save",
            onClick = {
                focus.clearFocus()
                saves++
                onSave()
            },
        )
        Said(announcement, tag = "$screen.announcement")
    }
}

/** On a stepper: it's the one [CorrectionSave] brings into view while its number [isRefused]. The dock, always in view, has no [stepper]. */
internal fun Modifier.refusedStepper(
    stepper: BringIntoViewRequester?,
    isRefused: Boolean,
) = if (isRefused && stepper != null) bringIntoViewRequester(stepper) else this
