package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.design.Strings
import java.math.RoundingMode
import java.text.NumberFormat
import java.util.Locale

// A load in words, from the kind, amount and unit Swift sends: iOS's words around the number (Format.load on the
// phone, WatchFormat.loadParts on the watch). Presentation only: the kind and the number are Swift's.

/** What a thread keeps a format by. */
private data class FormatKey(
    val locale: Locale,
    val digits: Int,
    val grouped: Boolean = true,
)

/**
 * The number formats this thread has made, one for each locale and most decimals: a `NumberFormat` is costly to make and
 * isn't safe to share between threads, so each thread keeps its own (the main thread's, which composes, and the test's).
 */
private val numberFormats: ThreadLocal<HashMap<FormatKey, NumberFormat>> = ThreadLocal.withInitial { HashMap() }

private fun formatsOfThisThread(): HashMap<FormatKey, NumberFormat> =
    checkNotNull(numberFormats.get()) {
        "Made with an initial value"
    }

/**
 * The format for numbers of up to [digits] decimals in [locale]: the locale's digits and separators, and a tie rounded to
 * the even digit, as iOS's formatter (ICU) rounds. Made once for each locale and digits on a thread, and found again after.
 * [grouped] keeps the thousands apart.
 */
internal fun numberFormat(
    locale: Locale,
    digits: Int,
    grouped: Boolean = true,
): NumberFormat =
    formatsOfThisThread().getOrPut(FormatKey(locale, digits, grouped)) {
        NumberFormat.getNumberInstance(locale).apply {
            minimumFractionDigits = 0
            maximumFractionDigits = digits
            roundingMode = RoundingMode.HALF_EVEN
            isGroupingUsed = grouped
        }
    }

/**
 * A number as the person reads it, with at most [digits] decimals and none that aren't needed ("82.5", "6.9", "20"): iOS's
 * `Format.number`. A load takes two ([formatLoadNumber]); an estimate or a total takes one.
 */
fun formatNumber(
    amount: Double,
    digits: Int,
    locale: Locale,
): String = numberFormat(locale, digits).format(amount)

/** The key of the percent format among a thread's formats: a number of decimals can't be negative. */
private const val PERCENT_KEY = -1

/** A share as the locale writes it, to the whole percent: iOS's `Format.percent` ("73%"). */
fun formatPercent(
    share: Double,
    locale: Locale,
): String =
    formatsOfThisThread()
        .getOrPut(FormatKey(locale, PERCENT_KEY)) {
            NumberFormat.getPercentInstance(locale).apply {
                minimumFractionDigits = 0
                maximumFractionDigits = 0
            }
        }.format(share)

/** A load's number as the person reads it: at most two decimals ("82.5", "220.46", "20"). */
fun formatLoadNumber(
    amount: Double,
    locale: Locale,
): String = formatNumber(amount, LOAD_DIGITS, locale)

/** The same to begin a field with, "1250": Swift reads a load's one mark as its decimal's, so the thousands go without. */
fun loadToTypeOver(
    amount: Double,
    locale: Locale,
): String = numberFormat(locale, LOAD_DIGITS, grouped = false).format(amount)

/** The decimals a load is written to: iOS's `Format.number(_, digits: 2)`. */
internal const val LOAD_DIGITS = 2

/** The phone's words for a load of this kind, from iOS's Format.load; null for None, which shows nothing. */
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
 * "Bodyweight", "Pick a weight". Null for None: the set shows its reps alone.
 */
fun LoadView.line(
    locale: Locale,
    strings: Strings,
): String? {
    val res = kind.textRes() ?: return null
    return if (amount == null) strings.get(res) else strings.get(res, formatLoadNumber(amount, locale), symbol(strings))
}

/**
 * The load as the phone's big figure shows it, as iOS's scoreboard splits Format.load at its first space: ("82.5",
 * "kg"), ("12", "kg each"), ("+10", "kg"), ("20", "kg assist"). Null for the kinds with no number: the reps take the
 * figure, and [line] says the words.
 */
fun LoadView.figure(
    locale: Locale,
    strings: Strings,
): LoadParts? {
    val symbol = symbol(strings)
    val words =
        when (kind) {
            LoadKind.Pick, LoadKind.Bodyweight, LoadKind.None -> return null
            LoadKind.External, LoadKind.Added -> symbol
            LoadKind.PerHand -> strings.get(R.string.load_word_each, symbol)
            LoadKind.Assisted -> strings.get(R.string.load_word_assist, symbol)
        }
    return amount?.let { LoadParts(numeral(it, locale, strings), words) }
}

/**
 * The load as the watch's set face shows it, a numeral and the word beside it, as WatchFormat.loadParts does: ("70",
 * "kg"), ("20", "kg each"), ("+10", "kg added"), ("20", "kg assist"), ("BW", "bodyweight"), ("–", "pick a weight").
 * Null for None: the face shows the reps alone, as the Watch app's does.
 */
fun LoadView.watchParts(
    locale: Locale,
    strings: Strings,
): LoadParts? {
    val symbol = symbol(strings)
    return when (kind) {
        LoadKind.None -> {
            null
        }

        LoadKind.Pick -> {
            strings.marked(R.string.no_load_numeral, R.string.pick_weight_word)
        }

        LoadKind.Bodyweight -> {
            strings.marked(R.string.load_bodyweight_short, R.string.bodyweight_word)
        }

        LoadKind.External -> {
            amount?.let { LoadParts(numeral(it, locale, strings), symbol) }
        }

        LoadKind.PerHand -> {
            amount?.let {
                LoadParts(numeral(it, locale, strings), strings.get(R.string.load_word_each, symbol))
            }
        }

        LoadKind.Added -> {
            amount?.let {
                LoadParts(
                    numeral(it, locale, strings),
                    strings.get(R.string.load_word_added, symbol),
                )
            }
        }

        LoadKind.Assisted -> {
            amount?.let {
                LoadParts(numeral(it, locale, strings), strings.get(R.string.load_word_assist, symbol))
            }
        }
    }
}

/** The Watch app's words alone, with its mark where the numeral goes: ("BW", "bodyweight"), ("–", "pick a weight"). */
private fun Strings.marked(
    numeral: Int,
    words: Int,
): LoadParts = LoadParts(get(numeral), get(words))

private fun LoadView.symbol(strings: Strings): String = strings.get(unit.symbolRes())

/**
 * [amount] as the big figure shows it: the locale's number, with its sign when the weight is added to the body ("+10"). It is
 * the amount of a load whose kind carries one, which [LoadView] checks when it is decoded.
 */
private fun LoadView.numeral(
    amount: Double,
    locale: Locale,
    strings: Strings,
): String {
    val number = formatLoadNumber(amount, locale)
    return if (kind == LoadKind.Added) strings.get(R.string.load_added_numeral, number) else number
}
