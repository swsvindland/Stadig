package dev.svindland.stadig.macro.shared

import kotlinx.serialization.Serializable

// Stadig Macro's app model as Swift sends it: the mirror of MacroCore's MacroContract.swift, field for field, decoded
// strictly with BridgeJson. The files macro-*.json in Android/bridge/Contract hold the two to one shape (MacroContractTests
// in Swift, MacroContractTest here); to change it, change Swift's types first, then these to match. No field has a default
// value: an optional is nullable, and a key Swift leaves out reads as null. Nothing here is calculated on this side.

/** Whether the person has set up, and which write and day the answer is for. */
@Serializable
data class MacroAppStatus(
    val onboarded: Boolean,
    /** The writes the Swift handle has made, from 0: screens read again when it moves. */
    val revision: Long,
    /** Today in the zone the call named, as "2026-12-14". */
    val today: String,
)

/** What setup's ViewModel asks for: the step it is on, how far to move, and the answers as they stand. */
@Serializable
data class MacroOnboardingRequest(
    /** A `MacroOnboardingStep` raw value: welcome, about, weight or start. */
    val step: String,
    /** 1 forward, -1 back, 0 stay. */
    val move: Int,
    /** Null on the first request: Swift starts from fresh answers. */
    val answers: MacroOnboardingAnswers?,
    /** A language tag ("nb-NO"): its region picks the first units. What is typed reads the same in every locale. */
    val localeID: String,
)

/** Every answer setup collects, the two numbers as they were typed. */
@Serializable
data class MacroOnboardingAnswers(
    /** `OutcomeGoal` raw values, in the order picked. */
    val goals: List<String>,
    /** "kg" or "lb"; lengths follow it. */
    val weightUnit: String,
    val sex: String,
    /** Null until one is picked; the year to show is the screen's. */
    val birthYear: Int?,
    /** As typed, whichever units are chosen. */
    val heightText: String,
    /** 0 to 7. */
    val daysPerWeek: Int,
    val experience: String,
    /** As typed, whichever units are chosen. */
    val weightText: String,
)

/** One choice in a list: the raw value to send back as [id], and Swift's word for it. */
@Serializable
data class MacroChoice(
    val id: String,
    val label: String,
)

/** Setup's screen for a step: the answers as Swift keeps them, what the step allows, and every list it might show. */
@Serializable
data class MacroOnboardingScreen(
    val step: String,
    /** How far through, "2 of 3": the welcome is 0. */
    val position: Int,
    val count: Int,
    val answers: MacroOnboardingAnswers,
    val goals: List<MacroChoice>,
    val sexes: List<MacroChoice>,
    val experiences: List<MacroChoice>,
    /** The year to show, and the first and last a person could be born in. */
    val birthYear: Int,
    val firstYear: Int,
    val lastYear: Int,
    /** "kg" or "lb", "cm" or "in". */
    val weightSymbol: String,
    val lengthSymbol: String,
    /** Whether what's typed isn't a weight a person could be. */
    val weightRefused: Boolean,
    val canContinue: Boolean,
    /** Whether the button here ends setup. */
    val finishes: Boolean,
    /** The starting point, on its own step. */
    val start: MacroStart?,
)

/** The formula's maintenance for the answers, and how it splits. */
@Serializable
data class MacroStart(
    val kcal: Int,
    val protein: MacroShare,
    val carbs: MacroShare,
    val fat: MacroShare,
    /** How long the assessment runs. */
    val assessmentDays: Int,
)

/** One macro of a starting point: its grams, and its part of the calories as a whole percent and as 0 to 1, for the bar. */
@Serializable
data class MacroShare(
    val grams: Int,
    val percent: Int,
    val share: Double,
)

/**
 * The debug entry: which of iOS's launch arguments fill an empty store. [sample] is the sample person, without whom the others do
 * nothing; what each does is Swift's `MacroDebugSeed`.
 */
@Serializable
data class MacroDebugSeed(
    val sample: Boolean,
    val plan: Boolean,
    val today: Boolean,
    val ownTargets: Boolean,
    val imperial: Boolean,
    val processed: Boolean,
    val emptyYesterday: Boolean,
    val noMeals: Boolean,
)
