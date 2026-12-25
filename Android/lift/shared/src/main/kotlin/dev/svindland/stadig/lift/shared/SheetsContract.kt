package dev.svindland.stadig.lift.shared

import kotlinx.serialization.Serializable

// The sheets Today opens, as Swift has them: the mirror of LiftCore's SheetsContract.swift, field for field, decoded strictly
// with BridgeJson. The life-mode, activity and check-in files in Android/bridge/Contract hold the two to one shape
// (ContractTests in Swift, ContractTest here); to change it, change Swift's types first, then these to match.
//
// Each sheet has one request and one screen. The first request has no draft, and opens the sheet. Every one after it sends the
// draft of the last screen, changed as the person changed it, and Swift answers it as its rules leave it. A screen therefore
// keeps the draft it was last answered, with its ids: they are what makes a save that is sent twice one save. The status in
// `done` says that it's saved and the sheet closes; without one there is still something to do in it.

/** What the life mode sheet asks for. */
@Serializable
data class LifeModeRequest(
    /** "show", "save", "end" or "delete". */
    val action: String,
    /**
     * Opening the sheet: the period to open ([LifeModeBannerView.id]), or else the kind of a new one in [choice], "vacation",
     * "crunch", "injury" or "illness".
     */
    val periodID: String?,
    val choice: String?,
    /** Null to open the sheet, and only then. */
    val draft: LifeModeDraftView?,
    /** The date in [draft] that was just moved, "start" or "end", for the other to give way. */
    val moved: String?,
    /**
     * A tap in the injury's list: the exercise, and what the tap asked for, which is what its row didn't say. It's what should be
     * true and not a turn of what is, so one that's sent again, or late, asks for the same whatever the store has by then. Only the
     * draft changes, and Save keeps it. A tap goes by itself, with "show".
     */
    val change: InjuryChangeView?,
    /**
     * What's typed in the list's search, "" for nothing yet. The list is open while there is one: without it the answer has no
     * [LifeModeScreen.exercises].
     */
    val query: String?,
)

/** A period as the sheet has it. */
@Serializable
data class LifeModeDraftView(
    val id: String,
    /** "vacation", "crunch", "injury" or "illness", with the kind's own part in [crunch], [injury] or [illness]. */
    val kind: String,
    val start: String,
    /** The end the period has. Kept while it's open-ended, for the switch to bring back; the picker shows [LifeModeScreen.until]. */
    val end: String?,
    /** "Until it's better". */
    val openEnded: Boolean,
    val crunch: CrunchView?,
    val injury: InjuryDraftView?,
    /** One of [LifeModeScreen.illnesses]' ids. */
    val illness: String?,
)

/** A crunch's dials. */
@Serializable
data class CrunchView(
    /** What's free for a session, one of [LifeModeScreen.minutes]; 0 for nothing. */
    val minutes: Int,
    /** One of [LifeModeScreen.equipment]'s ids, and one of [LifeModeScreen.food]'s. */
    val equipment: String,
    val food: String,
    /** Whether Discipline leaves the time out. */
    val exempt: Boolean,
)

@Serializable
data class InjuryDraftView(
    /** One for each joint that hurts. */
    val parts: List<InjuredPartView>,
    /** One of [LifeModeScreen.severities]' ids. */
    val severity: String,
    val note: String,
    /**
     * What was tapped in the list of exercises since the sheet opened: Swift's to change ([LifeModeRequest.change]). A save makes these
     * changes to the lists the store has by then, and leaves the rest of them alone.
     */
    val changes: List<InjuryChangeView>,
)

/** An exercise set aside or allowed by hand, in a draft. */
@Serializable
data class InjuryChangeView(
    val exerciseID: String,
    /** Set aside; else allowed. */
    val out: Boolean,
)

@Serializable
data class InjuredPartView(
    /** One of [LifeModeScreen.joints]' ids, and one of [LifeModeScreen.sides]'. A joint there's one of is "both". */
    val joint: String,
    val side: String,
)

/** The life mode sheet. */
@Serializable
data class LifeModeScreen(
    val draft: LifeModeDraftView,
    /** Not saved yet: nothing to end or delete. */
    val isNew: Boolean,
    /** What the kind is called. */
    val title: String,
    /** Whether "Until it's better" is asked. */
    val allowsOpenEnd: Boolean,
    /** The end the picker shows, while it isn't open-ended. */
    val until: String,
    val canSave: Boolean,
    /** Whether "End it now" is offered. */
    val canEnd: Boolean,
    /** How many exercises the injury sets aside; null without a part that hurts. */
    val setAside: Int?,
    /** The injury's exercises, while their list is open ([LifeModeRequest.query]); null otherwise, and for any other kind. */
    val exercises: List<InjuryExerciseView>?,
    /** "Free per session"'s choices, 0 for none. */
    val minutes: List<Int>,
    val equipment: List<ChoiceOption>,
    val food: List<ChoiceOption>,
    val joints: List<JointOption>,
    val sides: List<ChoiceOption>,
    val severities: List<ChoiceOption>,
    /** Each with what it's like, as its detail. */
    val illnesses: List<ChoiceOption>,
    /** The status after a save, an end or a delete: the sheet closes. */
    val done: AppStatus?,
)

/** A row of the injury's list: an exercise that loads a joint that hurts, or was set aside by hand. */
@Serializable
data class InjuryExerciseView(
    val exerciseID: String,
    val name: String,
    /** How hard it loads the joints that hurt: none for one set aside by hand that loads none of them. */
    val loads: List<JointLoadView>,
    /** Set aside; else allowed. */
    val out: Boolean,
)

@Serializable
data class JointOption(
    val id: String,
    val label: String,
    /** Whether there's a left and a right to pick. */
    val paired: Boolean,
)

/** What the activity sheet asks for. */
@Serializable
data class ActivityRequest(
    val save: Boolean,
    /** Opening the sheet: the regular class it's for ([DeclaredView.recurringID]), if any. */
    val declaredID: String?,
    /** Opening the sheet: when it happened. Without one it's [week]'s, and without either it's now. */
    val startMillis: Long?,
    /** Opening the sheet from the week's "Log something else": [WeekQuestionsView.week], whose last evening it starts on. */
    val week: String?,
    /** Null to open the sheet, and only then. */
    val draft: ActivityDraftView?,
)

/** An activity as the sheet has it. */
@Serializable
data class ActivityDraftView(
    val id: String,
    /** One of [ActivityScreen.activities]' ids. */
    val type: String,
    val startMillis: Long,
    val minutes: Int,
    /** 1 to 10. */
    val intensity: Int,
    /** One of [ActivityScreen.classTypes]' ids. */
    val classType: String,
    val rounds: Int,
    /** The round it happened in, one of [ActivityScreen.gassedAfter]; null for never. */
    val gassed: Int?,
    val note: String,
    /** The regular class it's logged for. */
    val declaredID: String?,
)

/** The activity sheet. */
@Serializable
data class ActivityScreen(
    val draft: ActivityDraftView,
    val activities: List<ChoiceOption>,
    /** The stats it counts toward, by name; none for an activity that counts toward none. */
    val credits: List<String>,
    /** The word beside the number: "easy", "moderate", "hard" or "allOut". */
    val effort: String,
    /** Whether the class type and the rounds are asked. */
    val martialArt: Boolean,
    val classTypes: List<ChoiceOption>,
    /** The rounds "Gassed after" offers beside never; empty without rounds, where it isn't asked. */
    val gassedAfter: List<Int>,
    val minutes: Bounds,
    val intensity: Bounds,
    val rounds: Bounds,
    /** Now: nothing is logged that hasn't happened. */
    val latestStartMillis: Long,
    /** The status after a save: the sheet closes. */
    val done: AppStatus?,
)

/**
 * What the check-in asks for. What Swift has to read or time is named in [changed], with what it takes: a typed number and a hold.
 * Anything else (a rating, whether it hurt, the benchmark, "Record it", the time's minutes and seconds) is only changed in the draft.
 */
@Serializable
data class CheckInRequest(
    /**
     * Save. A number that's still in its field goes ahead of it, in a request of its own, as the session's do: the first Save over
     * one that was refused saves nothing, and the next, once it has been said, saves what shows.
     */
    val save: Boolean,
    /** "value", "holdStart" or "holdStop". */
    val changed: String?,
    /** holdStart and holdStop: which test. Swift times it from the call's now. */
    val test: String?,
    /** value: the metres or floors as typed; nothing typed clears them. */
    val text: String?,
    /**
     * value: the benchmark they were typed for, by its id. When the draft has another by the time they get to Swift, they're left
     * alone: 80 floors aren't 80 metres.
     */
    val benchmark: String?,
    /** Null to open the check-in, and only then. */
    val draft: CheckInDraftView?,
)

/** The check-in as it's being taken. */
@Serializable
data class CheckInDraftView(
    /** One for each of [CheckInScreen.tests], in the same order. */
    val tests: List<MobilityEntryView>,
    /** The id each test's result is saved under, by the test. Sent back whole: a request without one of them is refused. */
    val ids: Map<String, String>,
    /** The one picked, one of [CheckInScreen.benchmarks]' ids. Picking another is a change to this, and to nothing else here. */
    val benchmark: String,
    /**
     * The one [benchmarkValue] and [recordTime] were entered for: Swift's to set, and sent back as it came. It's how Swift knows that
     * another has been picked since, and drops them.
     */
    val enteredFor: String,
    /** Metres or floors, as last read. */
    val benchmarkValue: Double?,
    /**
     * "Record it", what the switch shows and what it changes: whether Save keeps the benchmark. For metres and floors Swift answers it
     * on once there's a value; switched off, the value goes, and switched on without one it comes back off.
     */
    val recordTime: Boolean,
    /** A timed benchmark's time. */
    val minutes: Int,
    val seconds: Int,
    val benchmarkID: String,
)

/** What has been entered for one test. */
@Serializable
data class MobilityEntryView(
    val test: String,
    /** The place in the test's [MobilityTestView.ratings], from 0. */
    val rating: Int?,
    /** When a hold was last started, and the whole seconds held once it stopped: Swift's to set. */
    val startedMillis: Long?,
    val held: Int?,
    val painful: Boolean,
)

/** The check-in's sheet. */
@Serializable
data class CheckInScreen(
    val draft: CheckInDraftView,
    /**
     * The day of the last check-in with the tape, while that still counts for this week's. One with only a weight in it
     * counts too, as on iOS. Null: it's still to do.
     */
    val measured: String?,
    /** Each of the draft's tests as the page shows it, in the same order. */
    val tests: List<MobilityTestView>,
    /** Each with how it's done, as its detail. */
    val benchmarks: List<ChoiceOption>,
    /** "timeSeconds", "distanceMeters" or "floors": what the picked one is measured in. */
    val benchmarkMeasure: String,
    /** What was typed for its value was refused, until it's typed again. The draft's is the one it was. */
    val benchmarkRefused: Boolean,
    /** Moves each time there is something to say of that: it was refused, or held a Save. */
    val refusedNews: Int,
    val minutes: Bounds,
    val seconds: Bounds,
    /** No hold is running, and no pain is without a result. While one is, [canSave] is off whatever is still being typed. */
    val testsSettled: Boolean,
    val canSave: Boolean,
    /** The status after a save: the sheet closes. */
    val done: AppStatus?,
)
