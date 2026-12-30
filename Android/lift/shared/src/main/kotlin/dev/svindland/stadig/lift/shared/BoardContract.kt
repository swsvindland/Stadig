package dev.svindland.stadig.lift.shared

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

/*
 * The session's scoreboard as Swift sends it: the mirror of `BoardScreen.swift` in `Android/bridge/Sources/LiftCore`, field
 * for field. The files in `Android/bridge/Contract` hold the two sides to one shape (ContractTest). What the session's own
 * screen says already isn't said again: the weight, the reps and the buttons are its dock's, and so is the rest's clock.
 */

@Serializable
data class BoardScreen(
    /** Null without a session in progress. */
    val board: BoardView?,
)

@Serializable
data class BoardView(
    val sessionID: String,
    val pane: BoardPane,
    /** With the pane [BoardPane.Set]. */
    val set: BoardSetView?,
    /** With the pane [BoardPane.Rest]. */
    val rest: BoardRestView?,
    /** With the pane [BoardPane.Logger], but for a session with every set done. */
    val logger: BoardLoggerView?,
    val tape: TapeView,
)

/** What fills the board beside the tape. */
@Serializable
enum class BoardPane {
    /** One opened from the tape, as the session's page shows it. */
    @SerialName("exercise")
    Exercise,

    @SerialName("rest")
    Rest,

    /** The question before it. */
    @SerialName("mobility")
    Mobility,

    @SerialName("set")
    Set,

    /** The session's own dock, where the board has no size of its own. */
    @SerialName("logger")
    Logger,
}

/** The set in front of you. */
@Serializable
data class BoardSetView(
    val itemID: String,
    val setID: String,
    /** What the eyebrow begins with, one of these three: a style, a superset, or the block's label. */
    val style: SetStyle?,
    val superset: Boolean,
    val block: String?,
    val muscle: String?,
    /** "Exercise 1 of 6". */
    val exercise: Int,
    val exercises: Int,
    val name: String,
    /** "Set 2 of 3", counted apart for warm-ups, work and fast sets. */
    val warmup: Boolean,
    val fast: Boolean,
    val number: Int,
    val count: Int,
    /** Said in place of that: the block's label, for a drill done once. */
    val placeBlock: String?,
    /** The sets counted with this one. None for a set by itself. */
    val strip: List<BoardSegment>,
    val lastTime: SetLineView?,
    /** How a pair goes while it warms up, in the engine's words. */
    val supersetLine: String?,
    val prompt: BoardPrompt,
    /** With the prompt [BoardPrompt.Hold]. */
    val holdSeconds: Int?,
    /** At the weight set now. Null for what isn't loaded with plates, and for a weight they don't make. */
    val plates: PlatesView?,
)

@Serializable
enum class BoardSegment {
    @SerialName("done")
    Done,

    @SerialName("now")
    Now,

    @SerialName("open")
    Open,
}

/** What the board asks for, which is also what its buttons do. */
@Serializable
enum class BoardPrompt {
    @SerialName("rate")
    Rate,

    @SerialName("warmup")
    Warmup,

    @SerialName("fast")
    Fast,

    /** As many as they can until their form slips. */
    @SerialName("stop")
    Stop,

    @SerialName("max")
    Max,

    /** A hold that hasn't begun. */
    @SerialName("hold")
    Hold,

    @SerialName("holding")
    Holding,

    @SerialName("log")
    Log,
}

/** What goes on the bar. */
@Serializable
data class PlatesView(
    /** One side's plates, heaviest first, in [unit]. */
    val perSide: List<Double>,
    /** The same in kilograms, which the drawing sizes them by. */
    val kilograms: List<Double>,
    /** One side's together. */
    val side: Double,
    /** The empty bar. */
    val bar: Double,
    val unit: WeightUnit,
)

/** What the rest's board says beside the dock's own rest. */
@Serializable
data class BoardRestView(
    /** The exercise the rest follows, "Rest · exercise 2 of 6". Null when it has gone. */
    val exercise: Int?,
    val exercises: Int,
    val name: String?,
    /** The bar for the set after it. */
    val nextPlates: PlatesView?,
)

@Serializable
data class BoardLoggerView(
    val name: String,
    /** How a mobility test is done. */
    val instructions: String?,
)

/** The session as a tape. */
@Serializable
data class TapeView(
    /** "assessment", "deload" or "week" (with [blockWeek]), as [TodaySession.stage]. */
    val stage: String?,
    val blockWeek: Int?,
    val checkIn: Boolean,
    val rows: List<TapeRowView>,
    val resting: Boolean,
    /** The whole of the rest being taken, or of the one after the set in front of you. Null when there's none. */
    val restAfterSeconds: Int?,
    /** Null once every set is done. */
    val doneByMillis: Long?,
)

@Serializable
data class TapeRowView(
    val itemID: String,
    val name: String,
    /** When it should start. Null once it's begun or been skipped, and for the sauna. */
    val startMillis: Long?,
    /** Whether each warm-up is done. */
    val warmups: List<Boolean>,
    val ticks: List<TickView>,
    val line: TapeLineView,
    val current: Boolean,
    /** The one the board shows. */
    val shown: Boolean,
    val done: Boolean,
)

@Serializable
data class TickView(
    val state: TickState,
    /** "green", "orange" or "red", as [Rating.raw]. */
    val rating: String?,
    /** Drawn shorter than a work set, as it's less of one. */
    val fast: Boolean,
)

@Serializable
enum class TickState {
    @SerialName("done")
    Done,

    @SerialName("now")
    Now,

    /** In front of you once the rest is over. */
    @SerialName("next")
    Next,

    @SerialName("open")
    Open,

    @SerialName("skipped")
    Skipped,
}

/** What the tape says under an exercise: [kind]'s own fields filled, and the rest null or false. */
@Serializable
data class TapeLineView(
    val kind: TapeLineKind,
    val warmup: Boolean,
    val fast: Boolean,
    val number: Int?,
    val count: Int?,
    val style: SetStyle?,
    /** The set's first set alone. */
    val target: SetLineView?,
    /** The engine's own: a cardio piece's line, a block's label. */
    val words: String?,
    val sets: Int?,
    val reps: Int?,
    val seconds: Int?,
    /** The engine's words where "3 × 8" isn't all of it. */
    val styled: String?,
    val load: LoadView?,
)

@Serializable
enum class TapeLineKind {
    @SerialName("set")
    Set,

    @SerialName("restThenSet")
    RestThenSet,

    @SerialName("mobilityTest")
    MobilityTest,

    @SerialName("restThenMobility")
    RestThenMobility,

    @SerialName("cardio")
    Cardio,

    @SerialName("restThenCardio")
    RestThenCardio,

    @SerialName("done")
    Done,

    @SerialName("skipped")
    Skipped,

    /** A lift still to do. */
    @SerialName("sets")
    Sets,

    /** Anything else still to do. */
    @SerialName("block")
    Block,
}
