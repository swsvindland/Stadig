package dev.svindland.stadig.lift.sheets

import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.res.stringResource
import dev.svindland.stadig.design.PickerWords
import dev.svindland.stadig.design.clockHas24Hours
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.bestPattern
import dev.svindland.stadig.lift.dayPatterns
import dev.svindland.stadig.lift.shared.DayText
import java.time.ZoneId
import dev.svindland.stadig.design.DayRow as SharedDayRow
import dev.svindland.stadig.design.MomentRow as SharedMomentRow
import dev.svindland.stadig.lift.shared.R as SharedR

// `:design`'s pickers with Stadig Lift's words, and its days as `DayText` writes them.

@Composable
private fun pickerWords() = PickerWords(stringResource(SharedR.string.sheet_cancel), stringResource(R.string.picker_ok))

/** A day to pick, "2026-12-16" as Swift writes it, from [first] to [last]. */
@Composable
internal fun DayRow(
    label: String,
    day: String,
    tag: String,
    first: String? = null,
    last: String? = null,
    enabled: Boolean = true,
    onPick: (String) -> Unit,
) {
    val locale = textLocale()
    val written = DayText.date(day, dayPatterns(), locale)
    SharedDayRow(label, day, written, tag, pickerWords(), locale, first, last, enabled, onPick)
}

/** A moment to pick, up to [latest], said as the phone writes a time in [zone]. */
@Composable
internal fun MomentRow(
    label: String,
    millis: Long,
    latest: Long,
    zone: ZoneId,
    tag: String,
    enabled: Boolean,
    onPick: (Long) -> Unit,
) {
    val locale = textLocale()
    val hours24 = clockHas24Hours()
    val pattern = remember(locale, hours24) { bestPattern(locale, if (hours24) "yMMMdHm" else "yMMMdhm") }
    val written = DayText.moment(millis, zone, pattern, locale)
    SharedMomentRow(label, millis, written, zone, tag, pickerWords(), locale, latest, enabled, onPick)
}
