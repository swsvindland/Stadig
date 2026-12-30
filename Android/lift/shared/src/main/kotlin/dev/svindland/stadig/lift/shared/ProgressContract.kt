package dev.svindland.stadig.lift.shared

import kotlinx.serialization.Serializable

// Progress, Your shape and each score's own page as Swift has them: the mirror of LiftCore's ProgressScreen.swift, field for field,
// decoded strictly with BridgeJson. The progress-screen*.json, shape-screen.json and score-screen-*.json files in
// Android/bridge/Contract hold the two to one shape (ContractTests in Swift, ContractTest here); to change it, change Swift's types
// first, then these to match.
//
// What the engine names or writes (a lift, a level, why something comes first) comes as text; the sentences made of the facts are
// this app's.

/** What a score has moved by, over one stretch of time. */
@Serializable
data class ScoreChangeView(
    /** Whole points, down below zero. 0 is steady: under a point either way. */
    val points: Int,
    /** "thisMonth", "thisYear", "since" (with [since]) or "sinceCheckIn". */
    val period: String,
    /** The first day of the month it's measured since, "2026-08-01": said by the month's name. */
    val since: String?,
    /** Whether the month is said with its year, being a year back or more. */
    val withYear: Boolean,
)

/** One of the six scores. */
@Serializable
data class StatLineView(
    /** "strength", and what it's called in [label]. */
    val stat: String,
    val label: String,
    /** Null with nothing to go on. */
    val score: Int?,
    /** The same along its ruler, 0 to 1. */
    val fraction: Double?,
    /** "onPace", "notEnoughData" and the rest. Said only while there's a [score] and no [change]. */
    val trend: String,
    /** How far it has moved over the range asked for; null with nothing to measure from yet. */
    val change: ScoreChangeView?,
    /** Whose it is: "liftTrack", "macroTrack" or both, in that order. Before any app has measured it, the one that would. */
    val apps: List<String>,
)

/** Progress. Before onboarding there's the range and nothing else. */
@Serializable
data class ProgressScreen(
    /** What the changes are over, as it was asked for: "month" or "year". */
    val range: String,
    /** Null with no block under way. */
    val block: BlockWeekView?,
    val strength: StrengthView?,
    /** Endurance, Agility and Discipline. */
    val others: List<StatLineView>,
    val ratings: RatingsView?,
    /** How many there are in History. */
    val sessions: Int,
    val activities: Int,
)

/** "Upper / lower · week 2 of 4", over the title. */
@Serializable
data class BlockWeekView(
    val split: String,
    /** 1-based. */
    val week: Int,
    val weeks: Int,
)

/** Strength's card. */
@Serializable
data class StrengthView(
    /** Its score and [StatLineView.fraction] are the overall score's own. Without one, a sentence says when it comes. */
    val line: StatLineView,
    val level: String?,
    /** Its place among the five a ruler marks, from 0; null before the first, and with nothing scored. */
    val reached: Int?,
    /** Null at the top level, and with nothing scored. */
    val next: NextLevelView?,
    /** Every lift, strongest first and what isn't scored after. */
    val lifts: List<LiftScoreView>,
)

/**
 * "3 points to Intermediate.", and what gets there fastest, when one thing stands out: [reason], a sentence of the engine's, or
 * [weakest], the weakest lift by name. Never both.
 */
@Serializable
data class NextLevelView(
    val points: Int,
    val level: String,
    val reason: String?,
    val weakest: String?,
)

/** A lift's row. One that isn't scored has its name and nothing to open. */
@Serializable
data class LiftScoreView(
    /** "squat", and what it's called in [label]. */
    val category: String,
    val label: String,
    /** The exercise its score is from, whose page it opens. */
    val exerciseID: String?,
    val score: Int?,
    /** The same along its ruler, 0 to 1, unrounded. */
    val fraction: Double?,
    val level: String?,
    /** The estimated one-rep max, in the gym's unit. */
    val estimate: LoadView?,
    val weakest: Boolean,
)

/** How far the person's ratings can be believed. */
@Serializable
data class RatingsView(
    val label: String,
    /** Which way they lean, once enough has shown it. */
    val tendency: String?,
    /** The rep-outs and pushes that have checked them. */
    val checks: Int,
)

/** Your shape: the six as one figure, and a row each. */
@Serializable
data class ShapeScreen(
    /** As [ProgressScreen.range]. */
    val range: String,
    /** Whether Vitality waits for Stadig Macro to be set up. */
    val waiting: Boolean,
    /** How many scores are known so far; null when it's all of them, or none, and there's nothing to count. */
    val known: Int?,
    /** In the figure's order, clockwise from the top. Empty before onboarding. */
    val rows: List<ShapeRowView>,
    /** The figure as it was, dashed behind; null when nothing was kept before this month. */
    val earlier: EarlierView?,
)

/** A score's row on Your shape. */
@Serializable
data class ShapeRowView(
    val line: StatLineView,
    val caption: ShapeCaptionView,
    /** What a tap opens: "strength", which is Progress itself, "score", its own page, or "body". Null: it's no button. */
    val opens: String?,
    /** Whether it says where to get Stadig Macro, which measures it. */
    val getMacro: Boolean,
)

/** The line under a score's name, on what moves it. */
@Serializable
data class ShapeCaptionView(
    /**
     * [text], for the first four: "limiter" (the lift or the area holding it back, by name), "lagging" (why, as a sentence),
     * "nutritionJoins" and "label" (the score's own). [minutes]: "cardioMinutes" (a week). Neither: "measuredByMacro", "tapeWaist"
     * and "notMeasured".
     */
    val kind: String,
    val text: String?,
    val minutes: Int?,
)

/** The scores that were kept when the look-back began, and when that was, said as a change's is. */
@Serializable
data class EarlierView(
    /** In the figure's order. A score that isn't in it has no corner on the dashed line. */
    val scores: List<EarlierScoreView>,
    val period: String,
    val since: String?,
    val withYear: Boolean,
)

/** One corner of the earlier figure. */
@Serializable
data class EarlierScoreView(
    val stat: String,
    val score: Int,
)

/** One score's own page: the one asked for, and the others null. All of them are before onboarding. */
@Serializable
data class ScoreScreen(
    /** "endurance", and what it's called in [label]. */
    val stat: String,
    val label: String,
    val endurance: EnduranceView?,
    val agility: AgilityView?,
    val discipline: DisciplineView?,
)

/** Endurance's page. */
@Serializable
data class EnduranceView(
    val score: Int?,
    /** The same along its ruler, 0 to 1, unrounded. */
    val fraction: Double?,
    /** The newest Health Connect has: in ml/kg/min, and in beats a minute. */
    val vo2Max: Double?,
    val restingHeartRate: Int?,
    /** In a week. */
    val cardioMinutes: Int,
    /** How the heart settles between sets: null without the heart rate to tell. */
    val recoveryImproving: Boolean?,
    /** The latest test of the engine. */
    val benchmark: BenchmarkView?,
    /** Null when nothing lags. */
    val advice: AdviceView?,
)

/** A test of the engine and its result. */
@Serializable
data class BenchmarkView(
    val label: String,
    /** What [value] is: "time" (seconds), "metres" or "floors". */
    val measure: String,
    val value: Double,
    /** Against the one before of the same kind, over zero when it's better; null for a first. */
    val changePercent: Int?,
)

/** What to do about an engine that lags. */
@Serializable
data class AdviceView(
    /** "longerCardio", or "sessionsTooShort" for sessions with no cardio in them to make longer. */
    val kind: String,
    /** Why it lags. */
    val reason: String,
)

/** Agility's page. */
@Serializable
data class AgilityView(
    /** The area that holds it back, by name. */
    val limiter: String?,
    /** The tests taken, in their fixed order. Empty: none yet. */
    val tests: List<AgilityTestView>,
    /** How many days back a test's best counts. */
    val withinDays: Int,
    /** The tests that hurt or get worse, by name: for a physio. */
    val seePhysio: List<String>,
)

/** A mobility test's row. */
@Serializable
data class AgilityTestView(
    /** The test that was taken, which a newer one may have replaced since. */
    val label: String,
    /** The result, "35 s" or "Clean". */
    val words: String,
    val score: Int,
    val fraction: Double,
    /** Whether it's the one that holds Agility back. */
    val limiter: Boolean,
)

/** Discipline's page. */
@Serializable
data class DisciplineView(
    /** How much of what was planned was done; null when nothing was. */
    val percent: Int?,
    /** The same along its ruler, 0 to 1, unrounded. */
    val fraction: Double?,
    /** The zone to be in, in percent: the ruler's mark is where it starts. */
    val zoneFrom: Int,
    val zoneTo: Int,
    val below: Boolean,
    /** "In the zone"; null when nothing was planned. */
    val band: String?,
    val completed: Int,
    val planned: Int,
    val exemptDays: Int,
    val note: String,
)
