package dev.svindland.stadig.lift.shared

import kotlinx.serialization.Serializable

// Stadig Lift's Today as Swift sends it: the mirror of LiftCore's TodayScreen.swift, field for field, decoded strictly
// with BridgeJson. today-screen.json, today-screen-empty.json and today-request.json in Android/bridge/Contract hold the two to
// one shape (ContractTests in Swift, ContractTest here, which also checks that these field names are the files' keys); to change
// it, change Swift's types first, then these to match. No field has a default value: an optional is nullable, and a key
// Swift leaves out reads as null. Swift decides what each fact is, and leaves out one with nothing to show, so nothing
// here tests or calculates; TodayText only puts the facts in words. A sentence of the engine's (a next step, a quest, what
// the assessment has learned) arrives written.

/** What Today shows for one moment: the date, the week, today's session and the line under it, and the rows below. */
@Serializable
data class TodayScreen(
    /** Today in the zone the call named, as "2026-12-12". */
    val today: String,
    /** Monday to Sunday of today's week. */
    val week: List<WeekDayView>,
    /** The life modes in force today, in order: a banner each. */
    val banners: List<LifeModeBannerView>,
    /** The first week back after a vacation or an illness: a banner of its own, after the others. */
    val reentry: Boolean,
    /** Null without a block. */
    val session: TodaySession?,
    val note: TodayNote?,
    /** Whether there's a block to plan a session from: false before onboarding. */
    val hasBlock: Boolean,
    /**
     * A session in progress: Today shows it and its Resume, not a plan (and no session, note or shortOnTime). The rows below
     * stay as they are, except what a plan says: the assessment's note and what moved out of the session.
     */
    val live: TodayLive?,
    /** "Short on time?": the lengths shorter than the block's own, and the one picked. Empty with no session to start. */
    val shortOnTime: List<Int>,
    /** The length picked, echoed; null for the block's own. */
    val minutes: Int?,
    /** The four stats of Today's card, in order, from this app alone. Empty before onboarding. */
    val scores: List<ScoreView>,
    /** While the block is the assessment. */
    val assessment: AssessmentView?,
    /** "Do this next": the first three. */
    val actions: List<ActionView>,
    /** A row after them: the plan is out of step, and a tap replans. Null when it isn't, and while a session runs. */
    val replan: TodayReplanView?,
    /** The gym's sauna question, until it's answered. Null too for a gym that isn't saved. */
    val recovery: RecoveryQuestionView?,
    /** Later today: the day's own, then what moved out of today's session ([QuestView.moved]). */
    val quests: List<QuestView>,
    /** The steps against their aim; null without one. */
    val steps: StepsView?,
    /**
     * Why there's none, where there's something to say of it: "week" (they're read, and there's no week of them yet), "connect" (Health
     * Connect isn't connected) or "notAllowed".
     */
    val stepsWaiting: String?,
    /** Whether they may still come: Health Connect hasn't been looked at since the app was opened, or what was asked for isn't in. */
    val stepsPending: Boolean,
    /** Outside the gym: the classes declared for today. */
    val declared: List<DeclaredView>,
    /** What else is logged today. */
    val logged: List<LoggedView>,
    /** The questions about the week gone by, while there are any. */
    val weekQuestions: WeekQuestionsView?,
)

/** A life mode in force, for its banner. What only one kind has is null (or empty) for the others. */
@Serializable
data class LifeModeBannerView(
    val id: String,
    /** "vacation", "crunch", "injury" or "illness". */
    val kind: String,
    /** The last day, "2026-12-20"; null while open-ended. */
    val until: String?,
    /** An injury's parts, "Left knee". */
    val parts: List<String>,
    /** How bad the injury is, in words. */
    val severity: String?,
    /** The minutes a crunch leaves for a session. */
    val crunchMinutes: Int?,
    /** The equipment there is in a crunch, in words. */
    val equipment: String?,
    /** Whether Discipline leaves the crunch out. */
    val exempt: Boolean?,
    /** "aboveNeck" or "systemic". */
    val illness: String?,
    /** What the illness is called. */
    val illnessLabel: String?,
)

/** Where the assessment has got to, for its row and its page. */
@Serializable
data class AssessmentView(
    /** 1-based. */
    val week: Int,
    val totalWeeks: Int,
    val complete: Boolean,
    val canFinishEarly: Boolean,
    /** 0 to 1. */
    val progress: Double,
    val learned: List<String>,
    /** What this week is for: the plan's, so null while a session runs. */
    val note: String?,
)

/** One of "Do this next". */
@Serializable
data class ActionView(
    val id: String,
    /** "deloadEarly", "checkIn", "stall" and the rest. */
    val kind: String,
    val title: String,
    val detail: String,
    /** The thing to do, in words. */
    val action: String,
    /** Whether Today does it itself when it's tapped. */
    val actionable: Boolean,
)

/** The plan is out of step. Plan's card says all of it; here, the first thing that moved. */
@Serializable
data class TodayReplanView(
    /** It's the next block that is, not the one running now. */
    val waiting: Boolean,
    /** In the engine's words. */
    val reason: String,
)

/** The sauna question. */
@Serializable
data class RecoveryQuestionView(
    /** The rooms asked about. */
    val rooms: List<ChoiceOption>,
    /** Whether it opens by itself too, as well as being a row: not while a session runs. */
    val popUp: Boolean,
)

/** Something for later today. */
@Serializable
data class QuestView(
    val id: String,
    val title: String,
    val detail: String,
    val minutes: Int?,
    /** "Moved out of today's session", where the others are "Later today". */
    val moved: Boolean,
)

/** A regular class declared for today. */
@Serializable
data class DeclaredView(
    val recurringID: String,
    val activity: String,
    val timeOfDay: String,
    /** Whether one of its kind is logged today. */
    val logged: Boolean,
)

/** Something logged today that no class was declared for. */
@Serializable
data class LoggedView(
    val id: String,
    val activity: String,
    val minutes: Int,
    /** 1 to 10. */
    val intensity: Int,
)

/** The questions about one Monday-to-Sunday week, with the answers so far. */
@Serializable
data class WeekQuestionsView(
    /** The Monday, which an answer names the week by. */
    val week: String,
    /** The Sunday. */
    val end: String,
    val sessions: List<WeekSessionView>,
    /** What each session is asked, "easy" to "tooMuch". */
    val efforts: List<ChoiceOption>,
    /** Null without sessions to recover between. */
    val recoveredQuestion: String?,
    /** The answer to it, one of [recoveredChoices]. */
    val recovered: String?,
    val recoveredChoices: List<ChoiceOption>,
    val classes: List<WeekClassView>,
)

/** One of the week's sessions. */
@Serializable
data class WeekSessionView(
    val id: String,
    val day: String,
    val title: String,
    /** The answer, one of [WeekQuestionsView.efforts]. */
    val effort: String?,
)

/** A regular class on a day with nothing of its kind logged near it: Went or Didn't. */
@Serializable
data class WeekClassView(
    val recurringID: String,
    val day: String,
    val activity: String,
    val timeOfDay: String,
)

/** One stat of the scores card. */
@Serializable
data class ScoreView(
    /** "strength", and what it's called in [label]. */
    val stat: String,
    val label: String,
    /** 0 to 100; null with nothing to go on. */
    val score: Int?,
    /** "onPace", "notEnoughData" and the rest. Said only while there's a [score] and no [change]. */
    val trend: String,
    /** How far it has moved this month; null with nothing to measure from yet. */
    val change: ScoreChangeView?,
)

/** The session in progress as the hero says it. */
@Serializable
data class TodayLive(
    val title: String,
    /** The session's progress, in whole percent. */
    val percentDone: Int,
)

/** One day of the week strip. */
@Serializable
data class WeekDayView(
    /** "2026-10-19". */
    val day: String,
    val trained: Boolean,
    val planned: Boolean,
    val isToday: Boolean,
)

/** Today's session as the hero says it. */
@Serializable
data class TodaySession(
    val title: String,
    /** The plan's estimate. */
    val minutes: Int,
    /** Null when today isn't a training day for it ("Next session"). */
    val sessionIndex: Int?,
    val sessionCount: Int,
    /** "assessment", "deload" or "week" (with [blockWeek]); null when the plan sits in no stage. */
    val stage: String?,
    /** 1-based, with the stage "week". */
    val blockWeek: Int?,
    val checkIn: Boolean,
    /** The first lifts by name, lower case. */
    val liftNames: List<String>,
    val moreLifts: Int,
    /** The same with fewer names, longest first: for a line too narrow for [liftNames]. */
    val shorterLifts: List<LiftNamesView>,
    val exerciseCount: Int,
    val sets: Int,
    /** Null when the session offers none. */
    val mobilityMinutes: Int?,
    /** The room the session ends with, lower case, and its minutes where it has them: both null without one. */
    val heatName: String?,
    val heatMinutes: Int?,
)

/** The first lifts by name, lower case, and how many more there are. */
@Serializable
data class LiftNamesView(
    val liftNames: List<String>,
    val moreLifts: Int,
)

/** The one line under the hero, when the day needs it. */
@Serializable
data class TodayNote(
    /** "restDay" (with [nextDay], but for one before a trip), "nothingExpected" or "plan" (with [text]). */
    val kind: String,
    val nextDay: String?,
    val text: String?,
)

/** A tap on Today that writes. Each action takes the fields it names, and the rest are null. */
@Serializable
data class TodayRequest(
    /** "recovery", "effort", "recovered", "class", "putAway" or "deloadNow". */
    val action: String,
    /** recovery: the rooms by [RecoveryQuestionView.rooms]'s ids, none of them for neither. */
    val rooms: List<String>?,
    /** effort, recovered, class and putAway: [WeekQuestionsView.week] as the screen showed it, which midnight on a Sunday moves on from. */
    val week: String?,
    /** effort: which session, and one of [WeekQuestionsView.efforts]' ids. The one given already takes it back. */
    val sessionID: String?,
    val effort: String?,
    /** recovered: one of [WeekQuestionsView.recoveredChoices]' ids. The one given already takes it back. */
    val recovered: String?,
    /** class: which one, on which day, and Went or Didn't. */
    val recurringID: String?,
    val day: String?,
    val went: Boolean?,
    /** deloadNow: the [ActionView.id]. */
    val actionID: String?,
)
