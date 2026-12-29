package dev.svindland.stadig.health

import android.content.Context
import androidx.core.content.edit
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/**
 * What the person chose about Health Connect: a line of Swift's own, which nothing here reads. It's kept on this phone and is no record, since
 * another phone has a Health Connect of its own.
 */
interface HealthChoiceStore {
    suspend fun read(): String?

    /** Returns once it's on the disk, or can't be: then it holds until the process ends. */
    suspend fun keep(line: String)
}

class PreferencesHealthChoice(
    context: Context,
) : HealthChoiceStore {
    private val context = context.applicationContext

    override suspend fun read(): String? = withContext(Dispatchers.IO) { file().getString(CHOICE, null) }

    override suspend fun keep(line: String) =
        withContext(Dispatchers.IO) {
            if (file().getString(CHOICE, null) == line) return@withContext
            file().edit(commit = true) { putString(CHOICE, line) }
        }

    private fun file() = context.getSharedPreferences(FILE, Context.MODE_PRIVATE)

    private companion object {
        const val FILE = "health_connect"
        const val CHOICE = "choice"
    }
}

/** For a launch that keeps nothing. */
class MemoryHealthChoice(
    private var line: String? = null,
) : HealthChoiceStore {
    override suspend fun read(): String? = line

    override suspend fun keep(line: String) {
        this.line = line
    }
}
