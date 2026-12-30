package dev.svindland.stadig.macro.shared

import kotlinx.serialization.Serializable

// The Progress tab: the mirror of MacroCore's ProgressContract.swift, held to it as MacroContract.kt is to MacroContract.swift. A place on a
// chart is a share of it, from 0 at its left and its foot to 1 at its right and its top, so the page has only to draw it.

/** How far back Progress's charts go. */
enum class MacroRange(
    /** As Swift takes it, in days. */
    val days: Int,
) {
    MONTH(30),
    TWO_MONTHS(60),
    HALF(182),
    YEAR(365),
    ;

    companion object {
        /** What a launch begins with, as on iOS. */
        val FIRST = TWO_MONTHS
    }
}

@Serializable
data class MacroProgressRequest(
    /** One of [MacroRange]'s. */
    val range: Int,
)

/** The Progress tab. Without a profile there's no more than its place and an empty shape. */
@Serializable
data class MacroProgressScreen(
    val revision: Long,
    val analysis: Long,
    val today: String,
    /** The range this was asked for: the one before it stays on the page until another is answered, and after one that couldn't be. */
    val range: Int,
    val place: MacroProgressPlace,
    val shape: MacroShapeRow,
    val weight: MacroWeightCard?,
    val calories: MacroCaloriesCard?,
    val discipline: MacroDisciplineCard?,
    val quality: MacroQualityCard?,
    val nutrients: MacroNutrientsCard?,
)

/** What the line over the page's title says. */
@Serializable
data class MacroProgressPlace(
    /** One of [MacroProgressPlaces]. */
    val kind: String,
    /** The phase: "Cut". */
    val label: String?,
    /** The week of a phase, or the day of the assessment. */
    val n: Int?,
    val of: Int?,
)

object MacroProgressPlaces {
    const val PHASE = "phase"
    const val ASSESSMENT = "assessment"
    const val TREND = "trend"
}

/** The trend's weight, how fast it moves and what that means. */
@Serializable
data class MacroWeightCard(
    /** The trend's, not the scale's. */
    val latest: MacroWeight?,
    /** A week's change with its sign, "-0.40" ([PlanText.weekly]). */
    val weekly: MacroWeight?,
    /** One of [MacroVerdicts]. */
    val verdict: String?,
    val sentence: MacroPaceSentence?,
    /** Null until there are two days to draw a line between. */
    val chart: MacroWeightChart?,
    /** Readings left out as likely misreads, over the whole trend. */
    val misreads: Int,
)

/**
 * Whether the weight's card has the picker of how far back it goes. As on iOS there's none without a chart. But a [picked] range can be the
 * one that leaves the card without, after weeks with no readings, and then the picker is the only way back to one that has it. On that way
 * the card is still of the range before, and stays it if the next can't be read: the picker is there for as long.
 */
fun MacroProgressScreen.choosesRange(picked: MacroRange): Boolean =
    weight?.chart != null || picked != MacroRange.FIRST || range != MacroRange.FIRST.days

/** The sentence under the weight, with what it names. */
@Serializable
data class MacroPaceSentence(
    /** One of [MacroPaceSentences]. */
    val kind: String,
    /** Where the phase takes the trend by its last [day]. */
    val target: MacroWeight?,
    val day: String?,
    /** The phase in lower case, "cut", in the one sentence that names it. */
    val phase: String?,
    /** The weekly change the person's own targets aim for. */
    val rate: MacroWeight?,
)

/** What the sentence under the weight says, as NutritionEngine's `PaceSentence.Kind` has them. */
object MacroPaceSentences {
    const val OWN_HOLDING_SO_FAR = "ownHoldingSoFar"
    const val OWN_HOLDING = "ownHolding"
    const val OWN_DRIFTING = "ownDrifting"
    const val OWN_SO_FAR = "ownSoFar"
    const val OWN_ON_PACE = "ownOnPace"
    const val OWN_FASTER = "ownFaster"
    const val OWN_SLOWER = "ownSlower"
    const val OWN_OFF_COURSE = "ownOffCourse"
    const val SWINGS = "swings"
    const val HOLDING = "holding"
    const val DRIFTING = "drifting"
    const val ON_PACE = "onPace"
    const val FASTER = "faster"
    const val SLOWER = "slower"
    const val OFF_COURSE = "offCourse"
}

/** The scale's readings as dots and the trend as a line, from a little under the lowest of them to a little over the highest. */
@Serializable
data class MacroWeightChart(
    /** Oldest first. */
    val points: List<MacroWeightPoint>,
    /** The round numbers inside that, from the lowest up: two to five. */
    val marks: List<MacroChartMark>,
    /** The days under it: the first point's, and the one halfway to today, which is its right edge. */
    val first: String,
    val middle: String,
    /** The trend's ends, for a screen reader. */
    val from: MacroWeight,
    val to: MacroWeight,
)

@Serializable
data class MacroWeightPoint(
    val x: Double,
    val trend: Double,
    /** Null on a day with no reading. */
    val scale: Double?,
)

/** A line across a chart and its number, with a point for its mark. */
@Serializable
data class MacroChartMark(
    val y: Double,
    val text: String,
)

/** The last four weeks of calories, a bar a day, against maintenance and the target. */
@Serializable
data class MacroCaloriesCard(
    /** Oldest first, today last. */
    val days: List<MacroCalorieDay>,
    /** How many of them have a bar and are logged in full, and how many in part. */
    val full: Int,
    val partial: Int,
    val maintenance: Int,
    val maintenanceY: Double,
    /** Null on a day with no calorie target. */
    val target: Int?,
    val targetY: Double?,
    /** The phase that began among them. */
    val began: MacroPhaseBegan?,
)

@Serializable
data class MacroCalorieDay(
    /** Its bar's height. Null with nothing logged, which has no bar. */
    val share: Double?,
    /** Logged in full. A day of fasting is too, with no bar. */
    val full: Boolean,
)

@Serializable
data class MacroPhaseBegan(
    /** "Cut". */
    val phase: String,
    /** How the day is said, one of [MacroBegan]. */
    val kind: String,
    val day: String,
)

object MacroBegan {
    const val TODAY = "today"
    const val YESTERDAY = "yesterday"
    const val WEEKDAY = "weekday"
    const val DATE = "date"
}

/** How much of the plan was kept on the days that were logged. */
@Serializable
data class MacroDisciplineCard(
    /** Null with nothing planned. */
    val percent: Int?,
    /** The ruler's, with a mark where the zone begins. */
    val share: Double,
    val mark: Double,
    val below: Boolean,
    /** "In the zone", and what it means: Swift's own words. */
    val band: String?,
    val note: String,
    /** The percent of days that were logged at all. */
    val logged: Int?,
)
