package dev.svindland.stadig.lift.shared

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

// Stadig Lift's live session as Swift sends it: the mirror of LiftCore's SessionContract.swift, field for field, decoded
// strictly with BridgeJson. The files session-request.json, live-session-*.json, finish-request.json, finish-result.json,
// swap-request.json, swap-screen.json, mobility-tests.json and debug-session.json in Android/bridge/Contract hold the two to one shape
// (ContractTests in Swift, ContractTest here, which also checks that these field names are the files' keys); to change
// it, change Swift's types first, then these to match. No field has a default value: an optional is nullable, and a key
// Swift leaves out reads as null. Every fact is LiftEngine's, worked out in Swift: nothing here tests or calculates, and
// LiveText only puts the facts in words. A word Swift sends that Kotlin words is an enum here (the tokens), so a name one
// side changes fails to decode and the screen says so, rather than a `when` guessing at it.

/** What Kotlin asks of the session; [action] is one of [SessionActions]. The other fields are the ones that action reads. */
@Serializable
data class SessionRequest(
    val action: String,
    val itemID: String?,
    /** The set the request is about. A request about a set that isn't in front changes nothing. */
    val setID: String?,
    /** discard: the session to throw away, which it has to name. Another one that's running is left alone. */
    val sessionID: String?,
    /** start: Short on time's pick; null is the block's own length. */
    val minutes: Int?,
    /** log, editRating, cardioRate and heatRate: a rating's raw value ([Rating.raw]). */
    val rating: String?,
    /** log: a missed set's reps, picked from [LoggerView.missed]. */
    val reps: Int?,
    /** load, reps, partReps, partLoad and cardioStep: -1 or 1. */
    val step: Int?,
    /** typeLoad, typeReps, typePartReps, typePartLoad, cardioType and heatType: what was typed, which Swift reads whole. */
    val text: String?,
    /** load, reps, cardioStep, cardioType, the part actions and addBurst, removeBurst: "dock" (or none) for the set in front, "edit" for the open correction. */
    val draft: String?,
    /** The part actions: which burst or drop, from 0. */
    val part: Int?,
    /** swap: the exercise to swap to. */
    val exerciseID: String?,
    /** cardioStep and cardioType: which number. */
    val field: CardioField?,
    /** testRate: the place in [MobilityTestView.ratings], from 0. Null takes the rating back. */
    val place: Int?,
    /** testHurt: whether it hurt. */
    val painful: Boolean?,
    /**
     * Any action: the exercise the page shows in place of the one in front of you ([OtherRow.itemID]). The ViewModel fills it in as
     * it sends ([LiveSessionViewModel.look]); a page's own requests leave it null.
     */
    val look: String?,
    /**
     * What logs or corrects something ([SessionActions.LOGGING]), editCancel and discard: when it was tapped, by the phone's clock. One
     * that couldn't be saved is sent again later, and was still done at the tap. The ViewModel fills it in ([SessionAct]).
     */
    val tappedMillis: Long?,
) {
    companion object {
        /** A request with only the fields [action] reads; the rest are null. */
        fun of(
            action: String,
            itemID: String? = null,
            setID: String? = null,
            minutes: Int? = null,
            rating: String? = null,
            reps: Int? = null,
            step: Int? = null,
            text: String? = null,
            draft: String? = null,
            part: Int? = null,
            exerciseID: String? = null,
            field: CardioField? = null,
            place: Int? = null,
            painful: Boolean? = null,
            sessionID: String? = null,
        ) = SessionRequest(
            action,
            itemID,
            setID,
            sessionID,
            minutes,
            rating,
            reps,
            step,
            text,
            draft,
            part,
            exerciseID,
            field,
            place,
            painful,
            look = null,
            tappedMillis = null,
        )
    }
}

/** The names of [SessionRequest.action]: what Swift's session answers. */
object SessionActions {
    const val SHOW = "show"

    /** Opens the exercise [SessionRequest.look] names, again if it shows already; with none it goes back to the one in front of you. */
    const val LOOK = "look"
    const val START = "start"
    const val LOAD = "load"
    const val REPS = "reps"
    const val TYPE_LOAD = "typeLoad"
    const val TYPE_REPS = "typeReps"
    const val START_TIMER = "startTimer"
    const val LOG = "log"
    const val LOG_TIMED = "logTimed"
    const val UNDO = "undo"
    const val REST_LESS = "restLess"
    const val REST_MORE = "restMore"
    const val REST_SKIP = "restSkip"
    const val MOBILITY_DO = "mobilityDo"
    const val MOBILITY_SKIP = "mobilitySkip"
    const val DISCARD = "discard"
    const val PART_REPS = "partReps"
    const val PART_LOAD = "partLoad"
    const val TYPE_PART_REPS = "typePartReps"
    const val TYPE_PART_LOAD = "typePartLoad"
    const val ADD_BURST = "addBurst"
    const val REMOVE_BURST = "removeBurst"
    const val EDIT_OPEN = "editOpen"
    const val EDIT_RATING = "editRating"
    const val EDIT_SAVE = "editSave"
    const val EDIT_CANCEL = "editCancel"

    /** The question a tap on Missed may have Swift ask ([LoggerView.asksMissed]) is closed. */
    const val MISSED_CLOSE = "missedClose"
    const val SKIP_ITEM = "skipItem"
    const val DO_NOW = "doNow"
    const val ADD_SET = "addSet"
    const val SPLIT = "split"
    const val STRAIGHTEN = "straighten"
    const val SWAP = "swap"
    const val CONDITIONING_START = "conditioningStart"
    const val CONDITIONING_DONE = "conditioningDone"
    const val CARDIO_KEEP_GOING = "cardioKeepGoing"
    const val CARDIO_STEP = "cardioStep"
    const val CARDIO_TYPE = "cardioType"
    const val CARDIO_RATE = "cardioRate"
    const val CARDIO_BACK = "cardioBack"
    const val CARDIO_LOG = "cardioLog"
    const val HEAT_COOLER = "heatCooler"
    const val HEAT_HOTTER = "heatHotter"
    const val HEAT_TYPE = "heatType"
    const val HEAT_START = "heatStart"
    const val HEAT_DONE = "heatDone"
    const val HEAT_RATE = "heatRate"
    const val TEST_RATE = "testRate"
    const val TEST_HURT = "testHurt"
    const val TEST_START = "testStart"
    const val TEST_STOP = "testStop"
    const val TEST_SAVE = "testSave"

    /** "Take it again", for the finished test [SessionRequest.itemID] names. */
    const val RETAKE_TEST = "retakeTest"

    /**
     * What the person has done and won't do again, saved: a set, a cardio piece, a sauna or a test, and the correction of one. Each names
     * its set, and Swift answers one whose set isn't in front any more by changing nothing, so it can be sent again.
     */
    internal val LOGGING = setOf(LOG, LOG_TIMED, EDIT_SAVE, CARDIO_RATE, CARDIO_LOG, HEAT_RATE, TEST_SAVE)

    /**
     * What else the person does that Swift keeps with the session. None of it is sent again: Undo and Skip go by what's in front of them,
     * which can have moved on, and a cardio piece's clock by the moment it's asked.
     */
    internal val CHANGING =
        setOf(
            UNDO,
            REST_LESS,
            REST_MORE,
            REST_SKIP,
            MOBILITY_DO,
            MOBILITY_SKIP,
            SKIP_ITEM,
            DO_NOW,
            ADD_SET,
            SPLIT,
            STRAIGHTEN,
            SWAP,
            RETAKE_TEST,
            CONDITIONING_START,
            CONDITIONING_DONE,
            CARDIO_KEEP_GOING,
        )

    /** [SessionRequest.draft]'s two values. */
    const val DRAFT_DOCK = "dock"
    const val DRAFT_EDIT = "edit"
}

/** The session screen after a request: whether there's a session and everything the page and the dock show. */
@Serializable
data class LiveSessionScreen(
    val status: AppStatus,
    /** Null when no session is running. */
    val live: LiveView?,
    /**
     * The id of the kept session this call closed because it was left past the window, or found finished already: its summary
     * is ready.
     */
    val ended: String?,
    /** The correction that is open, with its numbers as they stand. */
    val edit: EditView?,
    /**
     * Whether what the request logs or corrects is in; null for one that does neither. One that isn't has been answered all the same: its
     * set isn't in front, a refused number holds it, or Missed asks how many.
     */
    val saved: Boolean?,
)

/**
 * A logged set being corrected, or a finished cardio piece: the exercise it was done on (a swap since may have replaced it), and
 * the numbers as they stand.
 */
@Serializable
data class EditView(
    val itemID: String,
    val setID: String,
    val name: String,
    /** The corrected weight; null for an exercise loaded by nothing. */
    val load: LoadView?,
    /** [LoadTitle] of the exercise's basis; null with no load. */
    val loadTitle: LoadTitle?,
    val reps: Int,
    /** A rating's raw value, as it stands. */
    val rating: String?,
    /** Only a rated set has its rating corrected. */
    val kind: SetKind,
    val parts: PartsView?,
    /** A cardio piece's numbers, in order, which are then all there is to correct but the rating: it has no load, reps or parts. */
    val cardio: List<CardioFieldView>?,
    /**
     * The numbers typed as something they can't be, each until it's stepped or typed again. The number that shows is the one it was.
     * While there are any, the first Save saves nothing, and the sheet says why: the last one's reason.
     */
    val refused: List<RefusedNumber>,
    /** Moves each time there is something to say of them: one was refused, or held a Save. */
    val refusedNews: Int,
)

/** A number of the dock's or a correction's that was refused. */
@Serializable
data class RefusedNumber(
    val number: EditNumber,
    /** The burst or drop it's of, from 0; null for the set's own and a cardio piece's. */
    val part: Int?,
)

/** What can be typed into the dock or a correction: a set's load and reps, a cardio piece's numbers, or the sauna's reading. */
@Serializable
enum class EditNumber {
    @SerialName("load")
    Load,

    @SerialName("reps")
    Reps,

    @SerialName("intensity")
    Intensity,

    @SerialName("amount")
    Amount,

    @SerialName("setting")
    Setting,

    @SerialName("minutes")
    Minutes,

    @SerialName("temperature")
    Temperature,
}

@Serializable
data class LiveView(
    val id: String,
    val title: String,
    val startedMillis: Long,
    /** The session's progress, 0 to 1. */
    val progress: Double,
    /** "exercise 3 of 7": 1-based, null once every set is done. */
    val exercise: Int?,
    val exercises: Int,
    /** One ruler for each exercise, up to a count Swift decides; null past it, where the bar is [progress]. */
    val strip: List<StripRuler>?,
    /** The exercise the page shows: the one in front of you (the last once every set is done), or the one looked at. */
    val focus: FocusView?,
    /** What comes after the exercise in front of you; null while another shows. */
    val next: NextExerciseView?,
    /** Another exercise than the one in front of you shows; null while the page follows the session. */
    val look: LookView?,
    val others: List<OtherRow>,
    /** The plan's notes for the day. */
    val notes: List<String>,
    val dock: DockView,
    /** The menu of the exercise that shows; null once every set is done and none is looked at. */
    val options: ItemOptionsView?,
    /** The feedback sheet's joints: raw value ([ChoiceOption.id]) and label. */
    val joints: List<ChoiceOption>,
    /** What the session's notification says, whatever the page shows. */
    val glance: SessionGlanceView,
)

/**
 * What a session says outside the app's window: what's in front of the person. The rest, its message, the title and the progress are
 * [LiveView]'s own. With an [exercise] it's one of three, a set ([target]), a cardio piece ([words]) or a mobility test, and with none it's
 * none of them: any other glance fails to decode, as a [LoadView] does whose amount doesn't match its kind.
 */
@Serializable
data class SessionGlanceView(
    /** The name of the exercise in front, not of one that's looked at; null once every set is done. */
    val exercise: String?,
    /** Which set it is, with its [target]. */
    val position: SetPositionView?,
    val style: SetStyle?,
    /** The set's first set alone, as it's set large: its [style] is said beside it, and its parts aren't. */
    val target: SetLineView?,
    /** What a cardio piece asks for: the engine's sentence. */
    val words: String?,
    /** The same in a word or two, where there's no room for more. */
    val short: String?,
    val mobilityTest: Boolean,
    /** When the session is left for good, if nothing more is done in it. */
    val openUntilMillis: Long,
) {
    init {
        val kinds = listOf(target != null, words != null, mobilityTest).count { it }
        require(kinds == if (exercise == null) 0 else 1) { "A glance says $kinds things of what's in front" }
        require((position != null) == (target != null)) { "A set has a place, and nothing else does" }
        require(style == null || target != null) { "Only a set has a style" }
        require(short == null || words != null) { "Only what a cardio piece asks for has a shorter way to say it" }
    }
}

@Serializable
data class StripRuler(
    val done: Double,
    val skipped: Boolean,
)

/** Another exercise than the one in front of you, opened from "The whole session". */
@Serializable
data class LookView(
    /** The exercise that shows, which is [LiveView.focus]. */
    val itemID: String,
    val doNow: DoNowView?,
    val back: BackView,
)

/** "Do this now" for the exercise looked at. */
@Serializable
data class DoNowView(
    /** Whether the button shows. Without it the words say why. */
    val offered: Boolean,
    /** What waits for it, or why it isn't offered, in the engine's words. */
    val words: String,
    /** "Take it again", for a mobility test that's saved. */
    val retake: Boolean,
)

/** The way back to the exercise in front of you, or to the last one once every set is done. */
@Serializable
data class BackView(
    val name: String,
    val state: BackState,
)

/** The exercise the page shows: what it is, how to do it today and its sets. */
@Serializable
data class FocusView(
    val itemID: String,
    /** The exercise whose page About and the still open. */
    val exerciseID: String,
    val name: String,
    /** The style of an open styled set. */
    val style: SetStyle?,
    val superset: Boolean,
    /** "Main lift", "Accessory": the block's name for one exercise in it, from Swift. */
    val block: String,
    val muscle: String?,
    val insteadOf: String?,
    /** How a superset goes, while it's warming up: its own line over the advice. */
    val supersetWarmup: String?,
    val advice: String?,
    /** A conditioning exercise's plan in the engine's words; it has no set list. */
    val conditioning: String?,
    /** What a conditioning exercise logged. */
    val conditioningDone: ConditioningDoneView?,
    /** How a mobility test is done, which has no set list either. */
    val instructions: String?,
    /** The drawing beside the name of a drill that has steps, which opens its page; null while a rest runs. */
    val howTo: String?,
    /** The warm-ups folded into one line; null when they aren't folded. */
    val warmups: WarmupsView?,
    /** The rows to draw: none for a conditioning exercise or a mobility test. */
    val sets: List<SetRowView>,
)

@Serializable
data class ConditioningDoneView(
    /** "Level 8 · 120 floors · 15 min" in the engine's words, or the minutes alone without numbers. */
    val summary: String,
    val minutes: Int,
    /** Whole beats a minute, when something measured them. */
    val averageHeartRate: Int?,
    /** "Correct it": the session still has it to put right. */
    val canCorrect: Boolean,
)

@Serializable
data class WarmupsView(
    val sets: List<ShortView>,
    val done: Boolean,
)

/** A folded warm-up: its reps, and its load in the gym's unit when there is one. */
@Serializable
data class ShortView(
    val amount: Double?,
    val reps: Int,
)

@Serializable
data class SetRowView(
    val setID: String,
    val warmup: Boolean,
    /** One of a strength block's fast sets: light, unrated, after the work. */
    val fast: Boolean,
    /** Counted apart for warm-ups, work and fast sets. */
    val number: Int,
    val state: RowState,
    val line: SetLineView,
    /** A rating's raw value, and its label. */
    val rating: String?,
    val ratingLabel: String?,
    /** A set logged on the exercise swapped out: its name. */
    val doneOn: String?,
    val style: SetStyle?,
    val note: String?,
    /** A logged set of strength opens for a correction. */
    val editable: Boolean,
    /** What an open set that isn't now wears. */
    val chip: Chip?,
)

/** A set's value: a duration, reps alone or a load with reps, and the parts after a styled set's first set. */
@Serializable
data class SetLineView(
    val kind: LineKind,
    val seconds: Int?,
    val reps: Int,
    val load: LoadView?,
    val parts: List<PartView>,
    /** A rep-out's target: its reps read "8+". */
    val plus: Boolean,
)

/** A burst or a drop after the first set; a drop's [amount] is its weight in the gym's unit. */
@Serializable
data class PartView(
    val reps: Int,
    val amount: Double?,
    /**
     * A drop's weight as the exercise's basis words it (assisted, added, each hand), for the dock's and a correction's parts; null for a
     * burst and in a set's value line, which says a drop's weight as a bare number.
     */
    val load: LoadView?,
    /** "about 8": the logger's guess, until it's changed. */
    val guess: Boolean,
)

/** The Next line: one of its cases, filled and the rest null. */
@Serializable
data class NextExerciseView(
    val name: String,
    /** A conditioning exercise's plan in the engine's words. */
    val conditioning: String?,
    /** The block's label, for an exercise with no work sets. */
    val block: String?,
    val sets: Int?,
    val reps: Int?,
    /** "2 × 12, then a drop set": the engine's words for a styled set, which replace "sets × reps". */
    val styled: String?,
    val load: LoadView?,
    val timed: SetLineView?,
)

/** One exercise's row in "The whole session": one of its cases, filled and the rest null or false. */
@Serializable
data class OtherRow(
    val itemID: String,
    /** The exercise whose page the row's About opens. */
    val exerciseID: String,
    val name: String,
    val current: Boolean,
    /** The one the page shows: the current one, unless another is looked at. */
    val shown: Boolean,
    /** Every set done, and not skipped. */
    val done: Boolean,
    val skipped: Boolean,
    val conditioning: String?,
    val block: String?,
    val setsDone: Int?,
    val setsCount: Int?,
    val options: ItemOptionsView,
)

@Serializable
data class ItemOptionsView(
    val doNow: Boolean,
    val swap: Boolean,
    val addSet: Boolean,
    val weightSteps: Boolean,
    val split: Boolean,
    val straighten: Boolean,
    val skip: Boolean,
)

/** What fills the bottom of the screen. */
@Serializable
data class DockView(
    val kind: DockKind,
    val logger: LoggerView?,
    val rest: RestView?,
    /** The question before mobility, in the engine's words as of now. */
    val mobility: String?,
    /** Done: what Undo takes back. */
    val undo: JustLoggedView?,
    /**
     * The set last logged here, or in a session that was opened again the one Undo takes back, while it still is: when it changes, a set has
     * just been logged. Null once it's taken back.
     */
    val logged: String?,
)

/** The set in front of you. */
@Serializable
data class LoggerView(
    val itemID: String,
    val setID: String,
    val controls: Controls,
    val header: HeaderView,
    val platesPerSide: List<Double>?,
    /** The unit the plates are in. */
    val plateUnit: WeightUnit,
    /** The draft's load; null for an exercise loaded by nothing. */
    val load: LoadView?,
    val loadTitle: LoadTitle?,
    val reps: Int,
    val kind: SetKind,
    /** Whether the compact logger titles the load stepper (Swift's `LoggerControls`); false with no load. */
    val compactLoadTitle: Boolean,
    /** Whether the compact logger titles the reps stepper. */
    val compactRepsTitle: Boolean,
    val styled: Boolean,
    val parts: PartsView?,
    /** "How many did you get?": the choices, from Swift. */
    val missed: List<Int>,
    /** The question is up: Missed was tapped with the reps at the target or over it, so how many they got is still to say. */
    val asksMissed: Boolean,
    val seconds: Int?,
    /** A timed set's or conditioning exercise's clock. */
    val timerStartedMillis: Long?,
    val unilateral: Boolean,
    /** With the controls conditioning. */
    val conditioning: ConditioningView?,
    /** With the controls heat. */
    val heat: HeatView?,
    /** With the controls test. */
    val test: MobilityTestView?,
    /** The test's result that counts in Agility today, in its words ("35 s"); null when none does. */
    val testBest: String?,
    /** As a correction's ([EditView.refused]): while there are any, the first tap that would log the set logs nothing. */
    val refused: List<RefusedNumber>,
    /** As a correction's ([EditView.refusedNews]). */
    val refusedNews: Int,
)

/** A cardio piece in front, as far as it's got: what it asks for and its clock, then its numbers and how it went. */
@Serializable
data class ConditioningView(
    /** What it asks for, in the engine's words. */
    val summary: String,
    /** The plan's minutes: what it's logged with when no clock ran and nobody says otherwise. */
    val minutes: Int,
    val stage: CardioStage,
    /** The numbers to enter, in order; at [CardioStage.HowFar] the amount alone. */
    val fields: List<CardioFieldView>,
    /** The intensity or the amount is blank, so no rating is the usual one yet. */
    val needsNumbers: Boolean,
    /** Until Done on a first time on a machine: what to read off it at the end. */
    val noteForTheEnd: String?,
    /** At [CardioStage.Confirming]: what is still blank. */
    val missingNumbers: String?,
    /** Done can be taken back, to the clock that hasn't stopped. */
    val offersKeepGoing: Boolean,
)

/** One of a cardio piece's numbers, in the person's units and the engine's words. */
@Serializable
data class CardioFieldView(
    val field: CardioField,
    /** "Level", "Floors", "Incline", "Easy pace", "Time". */
    val label: String,
    /** As it's shown: "–" when it's blank. */
    val number: String,
    val blank: Boolean,
    /** "floors", "/500 m", "%", "min"; null for a level. */
    val symbol: String?,
    /** The label says the unit already, "Floors" over 120, so the symbol needn't be shown. */
    val labelSaysUnit: Boolean,
    /** What typing a new number starts from; empty when it's blank. */
    val typedText: String,
    /** What can be typed, said of one that was refused: "Between 10 and 500 floors." */
    val accepts: String,
)

/** The sauna or steam room's thermometer and timer. */
@Serializable
data class HeatView(
    /** The reading in whole degrees of the unit shown, read or not. */
    val shown: Int,
    val fahrenheit: Boolean,
    /** The minutes aimed for at this reading. */
    val minutes: Int,
    val explanation: HeatExplanationView,
    val startedMillis: Long?,
    /**
     * While the timer runs, when its countdown ends: Swift's, so Kotlin adds no minutes to a start. Null before it starts and
     * once Done is tapped.
     */
    val endsAtMillis: Long?,
    /** Done was tapped: the thermometer gives way to how it felt. */
    val finished: Boolean,
)

/** Where today's minutes come from: the first time, or what the last time said. */
@Serializable
data class HeatExplanationView(
    val first: Boolean,
    val minutes: Int,
    /** The reading the first time assumed, or the last time's, in whole degrees of the unit shown; null when the last time read none. */
    val shown: Int?,
    /** What the last time's rating changed. Null the first time. */
    val change: HeatChange?,
    /** Hotter or cooler, when today's reading is 2 °C or more from the last time's. */
    val today: HeatToday?,
)

@Serializable
data class HeaderView(
    val label: HeaderLabel,
    val number: Int?,
    val count: Int?,
    val reps: Int?,
    val stopAtFormBreakdown: Boolean,
    /** With work. */
    val style: SetStyle?,
    val lastTime: SetLineView?,
)

@Serializable
data class PartsView(
    val style: SetStyle,
    val parts: List<PartView>,
    val canAddBurst: Boolean,
    val canRemoveBurst: Boolean,
    /** Why there are no parts, when there are none. */
    val empty: PartsEmpty?,
)

@Serializable
data class RestView(
    val startedMillis: Long,
    val endsAtMillis: Long,
    /** The drill to use the rest, by name. */
    val filler: String?,
    /** The same drill, whose page the line opens. */
    val fillerID: String?,
    val logged: JustLoggedView?,
    /** What the last rating changed. */
    val message: String?,
    val next: NextSetView?,
    /** The exercise the rest's alarm says is next. */
    val upNext: String?,
)

@Serializable
data class JustLoggedView(
    val warmup: Boolean,
    val fast: Boolean,
    val number: Int,
    val rating: String?,
    val ratingLabel: String?,
    val repOutReps: Int?,
    /** The set Undo would take back, by its id; null when it would take none. */
    val undoes: String?,
)

@Serializable
data class NextSetView(
    val warmup: Boolean,
    val fast: Boolean,
    val number: Int,
    val count: Int,
    val style: SetStyle?,
    /** Named when it isn't the rest's exercise. */
    val exercise: String?,
    val repOut: Boolean,
    val stopAtFormBreakdown: Boolean,
    /** Its first set alone, a rep-out's with [SetLineView.plus]. */
    val target: SetLineView,
    val platesPerSide: List<Double>?,
    val plateUnit: WeightUnit,
    val bar: Double?,
)

/** An exercise's swaps: what it can be swapped for in this gym. */
@Serializable
data class SwapRequest(
    val itemID: String,
    /** Empty for the best fits; else searched for by name. */
    val query: String,
)

@Serializable
data class SwapScreen(
    val options: List<SwapOption>,
)

@Serializable
data class SwapOption(
    val exerciseID: String,
    val name: String,
    /** Why it fits, in the engine's words. */
    val reason: String?,
)

/**
 * The debug entry: what `-seedSampleData`, `-outOfStep`, `-strengthBlock`, `-forgotClass`, `-askRecovery`, `-startSession`,
 * `-sessionAt`, `-gymSauna`, `-macro` and `-sharedProfile` ask for.
 */
@Serializable
data class DebugSession(
    val seedSampleData: Boolean,
    /** The two blocks that take the assessment's place: one whose schedule has moved on since, and one for strength alone. */
    val outOfStep: Boolean,
    val strengthBlock: Boolean,
    val forgotClass: Boolean,
    val askRecovery: Boolean,
    val startSession: Boolean,
    /** A sample lifter's point by name; one Swift doesn't know is the set in front. */
    val sessionAt: String?,
    val gymSauna: Boolean,
    /** What Stadig Macro has shared (`cut`, `plan`, `learning`, `fast`, `scores`, `old`, `damaged`, `newer`); null for nothing. */
    val macro: String?,
    /** Whether Stadig Macro has set the profile up already. */
    val sharedProfile: Boolean,
)

/** Finish, with how the session felt. */
@Serializable
data class FinishRequest(
    val sessionID: String,
    /** 1 drained to 5 great. */
    val energy: Int,
    /** 0 none to 3 very sore. */
    val soreness: Int,
    /** Joints' raw values ([LiveView.joints]'s ids). */
    val joints: List<String>,
    /** When Finish was tapped, by the phone's clock: the session ended then, however much later it's saved. */
    val tappedMillis: Long,
)

@Serializable
data class FinishResult(
    val status: AppStatus,
    /** Null when nothing was in the session, so it kept nothing and has no summary. */
    val summaryID: String?,
)

// The words Swift sends as tokens, which LiveText puts in the person's.

/** A set's style, by `SetStyle`'s raw value. */
@Serializable
enum class SetStyle {
    @SerialName("restPause")
    RestPause,

    @SerialName("dropSet")
    DropSet,
}

/** What a row of the set list is doing. */
@Serializable
enum class RowState {
    @SerialName("logged")
    Logged,

    @SerialName("skipped")
    Skipped,

    @SerialName("now")
    Now,

    @SerialName("upNext")
    UpNext,

    @SerialName("open")
    Open,
}

/** What an open set that isn't now wears: its style, or what the set is for. */
@Serializable
enum class Chip {
    @SerialName("restPause")
    RestPause,

    @SerialName("dropSet")
    DropSet,

    @SerialName("toFormBreakdown")
    ToFormBreakdown,

    @SerialName("asManyAsYouCan")
    AsManyAsYouCan,

    @SerialName("findWeight")
    FindWeight,

    @SerialName("easy")
    Easy,

    @SerialName("fast")
    Fast,
}

/** How a [SetLineView] reads. */
@Serializable
enum class LineKind {
    @SerialName("duration")
    Duration,

    @SerialName("reps")
    Reps,

    @SerialName("load")
    Load,
}

/** What the exercise in front of you is to someone looking at another. */
@Serializable
enum class BackState {
    @SerialName("now")
    Now,

    /** A rest runs before its next set. */
    @SerialName("upNext")
    UpNext,

    /** Every set of the session is done. */
    @SerialName("done")
    Done,
}

@Serializable
enum class DockKind {
    @SerialName("logger")
    Logger,

    @SerialName("rest")
    Rest,

    @SerialName("mobility")
    Mobility,

    @SerialName("done")
    Done,
}

/** Which controls the set in front takes. */
@Serializable
enum class Controls {
    @SerialName("strength")
    Strength,

    @SerialName("timed")
    Timed,

    @SerialName("conditioning")
    Conditioning,

    @SerialName("heat")
    Heat,

    /** The session's mobility test. */
    @SerialName("test")
    Test,
}

/** What kind of set it is: a warm-up, a fast set, a rep-out, or one that is rated. */
@Serializable
enum class SetKind {
    @SerialName("warmup")
    Warmup,

    @SerialName("fast")
    Fast,

    @SerialName("repOut")
    RepOut,

    @SerialName("rated")
    Rated,
}

/** The set's header, which Swift says by what the set is for. */
@Serializable
enum class HeaderLabel {
    @SerialName("warmup")
    Warmup,

    @SerialName("fast")
    Fast,

    @SerialName("repOut")
    RepOut,

    @SerialName("pickWeight")
    PickWeight,

    @SerialName("findingWeight")
    FindingWeight,

    @SerialName("work")
    Work,
}

/** What the load is called, by how the exercise is loaded. */
@Serializable
enum class LoadTitle {
    @SerialName("added")
    Added,

    @SerialName("assistance")
    Assistance,

    @SerialName("eachHand")
    EachHand,

    @SerialName("weight")
    Weight,
}

/** Why a styled set has no parts. */
@Serializable
enum class PartsEmpty {
    @SerialName("noBursts")
    NoBursts,

    @SerialName("noDrops")
    NoDrops,

    @SerialName("nothingLighter")
    NothingLighter,
}

/** How far through a cardio piece they are. */
@Serializable
enum class CardioStage {
    @SerialName("ready")
    Ready,

    @SerialName("running")
    Running,

    /** Done: the numbers to put right, and how it went. */
    @SerialName("confirming")
    Confirming,

    /** "Didn't finish" with the amount still as asked: how much of it there was. */
    @SerialName("howFar")
    HowFar,
}

/** Which of a cardio piece's numbers. */
@Serializable
enum class CardioField {
    @SerialName("intensity")
    Intensity,

    @SerialName("amount")
    Amount,

    @SerialName("setting")
    Setting,

    @SerialName("minutes")
    Minutes,
}

/** What the last time's rating changed in the sauna's minutes. */
@Serializable
enum class HeatChange {
    @SerialName("more")
    More,

    @SerialName("same")
    Same,

    @SerialName("less")
    Less,
}

/** Today's reading against the last time's. */
@Serializable
enum class HeatToday {
    @SerialName("hotter")
    Hotter,

    @SerialName("cooler")
    Cooler,
}
