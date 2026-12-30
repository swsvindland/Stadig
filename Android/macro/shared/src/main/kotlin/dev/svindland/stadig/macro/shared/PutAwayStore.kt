package dev.svindland.stadig.macro.shared

import android.content.SharedPreferences
import android.util.Log
import androidx.core.content.edit
import dev.svindland.stadig.swift.BridgeJson
import kotlinx.serialization.SerializationException

/**
 * What "Not now" has put away, each until Swift has it come back. It's kept on this phone and not in the store, as on iOS: another of the
 * person's devices still has it up. Swift makes the list and judges it by the moment ([MacroAppModel.putAway]); this only keeps it.
 */
interface PutAwayStore {
    /** Empty when nothing is, and when what was kept can't be read: then it's all up again, which is no more than three days early. */
    fun read(): List<MacroPutAway>

    /** Keeps [hidden], the whole list there is by now. */
    fun keep(hidden: List<MacroPutAway>)

    companion object {
        /** For a store in memory, which leaves nothing for the next launch. */
        val NONE =
            object : PutAwayStore {
                override fun read(): List<MacroPutAway> = emptyList()

                override fun keep(hidden: List<MacroPutAway>) = Unit
            }
    }
}

/** The same as a line of JSON in the app's own [preferences]. */
class PutAwayPreferences(
    private val preferences: SharedPreferences,
) : PutAwayStore {
    override fun read(): List<MacroPutAway> {
        val line = preferences.getString(KEY, null) ?: return emptyList()
        return try {
            BridgeJson.decodeFromString(line)
        } catch (_: SerializationException) {
            // Not with the failure, whose words have what was kept in them.
            Log.w(TAG, "What was put away can't be read")
            emptyList()
        }
    }

    override fun keep(hidden: List<MacroPutAway>) {
        preferences.edit { putString(KEY, BridgeJson.encodeToString(hidden)) }
    }

    private companion object {
        const val KEY = "putAway"
        const val TAG = "PutAwayPreferences"
    }
}
