package dev.svindland.stadig.lift.shared

import java.math.RoundingMode
import java.text.NumberFormat
import java.util.Locale

// A load in words, from the kind, amount and unit Swift sends: iOS's words around the number (Format.load on the
// phone, WatchFormat.loadParts on the watch). Presentation only: the kind and the number are Swift's.

/**
 * A load's number as the person reads it: the locale's digits and separators, at most two decimals ("82.5", "220.46",
 * "20"), and a tie rounded to the even digit, as iOS's formatter (ICU) rounds.
 */
fun formatLoadNumber(
    amount: Double,
    locale: Locale,
): String =
    NumberFormat
        .getNumberInstance(locale)
        .apply {
            minimumFractionDigits = 0
            maximumFractionDigits = 2
            roundingMode = RoundingMode.HALF_EVEN
        }.format(amount)

/** The phone's words for a load of this kind, from iOS's Format.load; null for None, which says nothing there. */
fun LoadKind.textRes(): Int? =
    when (this) {
        LoadKind.External -> R.string.load_external
        LoadKind.PerHand -> R.string.load_each
        LoadKind.Added -> R.string.load_added
        LoadKind.Assisted -> R.string.load_assist
        LoadKind.Bodyweight -> R.string.bodyweight
        LoadKind.Pick -> R.string.pick_weight
        LoadKind.None -> null
    }

/** The unit as it's written after a number. */
fun WeightUnit.symbolRes(): Int =
    when (this) {
        WeightUnit.Kg -> R.string.unit_kg
        WeightUnit.Lb -> R.string.unit_lb
    }

/** A number and the words beside it: ("82.5", "kg"), ("+10", "kg added"), ("BW", "bodyweight"). */
data class LoadParts(
    val numeral: String,
    val words: String,
)

/**
 * The load in one line, as iOS's Format.load writes it: "82.5 kg", "12 kg each", "+10 kg", "20 kg assist",
 * "Bodyweight", "Pick a weight". Null for None: the phone says nothing about an exercise with no load to speak of.
 */
fun LoadView.line(
    locale: Locale,
    strings: Strings,
): String? {
    val number = number(locale)
    val shown = if (number == null && kind != LoadKind.Bodyweight) LoadKind.Pick else kind
    val res = shown.textRes() ?: return null
    return if (number == null) strings.get(res) else strings.get(res, number, strings.get(unit.symbolRes()))
}

/**
 * The load as the phone's big figure shows it, as iOS's scoreboard splits Format.load at its first space: ("82.5",
 * "kg"), ("12", "kg each"), ("+10", "kg"), ("20", "kg assist"). Null when the load is words alone or nothing: the reps
 * take the figure, and [line] says the words.
 */
fun LoadView.figure(
    locale: Locale,
    strings: Strings,
): LoadParts? {
    val number = number(locale) ?: return null
    val symbol = strings.get(unit.symbolRes())
    val words =
        when (kind) {
            LoadKind.External, LoadKind.Added -> symbol
            LoadKind.PerHand -> strings.get(R.string.load_word_each, symbol)
            LoadKind.Assisted -> strings.get(R.string.load_word_assist, symbol)
            LoadKind.Pick, LoadKind.Bodyweight, LoadKind.None -> return null
        }
    return LoadParts(numeral(number, strings), words)
}

/**
 * The load as the watch's set face shows it, a numeral and the word beside it, as WatchFormat.loadParts does: ("70",
 * "kg"), ("20", "kg each"), ("+10", "kg added"), ("20", "kg assist"), ("BW", "bodyweight"), ("–", "pick a weight").
 * None shows its number with the unit, as the Watch app's does.
 */
fun LoadView.watchParts(
    locale: Locale,
    strings: Strings,
): LoadParts {
    if (kind == LoadKind.Bodyweight) {
        return LoadParts(strings.get(R.string.load_bodyweight_short), strings.get(R.string.bodyweight_word))
    }
    val number = number(locale)
    if (number == null) return LoadParts(strings.get(R.string.no_load_numeral), strings.get(R.string.pick_weight_word))
    val symbol = strings.get(unit.symbolRes())
    val words =
        when (kind) {
            LoadKind.PerHand -> strings.get(R.string.load_word_each, symbol)
            LoadKind.Added -> strings.get(R.string.load_word_added, symbol)
            LoadKind.Assisted -> strings.get(R.string.load_word_assist, symbol)
            LoadKind.External, LoadKind.None, LoadKind.Pick, LoadKind.Bodyweight -> symbol
        }
    return LoadParts(numeral(number, strings), words)
}

/** The number as the big figure shows it: with its sign when the weight is added to the body ("+10"). */
private fun LoadView.numeral(
    number: String,
    strings: Strings,
): String = if (kind == LoadKind.Added) strings.get(R.string.load_added_numeral, number) else number

/**
 * The amount as the locale writes it, or null for a load that is words alone. Swift sends a number with every kind but
 * Pick and Bodyweight (ContractTests); one that came without would read as a weight to pick, as LoadReading reads a
 * missing weight, rather than fail to format.
 */
private fun LoadView.number(locale: Locale): String? =
    amount
        ?.takeIf { kind != LoadKind.Pick && kind != LoadKind.Bodyweight }
        ?.let { formatLoadNumber(it, locale) }
