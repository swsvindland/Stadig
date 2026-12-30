package dev.svindland.stadig.macro.shared

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

// The Plan tab, Replan, "Choose a different phase" and the weekly check-ins: the mirror of MacroCore's PlanContract.swift, held to it
// as MacroContract.kt is to MacroContract.swift. Every sentence is Swift's; what is only a number, a day or the name of a case is
// worded here. Days are "2026-12-14", and a pace is a percent of body weight a week with its sign, to two decimals.

/**
 * The Plan tab. With a plan it has [phase], [targets], [year] and [nextCheckIn]; without one, the [assessment] and the
 * [recommendation], with the [targets] only when they're the person's own. Before setup there's none of it.
 */
@Serializable
data class MacroPlanScreen(
    /** What the store's writes and the finished analyses had come to ([MacroAppStatus]) when this was made. */
    val revision: Long,
    val analysis: Long,
    val place: MacroPlanPlace,
    /** Whether there's a plan for Replan to plan again. */
    val canReplan: Boolean,
    /** "Planned for Leaner; your goals are now Stronger."; null while the plan is for the goals as they are. */
    val goals: String?,
    /** What the plan's decision week decided, while it runs. */
    val decision: MacroPlanDecision?,
    /** The change the week's check-in found. Never together with [next]. */
    val check: MacroOffer?,
    /** What comes after a finished plan. */
    val next: MacroOffer?,
    val phase: MacroPhaseCard?,
    val targets: MacroTargetsCard?,
    val year: MacroYear?,
    val nextCheckIn: MacroNextCheckIn?,
    /** The waist cuts run to, with Leaner among the goals and a tape to tell how far it is. */
    val finishLine: MacroFinishLine?,
    val assessment: MacroAssessment?,
    val maintenance: MacroMaintenance?,
    val recommendation: MacroOffer?,
    /** The life modes that run or are ahead, with a plan and without. Null before setup. */
    val life: List<MacroLifeRow>?,
)

/** What the line over the page's title says. */
@Serializable
data class MacroPlanPlace(
    /** One of [MacroPlanPlaces]. */
    val kind: String,
    /** The phase's first and last day. */
    val start: String?,
    val end: String?,
    /** Which day of the assessment it is, [of] how many. */
    val day: Int?,
    val of: Int?,
)

/** What a [MacroPlanPlace] is. */
object MacroPlanPlaces {
    const val PHASE = "phase"
    const val ASSESSMENT = "assessment"

    /** Neither: no plan has started. */
    const val PLAN = "plan"
}

/** What the plan's decision week decided, and why. */
@Serializable
data class MacroPlanDecision(
    /** The plan's id, for what is answered to it. */
    val plan: String,
    /** "After this week". */
    val title: String,
    val detail: String,
    /** Whether Keep cutting is offered. */
    val keepCutting: Boolean,
)

/** A plan put before the person, to start or to leave. */
@Serializable
data class MacroOffer(
    /**
     * The offer's own, made when it was worked out: it isn't the plan's id, since a plan check has the running plan's. Starting
     * names it, so what starts is what was on screen.
     */
    val id: String,
    /** One of [MacroOffers]. */
    val kind: String,
    /**
     * The id of the week's check-in that found a [check][MacroOffers.CHECK], which [MacroPlanChanges.KEEP_PLAN] is for. Null for any
     * other.
     */
    val checkIn: String?,
    val headline: String,
    /** The goals it's for, which Replan alone says. */
    val goals: String?,
    /** The phases to show; a check's are those still to run. */
    val phases: List<MacroPhaseChip>,
    /** The plan's long view; null for a check, which doesn't say it. */
    val arc: String?,
    val reasons: List<String>,
    val confidence: String?,
    /** Whether starting it puts the plan's targets in place of the person's own today. */
    val givesWay: Boolean,
)

/** What a [MacroOffer] is. */
object MacroOffers {
    /** The recommendation, ready to start. */
    const val RECOMMENDED = "recommended"

    /** The recommendation as it looks while the assessment runs: there's nothing to start yet. */
    const val EARLY = "early"

    /** What follows a plan that's over. */
    const val FINISHED = "finished"

    /** The change the week's check-in found. */
    const val CHECK = "check"
    const val REPLAN = "replan"
}

/** One phase of an offer: "Cut", "6 wk · −0.5%/wk". */
@Serializable
data class MacroPhaseChip(
    val label: String,
    val weeks: Int,
    /** Null for a phase that holds weight. */
    val percent: Double?,
    /** One of [MacroEnergies], for its colour. */
    val energy: String,
)

/** Which way a phase's calories go. */
object MacroEnergies {
    const val DEFICIT = "deficit"
    const val MAINTENANCE = "maintenance"
    const val SURPLUS = "surplus"
}

/** The phase in force. */
@Serializable
data class MacroPhaseCard(
    val label: String,
    /** Which week today is in, from 1, and how many there are. */
    val week: Int,
    val weeks: Int,
    /** The pace, 0 included ("0% a week"); null when it has none to show. */
    val percent: Double?,
    /** A ruler a week, each 0 to 1. */
    val filled: List<Double>,
    /** The weeks with a label, from 1. */
    val labels: List<Int>,
    /** Whether weeks without one are among them, so that a label can run on over its neighbours. */
    val sparse: Boolean,
    /** The phase next week starts, from the Sunday its check-in is made. */
    val next: MacroNextPhase?,
    /** How far the finish line is: "6 cm to your finish line". */
    val progress: String?,
)

/** "Lean bulk from Monday". */
@Serializable
data class MacroNextPhase(
    val label: String,
    val day: String,
)

/** Today's targets as Plan has them: the plan's, or the person's own over it or over the assessment. */
@Serializable
data class MacroTargetsCard(
    /** Whether there's a plan behind them, whose [reasons] "Why?" shows. */
    val hasPlan: Boolean,
    /** Null on a day without a target. */
    val kcal: Int?,
    /** Whether carbs and fat are shown beside protein. */
    val allMacros: Boolean,
    /** Grams; null where the day has no target. Carbs and fat are null too when they aren't shown. */
    val protein: Int?,
    val carbs: Int?,
    val fat: Int?,
    val nextWeek: MacroNextWeek?,
    /** Null while the targets are the plan's. */
    val own: MacroOwnLine?,
    /** Why the day's targets aren't the phase's: a trip, an illness. */
    val note: String?,
    val trend: MacroTrend,
    val reasons: List<String>,
    val confidence: String?,
)

/** Next week's numbers, from the Sunday its check-in is made: those said, the others null. */
@Serializable
data class MacroNextWeek(
    /** The day they start. */
    val day: String,
    val kcal: Int?,
    val protein: Int?,
    val carbs: Int?,
    val fat: Int?,
)

/** The line under the person's own targets. */
@Serializable
data class MacroOwnLine(
    /** Null when they're from today. */
    val since: String?,
    /** One of [MacroOwnSources]. */
    val source: String,
    /** What the plan would set, or maintenance so far. */
    val kcal: Int,
    /** What the plan would set; null in the assessment, which sets none. */
    val protein: Int?,
)

/** What the person's own targets stand in place of. */
object MacroOwnSources {
    const val PLAN = "plan"

    /** The assessment, which sets no calories. */
    const val MAINTENANCE = "maintenance"
}

/** The weight's trend, and how that sits against what's aimed for. */
@Serializable
data class MacroTrend(
    /** One of [MacroTrends]. */
    val kind: String,
    /** A week's, with its sign: "-0.40". */
    val change: MacroWeight?,
    /** What the person's own targets aim for; null when that's to hold. */
    val aim: MacroWeight?,
    /** One of [MacroVerdicts], for its colour. */
    val verdict: String?,
    /** The verdict in words: "On pace." */
    val words: String?,
)

/** What a [MacroTrend] is. */
object MacroTrends {
    /** None yet: weigh in and it shows. */
    const val NONE = "none"

    /** How the weight changes, with its verdict once there's one to give. */
    const val CHANGE = "change"

    /** How it changes, and what the person's own targets aim for. */
    const val AIMS = "aims"
}

/** How a week's change sits against the one aimed for. */
object MacroVerdicts {
    const val ON_PACE = "onPace"
    const val FASTER = "faster"
    const val SLOWER = "slower"
    const val OFF_COURSE = "offCourse"
}

/** The phases from today on, on one line. */
@Serializable
data class MacroYear(
    /** The day the last one ends, said as its month; null when there's only one. */
    val until: String?,
    val parts: List<MacroYearPart>,
    val arc: String,
)

@Serializable
data class MacroYearPart(
    val label: String,
    /** Today is in it. */
    val now: Boolean,
    val weeks: Int,
    /** Its share of the line, against the others'. */
    val weight: Double,
    val start: String,
    /** Whether it starts soon enough to say the day, and not only the month. */
    val near: Boolean,
)

/** When the next weekly check-in is. */
@Serializable
data class MacroNextCheckIn(
    val day: String,
    /** One of [MacroNextCheckIns]. */
    @SerialName("when")
    val on: String,
    /** Whether it leaves the person's own targets as they are. */
    val keepsYours: Boolean,
)

/** How a [MacroNextCheckIn]'s day is said. */
object MacroNextCheckIns {
    const val TODAY = "today"

    /** Within a week: its weekday. */
    const val WEEK = "week"

    /** Further off: its date. */
    const val LATER = "later"
}

/** The assessment while it runs, and once it's over until a plan starts. */
@Serializable
data class MacroAssessment(
    val day: Int,
    val of: Int,
    /** How far through it is, 0 to 1. */
    val fraction: Double,
    val learned: List<String>,
    /** Whether the person eats to their own targets through it. */
    val own: Boolean,
)

/** What a day burns, and how sure that is. */
@Serializable
data class MacroMaintenance(
    val kcal: Int,
    val low: Int,
    val high: Int,
    /** "Getting there". */
    val label: String,
    /** One of [MacroSureness], for the label's colour. */
    val sureness: String,
    /** One of [MacroBases]. */
    val basis: String,
    /** The complete days of logs it's from. */
    val days: Int,
    val bar: MacroRangeBar,
)

/** How sure maintenance is. */
object MacroSureness {
    const val GOOD = "good"
    const val FAIR = "fair"
    const val WIDE = "wide"
}

/** What maintenance is worked out from. */
object MacroBases {
    /** Only the formula: no data yet. */
    const val FORMULA = "formula"
    const val BLENDED = "blended"
    const val DATA = "data"
}

/** The likely range on a ruler, each place on it 0 to 1. */
@Serializable
data class MacroRangeBar(
    val low: Double,
    val high: Double,
    val value: Double,
    /** Where the formula's guess is. */
    val formula: Double,
)

/** Asks for Replan's plan. */
@Serializable
data class MacroReplanRequest(
    /** The offer the sheet already has, to get it again (a rotation). Null as it opens, which plans again. */
    val held: String?,
)

/** Replan. */
@Serializable
data class MacroReplanScreen(
    /** Null when there's nothing to plan from. */
    val offer: MacroOffer?,
)

/** Asks for the phases there are to choose from. */
@Serializable
data class MacroChooserRequest(
    /** The offer the phase is chosen over. */
    val over: String,
)

/** "Choose a different phase", and a mini-cut's lengths behind it. */
@Serializable
data class MacroChooserScreen(
    /** The offer these are for: the one asked about, or what's on offer now when that one isn't any more. */
    val over: String,
    /** Whether the person's own targets are on, which a plan's take over from. */
    val own: Boolean,
    val kinds: List<MacroPhaseKind>,
    val lengths: List<MacroCutLength>,
)

/** A phase that can be chosen. */
@Serializable
data class MacroPhaseKind(
    /** Swift's name for it: "leanBulk". */
    val id: String,
    val label: String,
    val recommended: Boolean,
    /** Whether choosing it asks how long it runs, one of the screen's lengths, before it starts. */
    val asksLength: Boolean,
)

/** How long a mini-cut can run, from today. */
@Serializable
data class MacroCutLength(
    /** "trip", or "weeks.4". */
    val id: String,
    /** "Until your trip · 3 weeks", or "4 weeks". */
    val label: String,
    val end: String,
    /** Whether it runs to the day before the person's trip. */
    val trip: Boolean,
    /** The one chosen to begin with. */
    val chosen: Boolean,
)

/** Starts what's on offer, or a phase chosen over it. */
@Serializable
data class MacroPlanStart(
    /** The tap's own. Another tap has another, and only trying the same one again sends it once more. */
    val action: String,
    /** The offer's id. */
    val offer: String,
    /**
     * What was chosen over it: a [MacroPhaseKind]'s id, or for one that [asks how long][MacroPhaseKind.asksLength] a
     * [MacroCutLength]'s. Null starts the offer.
     */
    val choice: String?,
)

/** A tap on a button of one of the cards about the plan or the week's check-in. */
@Serializable
data class MacroPlanChange(
    /** The tap's own, as [MacroPlanStart.action] is. */
    val action: String,
    /** One of [MacroPlanChanges]. */
    val kind: String,
    /**
     * What it was tapped on: the check-in's id for [KEEP_PLAN][MacroPlanChanges.KEEP_PLAN] ([MacroOffer.checkIn]) and
     * [GOT_IT][MacroPlanChanges.GOT_IT], the plan's ([MacroPlanDecision.plan]) for the rest.
     */
    val of: String,
)

/** The buttons on those cards that change something. */
object MacroPlanChanges {
    /** Keep my plan, over the change the week's check-in found. */
    const val KEEP_PLAN = "keepPlan"

    /** Got it: the week's check-in put away on Today. */
    const val GOT_IT = "gotIt"

    /** Keep cutting, over a decision the data made. */
    const val KEEP_CUTTING = "keepCutting"

    /** Not now, to changing the goal at the finish line. */
    const val NOT_NOW = "notNow"

    /** Change goal, at the finish line. Only [MacroPlanResults.SAVED] opens Replan, which has the new goals by then. */
    const val CHANGE_GOAL = "changeGoal"
}

/** The weekly check-ins as Plan lists them, under what a day burns. */
@Serializable
data class MacroCheckInsScreen(
    /** What the store's writes and the finished analyses had come to ([MacroAppStatus]) when this was made. */
    val revision: Long,
    val analysis: Long,
    /** Null before setup. */
    val maintenance: MacroMaintenance?,
    /** The last eight, newest first. */
    val rows: List<MacroCheckInRow>,
    /** There were others before them. */
    val more: Boolean,
)

/** One week's. */
@Serializable
data class MacroCheckInRow(
    val id: String,
    val day: String,
    /** Whether its numbers are the person's own. */
    val own: Boolean,
    val kcal: Int,
    val reason: String,
    /** How the week felt, as it was answered: "Hunger: A lot · Keep going: Yes". Null without an answer, and beside [questions]. */
    val said: String?,
    /** On the one that can still be answered, while a cut asks. */
    val questions: MacroWeekQuestions?,
)

/** How the week felt, to be answered on a check-in. */
@Serializable
data class MacroWeekQuestions(
    /** The check-in's id. */
    val checkIn: String,
    val questions: List<MacroWeekQuestion>,
)

@Serializable
data class MacroWeekQuestion(
    /** "hunger", "tiredness" or "keepGoing". */
    val id: String,
    /** "How hungry were you?" */
    val text: String,
    /** Said before each answer by a screen reader: "How hungry". */
    val spoken: String,
    val choices: List<MacroChoice>,
    /** The answer given, one of the [choices]' ids. */
    val chosen: String?,
)

/** One answer to one question. */
@Serializable
data class MacroWeekAnswer(
    /** The tap's own, as [MacroPlanStart.action] is. */
    val action: String,
    /** The id of the check-in it was given on ([MacroWeekQuestions.checkIn]). */
    val checkIn: String,
    /** A [MacroWeekQuestion]'s id. */
    val question: String,
    /** The answer wanted, not the chip that was tapped, so that a second tap can't take it back. Null takes it back. */
    val choice: String?,
)

/** What a tap that changes the plan or the week's check-in came to, and the status as it is after it. */
@Serializable
data class MacroPlanResult(
    /** One of [MacroPlanResults]. */
    val result: String,
    /**
     * The actions of earlier changes that had stopped half way and have nothing left to save now: Swift finishes a start before it
     * takes the next change, whatever becomes of that one. What was said of their failing is over.
     */
    val finished: List<String>,
    val status: MacroAppStatus,
) : MacroRefusal

/** Swift's names for what a change to the plan came to. */
object MacroPlanResults {
    /** The change is in force. */
    const val SAVED = "saved"

    /** There was nothing to do: the very same has been done already, and it stands. A sheet closes on it as on [SAVED]. */
    const val NOTHING = "nothing"

    /** What was tapped isn't there any more, or is from before the app was ended. Nothing was saved, and the page has what is. */
    const val CHANGED = "changed"

    /** The store has a copy from a newer version of the app, and kept it. Trying again would come to the same. */
    const val NOT_SAVED = "notSaved"
}
