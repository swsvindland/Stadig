package dev.svindland.stadig.macro.shared

import kotlinx.serialization.Serializable

// The targets sheet, as MacroCore has it in TargetsContract.swift: held to it as MacroContract.kt is to MacroContract.swift. The numbers are
// kept in step by Swift, so the draft goes with every request and comes back changed. Kotlin only shows it.

/** Calories, and protein, carbs and fat in grams. */
@Serializable
data class MacroTargetNumbers(
    val kcal: Double,
    val protein: Double,
    val carbs: Double,
    val fat: Double,
)

/** The same, whole, as they're shown. */
@Serializable
data class MacroWholeTargets(
    val kcal: Int,
    val protein: Int,
    val carbs: Int,
    val fat: Int,
)

/** The numbers on the sheet, and what's typed in the field someone is in. */
@Serializable
data class MacroTargetsDraft(
    val numbers: MacroTargetNumbers,
    /** The numbers as they were when the calories began to change, which Swift moves the grams from. */
    val base: MacroTargetNumbers?,
    /** The field being typed in, one of [MacroTargetFields]; null when none is. */
    val field: String?,
    /** What's in that field, as it's typed. The others show the numbers. */
    val text: String?,
)

/** The sheet's fields. */
object MacroTargetFields {
    const val KCAL = "kcal"
    const val PROTEIN = "protein"
    const val CARBS = "carbs"
    const val FAT = "fat"
}

/** One change to the draft. */
@Serializable
data class MacroTargetsEdit(
    /** One of [MacroTargetsEdits]. */
    val kind: String,
    /** The field it's in; null for [MacroTargetsEdits.LEAVE] and [MacroTargetsEdits.REFERENCE], which are for them all. */
    val field: String?,
    /** What the field has now, for [MacroTargetsEdits.TYPE]. */
    val text: String?,
    /** 1 for + and -1 for −, for [MacroTargetsEdits.NUDGE]; otherwise 0. */
    val direction: Int,
)

/** What a [MacroTargetsEdit] is. */
object MacroTargetsEdits {
    /** Someone is in the field: its number is there to type over. */
    const val ENTER = "enter"
    const val TYPE = "type"

    /** Nobody is in a field any more. */
    const val LEAVE = "leave"

    /** − or +, which takes whoever is in a field out of it. */
    const val NUDGE = "nudge"

    /** Start from the numbers beside it. */
    const val REFERENCE = "reference"
}

/** The sheet as it opens, without a [draft], or after [edit]. */
@Serializable
data class MacroTargetsRequest(
    /** Setup's answers, for the sheet at the end of it; null for Plan's. */
    val setup: MacroOnboardingAnswers?,
    val draft: MacroTargetsDraft?,
    val edit: MacroTargetsEdit?,
)

@Serializable
data class MacroTargetsField(
    /** One of [MacroTargetFields]. */
    val id: String,
    val amount: Int,
    /** Its share of the calories the grams add up to, 0 to 1, and in whole percent; null for the calories. */
    val share: Double?,
    val percent: Int?,
)

@Serializable
data class MacroTargetsScreen(
    val draft: MacroTargetsDraft,
    /** The calories, protein, carbs and fat, in that order. */
    val fields: List<MacroTargetsField>,
    /** Why these can't be saved, in a line; null when they can. */
    val problem: String?,
    /** The numbers beside them, and where those are from, one of [MacroTargetSources]. */
    val reference: MacroWholeTargets,
    val source: String,
    /** How many whole calories over the reference these are, under it below 0. At 0 they're the same, whatever the grams. */
    val gap: Int,
    /** Whether anything differs from the reference, the grams too. */
    val canStartFrom: Boolean,
    val canSave: Boolean,
    /** Whether the person's own targets are on, to go back from. */
    val canGoBack: Boolean,
)

/** Where the numbers beside the person's own are from. */
object MacroTargetSources {
    const val PLAN = "plan"

    /** The assessment's maintenance so far. */
    const val MAINTENANCE = "maintenance"

    /** Setup's first guess. */
    const val STARTING_POINT = "startingPoint"
}

/** The person's own targets from today, or without [numbers], back to the plan's. */
@Serializable
data class MacroTargetsSave(
    val action: String,
    val numbers: MacroTargetNumbers?,
)

/** Setup's answers, with the person's own targets if they set any at the end of it. */
@Serializable
data class MacroOnboardingFinish(
    val answers: MacroOnboardingAnswers,
    val own: MacroTargetNumbers?,
)
