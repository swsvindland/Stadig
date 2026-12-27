package dev.svindland.stadig.lift.shared

import kotlinx.serialization.Serializable

// Settings, and the two of its pages that edit the profile, as Swift has them: the mirror of LiftCore's
// SettingsContract.swift, field for field, decoded strictly with BridgeJson. The settings-*.json, setting-request.json and
// profile-edit-*.json files in Android/bridge/Contract hold the two to one shape (ContractTests in Swift, ContractTest
// here); to change it, change Swift's types first, then these to match.
//
// Labels and sentences that are rules cross as text; the captions made of the facts are this app's.

@Serializable
data class SettingsScreen(
    /** Null before setup: there is no "About you" then. */
    val profile: ProfileFactsView?,
    val gym: GymFactsView,
    val conditioning: Boolean,
    val mobility: Boolean,
    /** Changed by Plan's own answer ([PlanAnswer], "prioritise"), which its menu sends too. */
    val autoPrioritise: Boolean,
    val supersets: Boolean,
    val setStyles: Boolean,
    /** The id of one of [benchmarks]. */
    val benchmark: String,
    val benchmarks: List<ChoiceOption>,
    /** The id of one of [phases]; null is "Not set". */
    val phase: String?,
    val phases: List<ChoiceOption>,
    /** The label of Stadig Macro's phase for as long as its plan counts: the phase isn't asked for then. */
    val macroPhase: String?,
    /** The ids of the areas picked, in the areas' own order. */
    val focus: List<String>,
    val focusAreas: List<ChoiceOption>,
    val focusLimit: Int,
    /** No room for another: the ones that aren't picked can't be. */
    val focusFull: Boolean,
    /** The targets the program works toward: the ones picked, or those of the person's standards. */
    val proportions: String,
    /** [ChoiceOption.detail] is what the footer says of the ones in use. */
    val proportionTargets: List<ChoiceOption>,
)

/** What the rows of "About you" say is set. */
@Serializable
data class ProfileFactsView(
    /** Labels, in the cards' order. */
    val goals: List<String>,
    val daysPerWeek: Int,
    val minutes: Int,
    val outside: List<OutsideFactsView>,
)

@Serializable
data class OutsideFactsView(
    /** Its label: "BJJ". */
    val activity: String,
    /** 1 is Monday. */
    val weekdays: List<Int>,
)

@Serializable
data class GymFactsView(
    val name: String,
    /** How many kinds of equipment it has. */
    val equipment: Int,
    /** What its plates are in: "kg" or "lb". */
    val unit: String,
)

/** One setting as it should be, so that the same one twice changes nothing the second time. */
@Serializable
data class SettingRequest(
    /** "conditioning", "mobility", "supersets", "setStyles", "benchmark", "phase", "proportions" or "focus". */
    val name: String,
    /** A toggle's, and whether the area [choice] is one to bring up. */
    val on: Boolean?,
    /** What's picked, by its id. Null for a phase is "Not set". */
    val choice: String?,
)

/** What the two pages edit of the profile, held here and sent back. */
@Serializable
data class ProfileDraft(
    /** Ids, in the order picked. */
    val goals: List<String>,
    val daysPerWeek: Int,
    val minutesPerSession: Int,
    /** 1 is Monday. */
    val preferredDays: List<Int>,
    val experience: String,
    val recurring: List<RecurringAnswer>,
    val sex: String,
    val birthYear: Int?,
    /** As it's stored, so one nobody typed in is never rounded to what its field shows. */
    val heightCm: Double?,
    /** "kg" or "lb", and "cm" or "inch". */
    val weightUnit: String,
    val lengthUnit: String,
)

/**
 * What the person typed in a field, which is part of the page's copy: what the last answer has of it goes back, with what was typed
 * since, and Swift reads it again each time. So a height nobody has in centimetres is one once the unit is inches.
 */
@Serializable
data class ProfileTyping(
    val birthYear: String?,
    val height: String?,
    /** The unit [height] was typed in, which the page's may not be any more. The page's, when there's none. */
    val heightUnit: String?,
)

/** One of the pages opened, changed or saved. */
@Serializable
data class ProfileEditRequest(
    /** What the page changed is put onto the profile as it is by now, field by field. With nothing changed nothing is written. */
    val save: Boolean,
    /** The two halves of the page's copy, from the last answer. Neither to open one on the profile as it is. */
    val original: ProfileDraft?,
    val draft: ProfileDraft?,
    val typing: ProfileTyping,
)

@Serializable
data class ProfileEditScreen(
    /** What the page started from, and what's on it. Both are the profile as it is while nothing on the page has been changed. */
    val original: ProfileDraft,
    val draft: ProfileDraft,
    /** What was typed, as it was. Null again where the page has moved on from it: the profile did, or the height is shown in another unit. */
    val typing: ProfileTyping,
    /** The fields whose typing can't be, "birthYear" and "height". The draft has what the page started from there. */
    val refused: List<String>,
    /** In the cards' order. */
    val goals: List<ChoiceOption>,
    val dayOptions: List<Int>,
    val minuteOptions: List<Int>,
    /** What the longest session means for the ones that are planned. */
    val sessionLength: String,
    val experience: List<ChoiceOption>,
    val sexes: List<ChoiceOption>,
    /** The years and the heights there can be, the heights in the unit shown. */
    val birthYears: Bounds,
    val heights: Bounds,
    /** In the unit shown, to one decimal. */
    val shownHeight: Double?,
    /** Which that is, "cm" or "inch". The draft can have the other already, with this the answer until Swift has read it. */
    val shownUnit: String,
    val activities: ActivityChoices,
    /** The status after a save, also one that had nothing to write. */
    val done: AppStatus?,
)

/** What an activity outside the gym can be, for its sheet. */
@Serializable
data class ActivityChoices(
    val activities: List<ChoiceOption>,
    val timesOfDay: List<ChoiceOption>,
    /** What "Add an activity" starts from, under an id of its own. */
    val newActivity: RecurringAnswer,
    val minutes: Bounds,
    val intensity: Bounds,
)
