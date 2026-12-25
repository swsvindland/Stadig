package dev.svindland.stadig.lift.shared

import kotlinx.serialization.Serializable

// The gym's page, and the step one exercise's machine goes up by, as Swift has them: the mirror of LiftCore's
// GymContract.swift, field for field, decoded strictly with BridgeJson. The gym-edit-*.json and weight-step-*.json files in
// Android/bridge/Contract hold the two to one shape (ContractTests in Swift, ContractTest here); to change it, change
// Swift's types first, then these to match.
//
// Every load here is in the gym's own unit, unrounded.

/**
 * What the page edits of the gym, held here and sent back. Of what's here only the name is this app's to change; the rest are Swift's,
 * by a [GymTap].
 */
@Serializable
data class GymDraft(
    val name: String,
    /** The id of one of [GymEditScreen.kinds]. */
    val kind: String,
    /** "kg" or "lb". */
    val unit: String,
    val bar: Double,
    val plates: List<Double>,
    val dumbbellStep: Double,
    val dumbbellMax: Double,
    val machineStep: Double,
    /** Ids, in the order the chips have. */
    val equipment: List<String>,
    /** Fixtures and recovery rooms alike. */
    val apparatus: List<String>,
    val ownSteps: List<OwnStepValue>,
    /** Whether the person has said that there's a sauna or steam room, or that there isn't. */
    val recoveryAnswered: Boolean,
)

@Serializable
data class OwnStepValue(
    val exerciseID: String,
    val step: Double,
)

/** One tap on the page. */
@Serializable
data class GymTap(
    /** "unit", "kind", "equipment", "fixture", "recovery", "dumbbellMax", "dumbbellStep", "machineStep" or "clearStep". */
    val what: String,
    /** What was tapped, by its id. An exercise's for "clearStep"; null for the three steppers. */
    val id: String?,
    /** Whether the gym should have it: equipment's, a fixture's and a recovery room's. */
    val on: Boolean?,
    /** Which way, for the three steppers. */
    val up: Boolean?,
)

/** The page opened, changed or saved. */
@Serializable
data class GymEditRequest(
    /** What the page changed is put onto the gym as it is by now. With nothing changed nothing is written. */
    val save: Boolean,
    /** The two halves of the page's copy, from the last answer. Neither to open one on the gym as it is. */
    val original: GymDraft?,
    val draft: GymDraft?,
    /** Made to the draft. */
    val tap: GymTap?,
)

@Serializable
data class GymEditScreen(
    /** What the page started from, and what's on it. Both are the gym as it is while nothing on the page has been changed. */
    val original: GymDraft,
    val draft: GymDraft,
    /** Every one there is, of which the draft has some. */
    val kinds: List<ChoiceOption>,
    val equipment: List<ChoiceOption>,
    val fixtures: List<ChoiceOption>,
    val recovery: List<ChoiceOption>,
    val dumbbellMax: StepperEnds,
    val dumbbellStep: StepperEnds,
    val machineStep: StepperEnds,
    /** The draft's, by name. */
    val ownSteps: List<OwnStepView>,
    /** The status after a save, also one that had nothing to write. */
    val done: AppStatus?,
)

@Serializable
data class StepperEnds(
    val canLower: Boolean,
    val canRaise: Boolean,
)

@Serializable
data class OwnStepView(
    val exerciseID: String,
    val name: String,
    val step: Double,
)

/** The step of one exercise's machine asked for, typed, or given up for the gym's usual. */
@Serializable
data class WeightStepRequest(
    /** "show", "save" or "reset". */
    val action: String,
    val exerciseID: String,
    /** As typed, for "save". */
    val text: String?,
)

@Serializable
data class WeightStepScreen(
    /** The exercise's. */
    val name: String,
    /** The person's own gym, also while a life mode has them train somewhere else. */
    val gym: String,
    val unit: String,
    /** The step it has of its own; null when it goes by the gym's. */
    val own: Double?,
    /** The gym's for such equipment; null without plates to make one. */
    val usual: Double?,
    /** What was typed can't be a step, and nothing is saved. */
    val refused: Boolean,
    /** The status after a save or a reset, also one that had nothing to write. */
    val done: AppStatus?,
)
