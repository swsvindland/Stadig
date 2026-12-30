package dev.svindland.stadig.lift.shared

import kotlinx.serialization.Serializable

/*
 * History, a finished session in full, and a record deleted or put back, as Swift sends them: the mirror of
 * `HistoryScreen.swift` in `Android/bridge/Sources/LiftCore`, field for field. The files in `Android/bridge/Contract`
 * hold the two sides to one shape (ContractTest).
 */

/** History: the newest of every session and activity, month by month. */
@Serializable
data class HistoryScreen(
    /** How many there are, sent or not. */
    val sessions: Int,
    val activities: Int,
    /** Newest first, as their rows are. None before the first session. */
    val months: List<HistoryMonthView>,
    /** Whether there are older ones than those sent. */
    val more: Boolean,
)

@Serializable
data class HistoryMonthView(
    /** Its first day, "2026-12-01". */
    val month: String,
    /** All of the month's, not only those sent. */
    val count: Int,
    val rows: List<HistoryRowView>,
)

@Serializable
data class HistoryRowView(
    val id: String,
    /** "session", which opens its detail, or "activity", which has none. What [LiftAppModel.delete] takes. */
    val kind: String,
    /** The day where the phone is now, wherever it was done. */
    val day: String,
    /** When it began: its time of day is said in the phone's zone, by the person's own clock. */
    val startMillis: Long,
    /** The session's title, or what the activity is called. */
    val title: String,
    val minutes: Int,
    /** A session's work sets. */
    val sets: Int?,
    /** What a session was done on, when it wasn't an Android phone: "Apple Watch". */
    val device: String?,
    /** An activity's effort, 1 to 10. */
    val effort: Int?,
    /** The app an activity came from by way of a health store, empty for one without a name there. Null for one logged here. */
    val source: String?,
    /** The kind of activity, "climbing", for its mark. */
    val activity: String?,
)

/** A finished session: what was done, set by set, and how it felt. */
@Serializable
data class SessionDetailScreen(
    /**
     * False when there's no such session any more. The rest then says nothing: no title, today's date, and nothing in
     * the lists.
     */
    val found: Boolean,
    val id: String,
    val title: String,
    /** As [HistoryRowView.day]. */
    val day: String,
    val minutes: Int,
    val workSets: Int,
    /** As [HistoryRowView.device]. */
    val device: String?,
    /** Null when it wasn't asked: a session that ended by itself. */
    val feeling: FeelingView?,
    val exercises: List<DetailExerciseView>,
    val cardio: List<DetailCardioView>,
    val tests: List<DetailTestView>,
    val heat: List<DetailHeatView>,
)

/** How a session felt. */
@Serializable
data class FeelingView(
    /** 0 drained to 4 great. */
    val energy: Int,
    /** Coming in: 0 not sore to 3 very. */
    val soreness: Int,
    /** The joints that hurt, by name. */
    val jointPain: List<String>,
)

@Serializable
data class DetailExerciseView(
    val name: String,
    val sets: List<DetailSetView>,
)

/** A set as it was done. */
@Serializable
data class DetailSetView(
    /** "warmup", "fast" or "number" (with [number]). */
    val badge: String,
    /** Counted from 1 over the sets that count as work. */
    val number: Int?,
    val line: SetLineView,
    /** Set lighter than the others: it doesn't count as work. */
    val quiet: Boolean,
    /** [Rating.raw], and what it's called. */
    val rating: String?,
    val ratingLabel: String?,
    /**
     * The kind of set it was, said in the rating's place where there's none. Null for a warm-up, which its badge
     * says.
     */
    val kindLabel: String?,
)

@Serializable
data class DetailCardioView(
    val name: String,
    /** "Level 8 · 120 floors · 15 min", or the minutes alone without numbers. */
    val summary: String,
    /** Whole beats a minute, when something measured them. */
    val averageBpm: Int?,
    /**
     * "Just right", when it was asked. In cardio's words, which aren't a set's: one that wasn't finished wasn't
     * missed.
     */
    val howItWent: String?,
)

/** A mobility test taken in the session. */
@Serializable
data class DetailTestView(
    val name: String,
    /** The result, "35 s · it hurt". */
    val words: String,
)

/** The sauna or the steam room after it. */
@Serializable
data class DetailHeatView(
    val name: String,
    val minutes: Double,
    /** The room's thermometer in whole degrees, when it was read. */
    val temperature: Int?,
    /** Whether [temperature] is in Fahrenheit. */
    val fahrenheit: Boolean,
    /** [Rating.raw], for its mark. Null when it wasn't asked. */
    val rating: String?,
)

/** Deletes a record, or puts one of the last eight deleted back. */
@Serializable
data class RecordRequest(
    /** "delete" or "undo". */
    val action: String,
    /** "session", "activity", "measurement" or "photo". */
    val kind: String,
    val id: String,
)

@Serializable
data class RecordAnswer(
    val status: AppStatus,
    /**
     * Whether it's so now: a record that's deleted and can be put back, or one that's there again. False when there
     * was nothing to delete, or it's deleted and no longer held for an Undo; nothing was written then.
     */
    val done: Boolean,
)
