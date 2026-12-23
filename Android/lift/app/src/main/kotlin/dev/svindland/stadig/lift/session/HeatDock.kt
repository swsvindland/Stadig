package dev.svindland.stadig.lift.session

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.InkStepper
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.LocalIncreasedContrast
import dev.svindland.stadig.design.NumeralText
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.shared.EditNumber
import dev.svindland.stadig.lift.shared.HeatView
import dev.svindland.stadig.lift.shared.LiveText
import dev.svindland.stadig.lift.shared.LoggerView
import dev.svindland.stadig.lift.shared.Rating
import dev.svindland.stadig.lift.shared.SessionActions
import dev.svindland.stadig.lift.shared.SessionRequest
import dev.svindland.stadig.lift.sources.SourcesLink
import dev.svindland.stadig.lift.shared.R as SharedR

private const val HEAT_CLOCK_SP = 40
private const val HEAT_RATING_HEIGHT = 64

/**
 * The sauna or steam room: read the thermometer, and the time follows from the last session and how it felt; afterwards, how
 * this one felt. The reading is optional: left alone it is the last one, or the usual the first time. The minutes, the end of
 * the countdown and the reading shown are Swift's (the end is its own once Start is tapped, and gone once Done is); this puts
 * them in words and sends what was tapped. A reading that was refused holds the first Done, since the thermometer goes with it.
 */
@Composable
internal fun HeatDock(
    heat: HeatView,
    logger: LoggerView,
    send: (SessionRequest) -> Unit,
    onLogging: () -> Unit,
    refusedStepper: BringIntoViewRequester,
) {
    fun ask(
        action: String,
        text: String? = null,
        rating: String? = null,
    ) = SessionRequest.of(action, itemID = logger.itemID, setID = logger.setID, text = text, rating = rating)
    if (heat.finished) {
        HowWasIt { rating ->
            onLogging()
            send(ask(SessionActions.HEAT_RATE, rating = rating.raw))
        }
        return
    }
    val strings = strings()
    val isRefused = logger.isRefused(EditNumber.Temperature)
    val started = heat.startedMillis
    val ends = heat.endsAtMillis
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        InkStepper(
            value = LiveText.temperature(heat.shown, heat.fahrenheit, strings),
            label = stringResource(R.string.heat_thermometer),
            onMinus = { send(ask(SessionActions.HEAT_COOLER)) },
            onPlus = { send(ask(SessionActions.HEAT_HOTTER)) },
            onEntry = { send(ask(SessionActions.HEAT_TYPE, text = it)) },
            tag = "heat.thermometer",
            modifier = Modifier.refusedStepper(refusedStepper, isRefused),
            entry = heat.shown.toString(),
            error = if (isRefused) stringResource(R.string.logger_refused) else null,
            minusLabel = stringResource(R.string.heat_cooler),
            plusLabel = stringResource(R.string.heat_hotter),
            typeLabel = stringResource(R.string.heat_type_reading),
        )
        Row(
            Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.Bottom,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            BasicText(
                stringResource(R.string.heat_aim_for),
                style = TextStyle(fontSize = 15.sp, color = Ink.text2.resolve()),
                modifier = Modifier.padding(bottom = 4.dp),
            )
            RunsText(LiveText.heatAim(heat.minutes, strings), figureSp = 30f, modifier = Modifier.testTag("heat.aim"))
        }
        BasicText(
            LiveText.heat(heat.explanation, heat.fahrenheit, strings),
            modifier = Modifier.fillMaxWidth().testTag("heat.explanation"),
            style = TextStyle(fontSize = 12.sp, lineHeight = 16.sp, color = Ink.text3.resolve()),
        )
        if (started != null) {
            if (ends != null) {
                val now by tickingNow(alignedTo = ends, until = ends)
                val clock = LiveText.clock(secondsLeft(ends, now))
                val spoken = stringResource(R.string.logger_timer_left)
                NumeralText(
                    clock,
                    base = HEAT_CLOCK_SP.sp,
                    weight = FontWeight.ExtraBold,
                    modifier =
                        Modifier.fillMaxWidth().testTag("heat.clock").semantics {
                            contentDescription =
                                "$spoken $clock"
                        },
                )
            }
            InkButton(
                stringResource(R.string.logger_done),
                enabled = true,
                testTag = "heat.done",
                onClick = { send(ask(SessionActions.HEAT_DONE)) },
            )
        } else {
            InkButton(
                LiveText.heatStart(heat.minutes, strings),
                enabled = true,
                testTag = "heat.start",
                onClick = { send(ask(SessionActions.HEAT_START)) },
            )
        }
        BasicText(
            stringResource(R.string.heat_warning),
            style = TextStyle(fontSize = 11.sp, lineHeight = 15.sp, color = Ink.text3.resolve()),
        )
        SourcesLink("heat")
    }
}

/** How the sauna felt: Easy, Just right and Too much, each with what it means; three across, or one under another at large text. */
@Composable
private fun HowWasIt(onRate: (Rating) -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Eyebrow(stringResource(R.string.heat_how_was_it))
        val ratings = listOf(Rating.Easy, Rating.JustRight, Rating.Missed)
        if (largeText()) {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                for (rating in ratings) HeatRating(rating, onRate, Modifier.fillMaxWidth())
            }
        } else {
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                for (rating in ratings) HeatRating(rating, onRate, Modifier.weight(1f))
            }
        }
    }
}

@Composable
private fun HeatRating(
    rating: Rating,
    onRate: (Rating) -> Unit,
    modifier: Modifier,
) {
    val strings = strings()
    val filled = rating == Rating.JustRight
    val label =
        stringResource(
            when (rating) {
                Rating.Easy -> R.string.heat_easy
                Rating.JustRight -> R.string.heat_just_right
                Rating.Missed -> R.string.heat_too_much
            },
        )
    val detail =
        stringResource(
            when (rating) {
                Rating.Easy -> R.string.heat_easy_detail
                Rating.JustRight -> R.string.heat_just_right_detail
                Rating.Missed -> R.string.heat_too_much_detail
            },
        )
    val spoken = strings.get(SharedR.string.rating_spoken, label, detail)
    val dot =
        when (rating) {
            Rating.Easy -> Ink.good
            Rating.JustRight -> Ink.ok
            Rating.Missed -> Ink.bad
        }.resolve()
    val tag =
        when (rating) {
            Rating.Easy -> "heat.ratingGreen"
            Rating.JustRight -> "heat.ratingOrange"
            Rating.Missed -> "heat.ratingRed"
        }
    val words = (if (filled) Ink.onAccent else Ink.text).resolve()
    val small =
        if (filled) {
            Ink.onAccent.resolve().copy(
                alpha = if (LocalIncreasedContrast.current) 1f else 0.85f,
            )
        } else {
            Ink.text2.resolve()
        }
    Column(
        modifier
            .heightIn(min = HEAT_RATING_HEIGHT.dp)
            .clip(RoundedCornerShape(16.dp))
            .background(if (filled) LocalAccent.current.resolve() else Ink.raised.resolve())
            .testTag(tag)
            .clickable(role = Role.Button) { onRate(rating) }
            .semantics { contentDescription = spoken }
            .padding(horizontal = 4.dp, vertical = 8.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(4.dp, Alignment.CenterVertically),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            if (!filled) Box(Modifier.size(8.dp).clip(CircleShape).background(dot))
            BasicText(
                label,
                style =
                    TextStyle(
                        fontSize = 15.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = words,
                        textAlign = TextAlign.Center,
                    ),
            )
        }
        BasicText(detail, style = TextStyle(fontSize = 12.sp, color = small, textAlign = TextAlign.Center))
    }
}
