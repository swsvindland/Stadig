package dev.svindland.stadig.lift.shared

import kotlinx.serialization.Serializable

// Body and the tape's sheet as Swift has them: the mirror of LiftCore's BodyScreen.swift, field for field, decoded
// strictly with BridgeJson. The body-screen*.json and measurement-*.json files in Android/bridge/Contract hold the
// two to one shape (ContractTests in Swift, ContractTest here); to change it, change Swift's types first, then these
// to match.
//
// Every length and weight on Body is in the person's units, unrounded: the page writes them to one decimal, and a
// ratio to two. A ratio's name, a finding and what to do about it come as text; the sentences made of the rest are
// this app's.

/** Body. Before onboarding there are the units and nothing else. */
@Serializable
data class BodyScreen(
    /** Null with nothing measured. */
    val lastCheckIn: LastCheckInView?,
    /** "cm" or "inch", and "kg" or "lb". */
    val lengthUnit: String,
    val weightUnit: String,
    /** Physique's score and how far it has moved since the look-back began; null without a score. */
    val physique: StatLineView?,
    val waistToHeight: WaistToHeightView?,
    /** Null until the waist has been measured twice. */
    val waist: WaistTrendView?,
    /** The last reading of each size there is one of, in Body's order. */
    val tape: List<TapeReadingView>,
    val proportions: ProportionsView?,
    /** How many progress photos there are. */
    val photos: Int,
    /** Every check-in, newest first. */
    val checkIns: List<CheckInRowView>,
)

@Serializable
data class LastCheckInView(
    /** "today", "thisWeek", which its weekday names, or "earlier". */
    val kind: String,
    val day: String,
)

@Serializable
data class WaistToHeightView(
    val ratio: Double,
    val healthy: Boolean,
    /** Along a ruler from 0.40 to 0.60, 0 to 1. */
    val fraction: Double,
)

/** The waist from the first check-in to the last. */
@Serializable
data class WaistTrendView(
    /** Oldest first; at least two. */
    val points: List<WaistPointView>,
    val weeks: Int,
    /** Below zero is smaller. */
    val change: Double,
    /** Whichever way. */
    val perWeek: Double,
    /** What the chart covers, and the round values to draw lines at. */
    val low: Double,
    val high: Double,
    val marks: List<Double>,
    /** Whether the last was today. */
    val endsToday: Boolean,
)

@Serializable
data class WaistPointView(
    val day: String,
    val value: Double,
)

@Serializable
data class TapeReadingView(
    /** "chest", "waist", "hips", "arm" or "thigh". */
    val field: String,
    val value: Double,
    /** Since the first time it was measured; null when that was the only one. */
    val change: Double?,
    /** Whether the change is good news: a smaller waist is, and the rest just are. */
    val good: Boolean,
)

/** Proportions, left against right and what the program does about them: the row on Body and the page it opens. */
@Serializable
data class ProportionsView(
    /** Whether the tape has been used at all. Without, the page says how to begin. */
    val measured: Boolean,
    /** What the targets are called, "V-taper". Null when they're off. */
    val targets: String?,
    val ratios: List<RatioView>,
    val bodyFat: BodyFatView?,
    val ffmi: FFMIView?,
    /** As last known, and how far it has moved since the first. */
    val waist: Double?,
    val waistChange: Double?,
    /** Each limb measured on both sides. */
    val sides: List<SidesView>,
    /** The sides that lag, without a title. Empty: even enough. */
    val lagging: List<AdviceLineView>,
    /** The areas the program brings up, then the ratios that fat loss closes. */
    val gaps: List<AdviceLineView>,
    /** How many of [gaps] are the program's. */
    val toWorkOn: Int,
    /** Whether the next block leaves them alone, by the person's own setting. */
    val autoPrioritiseOff: Boolean,
)

@Serializable
data class RatioView(
    val label: String,
    val value: Double,
    /** "fatLoss", "target" (with [target]) or "onTarget". */
    val caption: String,
    /** "0.72 or under". */
    val target: String?,
)

@Serializable
data class BodyFatView(
    val percent: Double,
    /** "health", "entered" or "tape", which is an estimate. */
    val source: String,
)

@Serializable
data class FFMIView(
    val value: Double,
    /** As it's said after a number: "some room to build". */
    val band: String,
    /** Made with an estimated body fat: about a point either way. */
    val estimated: Boolean,
)

@Serializable
data class SidesView(
    val limb: String,
    val left: Double,
    val right: Double,
    val laggingLeft: Boolean,
    val laggingRight: Boolean,
)

@Serializable
data class AdviceLineView(
    val title: String?,
    val finding: String,
    val action: String?,
)

@Serializable
data class CheckInRowView(
    /** What [MeasurementRequest.id] opens, and what [LiftAppModel.delete] takes with "measurement". */
    val id: String,
    val day: String,
    val waist: Double?,
    val shoulders: Double?,
    val weight: Double?,
)

/** A check-in opened, a size typed, or a Save. */
@Serializable
data class MeasurementRequest(
    /**
     * Save. A number that's still in its field goes ahead of it, in a request of its own: the first Save over one
     * that was refused saves nothing, and the next, once it has been said, saves what shows.
     */
    val save: Boolean,
    /** To open one that's kept. Null with no draft either: a new one. */
    val id: String?,
    /**
     * The field [text] was typed in, by its name in the draft. Sent once for what was typed, ahead of the Save: sent along
     * with each Save, a refused one is refused anew, and holds every one of them.
     */
    val changed: String?,
    /** As typed; nothing typed clears it. */
    val text: String?,
    /** Null to open the sheet, and only then. */
    val draft: MeasurementDraftView?,
)

/** The sheet's draft: kept here and sent back. */
@Serializable
data class MeasurementDraftView(
    /** What it's saved under, made when the sheet opened, so that saving twice writes one row. */
    val id: String,
    /** The person's to pick, up to [MeasurementScreen.latestDay]. One that was kept ahead of it, further east, stays. */
    val day: String,
    /**
     * Each size as it's stored, by its name. One that wasn't measured isn't there. Swift's to change, a typed one by
     * [MeasurementRequest.changed].
     */
    val values: Map<String, Double>,
    /** What it was as the sheet opened on it, by which a Save knows what has been changed there. Null for a new one. */
    val opened: MeasurementOpenedView?,
)

/** A kept check-in as its sheet opened on it. */
@Serializable
data class MeasurementOpenedView(
    val day: String,
    /** As the draft's. */
    val values: Map<String, Double>,
)

@Serializable
data class MeasurementScreen(
    val draft: MeasurementDraftView,
    /** Whether it has never been saved: there's nothing to delete then. */
    val isNew: Boolean,
    /**
     * In the sheet's order. One from before both sides were measured is there only for a check-in that has it, emptied
     * since or not.
     */
    val fields: List<MeasurementFieldView>,
    /** Moves each time there is something to say of a refused one: it was refused, or held a Save. */
    val refusedNews: Int,
    /** "cm" or "inch", and "kg" or "lb". */
    val lengthUnit: String,
    val weightUnit: String,
    /** The last day there is to pick: today. */
    val latestDay: String,
    /** Whether Health Connect gives the app a weight, or would. */
    val weightFromHealth: Boolean,
    /** There's something in it. */
    val canSave: Boolean,
    /** The status after a save: the sheet closes. */
    val done: AppStatus?,
)

@Serializable
data class MeasurementFieldView(
    /** "neckCm", "waistCm" and the rest, whatever unit it shows in. */
    val field: String,
    /** What it shows, in the person's unit to one decimal. */
    val value: Double?,
    /** What was typed for it was refused, until it's typed again. [value] is the one it was. */
    val refused: Boolean,
)
