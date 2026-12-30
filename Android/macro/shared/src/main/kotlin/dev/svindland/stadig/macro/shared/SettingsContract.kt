package dev.svindland.stadig.macro.shared

import kotlinx.serialization.Serializable

// The Settings page and its food data, as MacroCore has them in SettingsContract.swift: held to it as MacroContract.kt is to MacroContract.swift.

/** What's set on the Settings page, and what each can be set to. */
@Serializable
data class MacroSettingsScreen(
    /** Whether carbs and fat are shown beside calories and protein. */
    val allMacros: Boolean,
    /** The id of one of [latelyChoices]. */
    val lately: String,
    val latelyChoices: List<MacroChoice>,
    /** The first and the last hour the Log tab offers, 0 to 23, each null while it's automatic. Log reads them the right way round. */
    val firstHour: Int?,
    val lastHour: Int?,
    /** The hours automatic comes to now, whether or not it's what's set. */
    val automaticFirst: Int,
    val automaticLast: Int,
    /** As of this answer: a change moves the revision, and every page is asked for again. */
    val status: MacroAppStatus,
)

/** One setting as it should be. Only what goes with its [name] is there; for an hour, nothing is automatic. */
@Serializable
data class MacroSettingChange(
    /** One of [MacroSettingNames]. */
    val name: String,
    /** For carbs and fat. */
    val on: Boolean?,
    /** For Lately, the id of one of [MacroSettingsScreen.latelyChoices]. */
    val choice: String?,
    /** For the first and the last hour, 0 to 23. */
    val hour: Int?,
)

/** The settings a [MacroSettingChange] can be of. */
object MacroSettingNames {
    const val ALL_MACROS = "allMacros"
    const val LATELY = "lately"
    const val FIRST_HOUR = "firstHour"
    const val LAST_HOUR = "lastHour"
}

/** Where the foods to search come from, and what their licences ask to be shown. */
@Serializable
data class MacroFoodData(
    /** Each food list that's open. None means it couldn't be opened, or that there isn't one. */
    val sources: List<MacroFoodSource>,
    /** Whether packaged foods are among them. */
    val packagedFoods: Boolean,
    /** The database of supplements' labels, when it's here. */
    val labels: MacroLabelSource?,
)

/** A food list, in its own words. */
@Serializable
data class MacroFoodSource(
    val name: String,
    /** How many foods it has. */
    val foods: Int,
    val license: String,
    /** Its whole notice. */
    val attribution: String,
    /** The addresses in the notice, to open. */
    val links: List<MacroLink>,
)

/** The label database, in its own words, as a food list is. */
@Serializable
data class MacroLabelSource(
    val name: String,
    /** How many labels it has. */
    val labels: Int,
    val license: String,
    val attribution: String,
    val links: List<MacroLink>,
)

@Serializable
data class MacroLink(
    val title: String,
    val url: String,
)
