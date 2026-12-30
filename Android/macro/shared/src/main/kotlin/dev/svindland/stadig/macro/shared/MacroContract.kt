package dev.svindland.stadig.macro.shared

import kotlinx.serialization.Serializable

// Stadig Macro's app model as Swift sends it: the mirror of MacroCore's MacroContract.swift, field for field, decoded
// strictly with BridgeJson. The files macro-*.json in Android/bridge/Contract hold the two to one shape (MacroContractTests
// in Swift, MacroContractTest here); to change it, change Swift's types first, then these to match. No field has a default
// value: an optional is nullable, and a key Swift leaves out reads as null. Nothing here is calculated on this side.

/** Whether the person has set up, and which write and day the answer is for. */
@Serializable
data class MacroAppStatus(
    val onboarded: Boolean,
    /** The writes the Swift handle has made, from 0: screens read again when it moves. */
    val revision: Long,
    /**
     * The analyses it has finished, from 0: screens read again when it moves too, for what follows a write a moment later, and
     * for food logged for later that has come due with nothing written.
     */
    val analysis: Long,
    /** Today in the zone the call named, as "2026-12-14". */
    val today: String,
    /** Whether supplements have a tab of their own. */
    val supplements: Boolean,
)

/** What setup's ViewModel asks for: the step it is on, how far to move, and the answers as they stand. */
@Serializable
data class MacroOnboardingRequest(
    /** A `MacroOnboardingStep` raw value: welcome, about, weight or start. */
    val step: String,
    /** 1 forward, -1 back, 0 stay. */
    val move: Int,
    /** Null on the first request: Swift starts from fresh answers. */
    val answers: MacroOnboardingAnswers?,
    /** A language tag ("nb-NO"): its region picks the first units. What is typed reads the same in every locale. */
    val localeID: String,
)

/** Every answer setup collects, the two numbers as they were typed. */
@Serializable
data class MacroOnboardingAnswers(
    /** `OutcomeGoal` raw values, in the order picked. */
    val goals: List<String>,
    /** "kg" or "lb"; lengths follow it. */
    val weightUnit: String,
    val sex: String,
    /** Null until one is picked; the year to show is the screen's. */
    val birthYear: Int?,
    /** As typed, whichever units are chosen. */
    val heightText: String,
    /** 0 to 7. */
    val daysPerWeek: Int,
    val experience: String,
    /** As typed, whichever units are chosen. */
    val weightText: String,
)

/** One choice in a list: the raw value to send back as [id], and Swift's word for it. */
@Serializable
data class MacroChoice(
    val id: String,
    val label: String,
)

/** Setup's screen for a step: the answers as Swift keeps them, what the step allows, and every list it might show. */
@Serializable
data class MacroOnboardingScreen(
    val step: String,
    /** How far through, "2 of 3": the welcome is 0. */
    val position: Int,
    val count: Int,
    val answers: MacroOnboardingAnswers,
    val goals: List<MacroChoice>,
    val sexes: List<MacroChoice>,
    val experiences: List<MacroChoice>,
    /** The year to show, and the first and last a person could be born in. */
    val birthYear: Int,
    val firstYear: Int,
    val lastYear: Int,
    /** "kg" or "lb", "cm" or "in". */
    val weightSymbol: String,
    val lengthSymbol: String,
    /** Whether what's typed isn't a height a person could be, and the shortest and the tallest that are, in the length unit. */
    val heightRefused: Boolean,
    val shortestHeight: Int,
    val tallestHeight: Int,
    /** Whether what's typed isn't a weight a person could be. */
    val weightRefused: Boolean,
    val canContinue: Boolean,
    /** Whether the button here ends setup. */
    val finishes: Boolean,
    /** The starting point, on its own step. */
    val start: MacroStart?,
)

/** The formula's maintenance for the answers, and how it splits. */
@Serializable
data class MacroStart(
    val kcal: Int,
    val protein: MacroShare,
    val carbs: MacroShare,
    val fat: MacroShare,
    /** How long the assessment runs. */
    val assessmentDays: Int,
)

/** One macro of a starting point: its grams, and its part of the calories as a whole percent and as 0 to 1, for the bar. */
@Serializable
data class MacroShare(
    val grams: Int,
    val percent: Int,
    val share: Double,
)

/**
 * Today for a moment: the day (as "2026-12-14"), where it is in the plan, what's left of it, and its week. Every number is
 * rounded, and every choice made, by Swift (`TodayFacts.swift`); [MacroTodayText] words them.
 */
@Serializable
data class MacroTodayScreen(
    val day: String,
    val place: MacroTodayPlace,
    val hero: MacroTodayHero,
    val week: MacroTodayWeek,
)

/** Where the day is in the plan, or whose targets it has: what's said after the date. */
@Serializable
data class MacroTodayPlace(
    /** One of [MacroTodayPlaces]. */
    val kind: String,
    /** The phase's name, "Cut"; only a phase has one. */
    val label: String?,
    /** The assessment's day or the phase's week, and how many there are; null for the rest. */
    val number: Int?,
    val of: Int?,
)

/** The kinds of [MacroTodayPlace]. */
object MacroTodayPlaces {
    /** Nothing to say but the date. */
    const val NONE = "none"
    const val OWN_TARGETS = "ownTargets"
    const val ASSESSMENT = "assessment"

    /** The assessment with no count of its days. */
    const val ASSESSING = "assessing"
    const val PHASE = "phase"
    const val MINI_CUT_MAINTENANCE = "miniCutMaintenance"
    const val DIET_BREAK = "dietBreak"
    const val DELOAD_WEEK = "deloadWeek"
    const val CRUNCH = "crunch"
    const val ILL = "ill"
    const val VACATION = "vacation"
}

/** What a number of today's is: left of a target, over it, or without one the day's own. */
object MacroReadings {
    const val LEFT = "left"
    const val OVER = "over"
    const val EATEN = "eaten"

    /** Some of it is for later. A macro without a target is always this. */
    const val LOGGED = "logged"

    /** All of it is for later: the Log tab's days ahead. */
    const val PLANNED = "planned"
}

/** What's left today: calories, then each macro. */
@Serializable
data class MacroTodayHero(
    /** Left of the target or over it; the day's own without a target. */
    val calories: Int,
    /** One of [MacroReadings]. */
    val reading: String,
    val eaten: Int,
    /** Food logged for later; null when there's none to say. */
    val planned: Int?,
    /** Null without a target to draw a ruler to, and [fraction] with it: how much of it is counted, 0 to 1. */
    val target: Int?,
    val fraction: Double?,
    /** The targets' own note, while they aren't the phase's. */
    val note: String?,
    /** Protein, carbs and fat; protein alone while the other two are off. */
    val macros: List<MacroTodayGrams>,
)

/** One macro in whole grams. */
@Serializable
data class MacroTodayGrams(
    /** One of [MacroKinds]. */
    val kind: String,
    /** Left of the target or over it; the day's own without a target. */
    val grams: Int,
    /** One of [MacroReadings]. */
    val reading: String,
    /** What's left as a screen reader says it, never below 0; null without a target. */
    val leftToSay: Int?,
    val target: Int?,
    /** How much of the target is counted, 0 to 1; 0 without one. */
    val fraction: Double,
)

/** The kinds of [MacroTodayGrams]. */
object MacroKinds {
    const val PROTEIN = "protein"
    const val CARBS = "carbs"
    const val FAT = "fat"
}

/** The week under way: a ruler for each day, Monday to Sunday, and the week's average day. */
@Serializable
data class MacroTodayWeek(
    val line: MacroWeekLine,
    val days: List<MacroWeekDay>,
    /** Null until a day says something. */
    val average: MacroWeekAverage?,
)

/** What the line across the week's rulers is. */
@Serializable
data class MacroWeekLine(
    /** One of [MacroWeekLines]. */
    val kind: String,
    /** The one target. */
    val kcal: Int?,
)

/** The kinds of [MacroWeekLine]. */
object MacroWeekLines {
    const val NONE = "none"

    /** One target all week. */
    const val ONE = "one"
    const val EACH_DAY = "eachDay"
}

/** One day of the week. Its shares are of its ruler's height, 0 to 1, on one scale all week. */
@Serializable
data class MacroWeekDay(
    val day: String,
    /** One of [MacroTimings]. */
    val timing: String,
    val eaten: Int,
    /** Still to come; null when there's none to say. */
    val planned: Int?,
    /** Whether anything with calories has been eaten, however little [eaten] rounds to. */
    val logged: Boolean,
    val target: Int?,
    /** What's eaten, above 0 once anything is. */
    val eatenShare: Double,
    /** What's eaten and still to come. */
    val totalShare: Double,
    /** Where the target's line goes. */
    val targetShare: Double?,
)

/** When a [MacroWeekDay] is. */
object MacroTimings {
    const val PAST = "past"
    const val TODAY = "today"
    const val AHEAD = "ahead"
}

/** The week's average day, over the days that say something. */
@Serializable
data class MacroWeekAverage(
    val kcal: Int,
    /** How many of its days are over and logged, and how many still planned. */
    val logged: Int,
    val planned: Int,
    val protein: Int,
    /** Null when those days had no protein target. */
    val proteinTarget: Int?,
)

/**
 * The debug entry: which of iOS's launch arguments fill an empty store. [sample] is the sample person, or [longHistoryYears] one
 * with years of log; without either the others do nothing. What each does is Swift's `MacroDebugSeed`.
 */
@Serializable
data class MacroDebugSeed(
    val sample: Boolean,
    val plan: Boolean,
    val today: Boolean,
    val ownTargets: Boolean,
    val imperial: Boolean,
    val processed: Boolean,
    val emptyYesterday: Boolean,
    val noMeals: Boolean,
    val upcoming: Boolean,
    val ownFoods: Boolean,
    val checkIn: Boolean,
    val managedCut: Boolean,
    val cutDecision: Boolean,
    val finishLine: Boolean,
    val goalsChanged: Boolean,
    val planCheck: Boolean,
    val trip: Boolean,
    /** One of Swift's phases by name, "leanBulk", which starts today. */
    val phase: String?,
    val supplements: Boolean,
    val overLimit: Boolean,
    val mealTiming: Boolean,
    val fast: Boolean,
    val reminders: Boolean,
    /** How many minutes after the launch the next reminder comes. Null for its own time. */
    val remindersAt: Int?,
    val longHistoryYears: Int?,
)
