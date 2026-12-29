package dev.svindland.stadig.lift.shared

import kotlinx.serialization.Serializable

/*
 * History as a wide window's table, an activity in full, and several records deleted at once, as Swift sends and takes
 * them: the mirror of `HistoryTableScreen.swift` in `Android/bridge/Sources/LiftCore`, field for field. The files in
 * `Android/bridge/Contract` hold the two sides to one shape (ContractTest).
 */

/** What the table is asked for. */
@Serializable
data class HistoryTableRequest(
    /** What's typed in the search field, as it's typed. */
    val query: String,
    /** "date", "name", "minutes", "sets", "top" or "source". */
    val column: String,
    val descending: Boolean,
    /** How many rows to send, 1 to 5000. */
    val limit: Int,
)

/** The table's rows, found and sorted over the whole history. */
@Serializable
data class HistoryTableScreen(
    /** How many there are, found or not. */
    val sessions: Int,
    val activities: Int,
    val rows: List<HistoryTableRowView>,
    /** How many the search found, sent or not. */
    val matches: Int,
    /** Whether there are more of them than those sent. */
    val more: Boolean,
)

@Serializable
data class HistoryTableRowView(
    val row: HistoryRowView,
    /** A session's heaviest work. Null for one without any, and for an activity, which has its effort. */
    val top: TopSetView?,
    /** "iPhone", "Health · Trail Log", "Logged by hand" or "Declared". */
    val recordedOn: String,
)

@Serializable
data class TopSetView(
    /** The exercise's name. */
    val exercise: String,
    val line: SetLineView,
)

/** An outside activity in full. */
@Serializable
data class ActivityDetailScreen(
    /** False when there's no such activity any more. The rest then says nothing. */
    val found: Boolean,
    val id: String,
    /** What it's called, "Climbing". */
    val label: String,
    /** The kind of activity, "climbing", for its mark. */
    val mark: String,
    /** As [HistoryRowView.startMillis]. */
    val startMillis: Long,
    val minutes: Int,
    /** 1 to 10. */
    val effort: Int,
    /** Whole beats a minute, when something measured them. */
    val averageBpm: Int?,
    val distance: DistanceView?,
    /** "health", from the app [sourceName]; "manual", logged by hand; or "declared", one of the person's regular ones. */
    val source: String,
    val sourceName: String?,
    val note: String,
    val martial: MartialView?,
)

/** How far, as it's shown. */
@Serializable
data class DistanceView(
    /** To two decimals. */
    val amount: Double,
    /** "km". */
    val unit: String,
)

/** A martial arts class. */
@Serializable
data class MartialView(
    /** What the class is called, "Open mat". */
    val classType: String,
    val rounds: Int,
    /** The rounds before feeling gassed. Null when they never did. */
    val gassedAfter: Int?,
)

/** Deletes several records at once, or puts them back. */
@Serializable
data class RecordBatchRequest(
    /** "delete" or "undo". */
    val action: String,
    /** 1 to 5000 sessions and activities: the same ones when it's asked again, and for the Undo. */
    val items: List<RecordItem>,
    /** Made for the delete, a UUID. Its Undo names it. */
    val batchID: String,
)

@Serializable
data class RecordItem(
    /** "session" or "activity" in a batch. One deleted alone can be a "measurement" or a "photo" too. */
    val kind: String,
    val id: String,
)
