package dev.svindland.stadig.macro

import android.content.SharedPreferences
import androidx.core.content.edit

/**
 * The tab the app was left on, for its next launch to open on, as on iOS. It's kept in [preferences] of the app's own, and without
 * them it isn't ([NONE]).
 */
class LastTab(
    private val preferences: SharedPreferences?,
) {
    /** Null when none has been kept, or it's one this version doesn't have. */
    fun read(): MacroTab? = MacroTab.named(preferences?.getString(KEY, null))

    fun keep(tab: MacroTab) {
        preferences?.edit { putString(KEY, tab.name) }
    }

    /** For a person who is only now setting up. */
    fun forget() {
        preferences?.edit { remove(KEY) }
    }

    companion object {
        const val KEY = "tab"

        /** For a launch with a store in memory, which leaves nothing for the next. */
        val NONE = LastTab(null)
    }
}
