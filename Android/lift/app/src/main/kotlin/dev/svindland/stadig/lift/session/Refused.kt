package dev.svindland.stadig.lift.session

import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.shared.CardioField
import dev.svindland.stadig.lift.shared.CardioFieldView
import dev.svindland.stadig.lift.shared.EditNumber
import dev.svindland.stadig.lift.shared.RefusedNumber

/**
 * Tells what Swift refused of the numbers in the dock or a correction, each time there is [news] of it: a number typed as something it
 * can't be, or a tap that logs or saves held over one. The keyboard may cover that field, or the page be scrolled past it, so the
 * [reason] is said, and its [stepper] brought into view. Swift decides when it's news, so a tap that brings the number with it says it once.
 */
@Composable
internal fun RefusalNews(
    news: Int,
    reason: String?,
    stepper: BringIntoViewRequester,
    say: (String) -> Unit,
) {
    // A page made again has said what it had.
    var before by remember { mutableIntStateOf(news) }
    val words by rememberUpdatedState(reason)
    val tell by rememberUpdatedState(say)
    LaunchedEffect(news) {
        if (news == before) return@LaunchedEffect
        before = news
        tell(words ?: return@LaunchedEffect)
        // The reason under the stepper is part of what is brought into view, once it's laid out.
        withFrameNanos {}
        stepper.bringIntoView()
    }
}

/** Why the number that's the news was [refused], the last: one of a [cardio] piece's says what it can be. Null with none. */
@Composable
internal fun refusedReason(
    refused: List<RefusedNumber>,
    cardio: List<CardioFieldView>?,
): String? {
    val number = refused.lastOrNull()?.number ?: return null
    return cardio?.find { it.field.number() == number }?.accepts ?: stringResource(R.string.logger_refused)
}

/**
 * The numbers Swift refused, in the dock or in a correction ([all], the last of them the news), and the one [stepper] to scroll to.
 * They're made anew each time the page is drawn: equal when the numbers are, so that what takes them can be skipped.
 */
@Stable
internal data class RefusedNumbers(
    val all: List<RefusedNumber>,
    val stepper: BringIntoViewRequester,
) {
    fun has(
        number: EditNumber,
        part: Int? = null,
    ) = RefusedNumber(number, part) in all
}

/**
 * On the stepper of a [number]: it's the one [RefusalNews] brings into view while that number is the last of [refused], the one whose
 * reason is said. With two refused at once, the other may be far from it. In the dock it [staysInSight] and [keepsItsRoom] besides.
 */
@Composable
internal fun Modifier.refusedStepper(
    refused: RefusedNumbers,
    number: EditNumber,
    part: Int? = null,
): Modifier {
    val inSight = staysInSight().keepsItsRoom(refused.has(number, part))
    val isNews = refused.all.lastOrNull() == RefusedNumber(number, part)
    return if (isNews) inSight.bringIntoViewRequester(refused.stepper) else inSight
}

/** What a field is called among the refused numbers. */
internal fun CardioField.number() =
    when (this) {
        CardioField.Intensity -> EditNumber.Intensity
        CardioField.Amount -> EditNumber.Amount
        CardioField.Setting -> EditNumber.Setting
        CardioField.Minutes -> EditNumber.Minutes
    }
