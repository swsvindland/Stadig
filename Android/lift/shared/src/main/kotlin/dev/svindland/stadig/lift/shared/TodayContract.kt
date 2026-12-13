package dev.svindland.stadig.lift.shared

import kotlinx.serialization.Serializable

// Stadig Lift's Today as Swift sends it: the mirror of LiftCore's TodayScreen.swift, field for field, decoded strictly
// with BridgeJson. today-screen.json and today-screen-empty.json in Android/bridge/Contract hold the two to one shape
// (ContractTests in Swift, ContractTest here, which also checks that these field names are the files' keys); to change
// it, change Swift's types first, then these to match. No field has a default value: an optional is nullable, and a key
// Swift leaves out reads as null. Swift decides what each fact is, and leaves out one with nothing to show, so nothing
// here tests or calculates; TodayText only puts the facts in words.

/** What Today shows for one moment: the date, the week, today's session and the line under it. */
@Serializable
data class TodayScreen(
    /** Today in the zone the call named, as "2026-12-12". */
    val today: String,
    /** Monday to Sunday of today's week. */
    val week: List<WeekDayView>,
    /** Null without a block. */
    val session: TodaySession?,
    val note: TodayNote?,
    /** Whether there's a block to plan a session from: false before onboarding. */
    val hasBlock: Boolean,
    /** A session in progress: Today shows it and its Resume, not a plan (and no session, note or shortOnTime). */
    val live: TodayLive?,
    /** "Short on time?": the lengths shorter than the block's own, and the one picked. Empty with no session to start. */
    val shortOnTime: List<Int>,
    /** The length picked, echoed; null for the block's own. */
    val minutes: Int?,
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
    val exerciseCount: Int,
    val sets: Int,
    /** Null when the session offers none. */
    val mobilityMinutes: Int?,
    /** The room the session ends with, lower case, and its minutes where it has them: both null without one. */
    val heatName: String?,
    val heatMinutes: Int?,
)

/** The one line under the hero, when the day needs it. */
@Serializable
data class TodayNote(
    /** "restDay" (with [nextDay]), "nothingExpected" or "plan" (with [text]). */
    val kind: String,
    val nextDay: String?,
    val text: String?,
)
