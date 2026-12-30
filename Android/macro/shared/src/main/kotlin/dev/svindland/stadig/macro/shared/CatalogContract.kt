package dev.svindland.stadig.macro.shared

import kotlinx.serialization.Serializable

// Which of the big food lists are on the phone, as Kotlin says it and hears back. The mirror of MacroCore's `CatalogContract.swift`;
// MacroContractTest holds the two to one set of files.

/**
 * Where the packaged foods and the supplements' labels are now. Android can move them from one launch to the next, and brings them a
 * while after the app itself, so this is asked for at each start of the activity and never kept.
 */
@Serializable
data class MacroCatalogsOpen(
    /** The packaged foods' file, `off.db`. Null when it isn't here. The first that's opened is the process's only one. */
    val foods: String?,
    /** The labels', `supplements.db`. */
    val supplements: String?,
    /** The phone's region, "US", which has the foods sold there come first. Empty when the phone says none. */
    val region: String,
)

@Serializable
data class MacroCatalogsOpened(
    /** Whether each is open now. One that was given and isn't is no file that can be read, or foods that wait. */
    val foods: Boolean,
    /**
     * Whether the foods that were given are another list than the one this process has had open. They open when the app is started anew, so
     * there's nothing to fetch again. [foods] is false then.
     */
    val foodsNextTime: Boolean,
    val supplements: Boolean,
    /** Whether anything is another than before the call, so that a page that names foods asks again. */
    val changed: Boolean,
)

/** The two, as an answer names one that isn't here ([MacroBarcodeAnswer.missing]). */
object MacroCatalogNames {
    const val FOODS = "foods"
    const val SUPPLEMENTS = "supplements"
}
