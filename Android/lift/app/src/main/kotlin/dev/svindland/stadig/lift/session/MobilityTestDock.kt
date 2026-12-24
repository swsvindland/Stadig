package dev.svindland.stadig.lift.session

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Covers
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.LocalCovers
import dev.svindland.stadig.design.ignoringSecondTap
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.shared.LoggerView
import dev.svindland.stadig.lift.shared.MobilityTestView
import dev.svindland.stadig.lift.shared.SessionActions
import dev.svindland.stadig.lift.shared.SessionRequest
import dev.svindland.stadig.lift.sheets.MenuRow
import dev.svindland.stadig.lift.sheets.SwitchRow
import dev.svindland.stadig.lift.today.stacksForLargeText

private const val TAG = "mobilityTest"
private const val RATING_SP = 17
private const val RATING_SMALLEST_SP = 12
private val RATING_GAP = 8.dp

/**
 * The session's mobility test, as iOS's `MobilityTestControls`: a hold's clock or the ratings, whether it hurt, and Save. How it's done
 * is on the page above ([HowItsDone]). Nothing is saved by the tap on a rating, unlike a set's: pain is part of the answer and has to be
 * able to come after it. What is picked, held and still needed is Swift's; each tap is a request that names the test's set. A hold whose
 * time is up is [onHoldRanOut]'s to stop and to tell of.
 */
@Composable
internal fun MobilityTestDock(
    test: MobilityTestView,
    logger: LoggerView,
    send: (SessionRequest) -> Unit,
    onHoldRanOut: () -> Unit,
) {
    fun tap(
        action: String,
        place: Int? = null,
        painful: Boolean? = null,
    ) = send(
        SessionRequest.of(
            action,
            itemID = logger.itemID,
            setID = logger.setID,
            place = place,
            painful = painful,
        ),
    )
    val covers = remember { Covers() }
    CompositionLocalProvider(LocalCovers provides covers) {
        Column(
            // The second tap of a double tap on Stop would land on "It hurt", which comes up where Stop was.
            Modifier.ignoringSecondTap(listOf(logger.setID, test.holdStep, covers.gone)),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Eyebrow(
                logger.testBest?.let { stringResource(R.string.test_eyebrow_best, it) }
                    ?: stringResource(R.string.test_eyebrow),
                modifier = Modifier.testTag("$TAG.heading"),
            )
            when {
                test.timed -> {
                    HoldControls(
                        test,
                        TAG,
                        onStart = { tap(SessionActions.TEST_START) },
                        onStop = { tap(SessionActions.TEST_STOP) },
                        onRanOut = onHoldRanOut,
                    )
                }

                // One row at large text, where the buttons would push the page off the screen.
                largeText() -> {
                    RatingMenu(stringResource(R.string.test_result), test, "$TAG.ratings", stacks = false) {
                        tap(SessionActions.TEST_RATE, place = it)
                    }
                }

                else -> {
                    RatingButtons(test) { tap(SessionActions.TEST_RATE, place = it) }
                }
            }
            HurtRow(test, "$TAG.hurt") { tap(SessionActions.TEST_HURT, painful = it) }
            PainNeedsResult(test, "$TAG.needsResult")
            // A hold's one button is its clock's until there's something to save.
            if (!test.timed || test.heldSeconds != null) {
                InkButton(
                    stringResource(R.string.test_save),
                    enabled = test.hasResult,
                    testTag = "$TAG.save",
                    onClick = { tap(SessionActions.TEST_SAVE) },
                )
            }
        }
    }
}

/** Worst first, read left to right: four in two rows of two, the toe touch's five in three and two. */
@Composable
private fun RatingButtons(
    test: MobilityTestView,
    onRate: (Int) -> Unit,
) {
    val columns = (test.ratings.size + 1) / 2
    Column(verticalArrangement = Arrangement.spacedBy(RATING_GAP)) {
        for (row in test.ratings.withIndex().chunked(columns)) {
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(RATING_GAP)) {
                for ((place, words) in row) {
                    RatingButton(words, "$TAG.rating$place", place == test.rating, Modifier.weight(1f)) {
                        onRate(place)
                    }
                }
                repeat(columns - row.size) { Spacer(Modifier.weight(1f)) }
            }
        }
    }
}

@Composable
private fun RatingButton(
    words: String,
    tag: String,
    picked: Boolean,
    modifier: Modifier,
    onClick: () -> Unit,
) {
    Box(
        modifier
            .heightIn(min = 48.dp)
            .clip(RoundedCornerShape(16.dp))
            .background(if (picked) LocalAccent.current.resolve() else Ink.raised.resolve())
            .testTag(tag)
            .clickable(role = Role.Button, onClick = onClick)
            .semantics { selected = picked }
            .padding(horizontal = 6.dp, vertical = 8.dp),
        contentAlignment = Alignment.Center,
    ) {
        BasicText(
            words,
            maxLines = 1,
            style =
                TextStyle(
                    fontSize = RATING_SP.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = (if (picked) Ink.onAccent else Ink.text).resolve(),
                ),
            autoSize = TextAutoSize.StepBased(minFontSize = RATING_SMALLEST_SP.sp, maxFontSize = RATING_SP.sp),
        )
    }
}

/** A rated test's result as a row that opens a menu of its ratings, with "—" to take the pick back. [onRate] is told the place, or null. */
@Composable
internal fun RatingMenu(
    label: String,
    test: MobilityTestView,
    tag: String,
    stacks: Boolean = stacksForLargeText(),
    onRate: (Int?) -> Unit,
) = MenuRow(
    label,
    options =
        listOf<Pair<Int?, String>>(null to stringResource(R.string.test_no_result)) +
            test.ratings.withIndex().map { it.index to it.value },
    selected = test.rating,
    tag = tag,
    optionTag = { if (it == null) "$tag.none" else "$tag.$it" },
    stacks = stacks,
    onPick = onRate,
)

/** "It hurt". */
@Composable
internal fun HurtRow(
    test: MobilityTestView,
    tag: String,
    onChange: (Boolean) -> Unit,
) = SwitchRow(stringResource(R.string.test_it_hurt), test.painful, tag, onChange)

/** It hurt and there's nothing yet to keep the pain with: what to give, in the test's own terms. */
@Composable
internal fun PainNeedsResult(
    test: MobilityTestView,
    tag: String,
) {
    if (!test.needsResult) return
    BasicText(
        if (test.timed) {
            stringResource(R.string.test_pain_needs_time)
        } else {
            stringResource(R.string.test_pain_needs_rating, test.ratings.firstOrNull().orEmpty())
        },
        modifier = Modifier.testTag(tag),
        style = TextStyle(fontSize = 12.sp, lineHeight = 16.sp, color = Ink.words(Ink.ok).resolve()),
    )
}

/** On the test's page in place of the sets: how it's done, which the dock has no room for. */
@Composable
internal fun HowItsDone(instructions: String) {
    Column(
        Modifier
            .fillMaxWidth()
            .inkCard()
            .padding(14.dp)
            .testTag("session.instructions"),
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Eyebrow(stringResource(R.string.test_how))
        BasicText(
            instructions,
            style = TextStyle(fontSize = 17.sp, lineHeight = 22.sp, color = Ink.text.resolve()),
        )
    }
}
