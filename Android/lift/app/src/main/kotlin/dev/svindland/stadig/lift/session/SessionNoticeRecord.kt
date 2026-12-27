package dev.svindland.stadig.lift.session

import android.content.Context
import android.content.SharedPreferences
import android.util.Log
import androidx.core.content.edit
import dev.svindland.stadig.lift.shared.SessionNotice
import dev.svindland.stadig.swift.BridgeJson

/**
 * The running session as its notification last had it, in the app's own preferences: written before the notification is posted and cleared
 * before the call that ends the session, so one that's up always has its record, and a session that's over has none.
 */
class SessionNoticeRecord(
    private val preferences: SharedPreferences,
) {
    /** Null with none, and with one that another version of the app wrote and this one can't read: that's let go of. */
    fun read(): SessionNotice? {
        val text = preferences.getString(KEY, null) ?: return null
        return try {
            BridgeJson.decodeFromString<SessionNotice>(text)
        } catch (e: IllegalArgumentException) {
            // Only what kind of error it is: the message has the text in it, and that's what the person trains.
            Log.w(TAG, "The running session's notice couldn't be read: ${e.javaClass.simpleName}")
            clear()
            null
        }
    }

    /** Not again for the same: most answers about a session change nothing that's said outside the app. */
    fun write(notice: SessionNotice) {
        val text = BridgeJson.encodeToString(notice)
        // commit, not apply: a process killed right after must still find it.
        if (text != preferences.getString(KEY, null)) preferences.edit(commit = true) { putString(KEY, text) }
    }

    /** commit here too: what a killed process left behind would be brought back after a restart, for a session that's over. */
    fun clear() = preferences.edit(commit = true) { remove(KEY) }

    companion object {
        private const val KEY = "notice"
        private const val TAG = "SessionNotice"

        fun of(context: Context) =
            SessionNoticeRecord(context.getSharedPreferences("session_notice", Context.MODE_PRIVATE))
    }
}
