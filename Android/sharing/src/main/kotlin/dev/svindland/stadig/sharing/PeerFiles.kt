package dev.svindland.stadig.sharing

import kotlinx.coroutines.flow.Flow

/** What asking the other app for its files came to. */
sealed interface PeerReading {
    /** It isn't installed, or it has another signing key. */
    data object NotThere : PeerReading

    /** It refused, or it crashed: what's held from it stands. */
    data object Failed : PeerReading

    /** Each file it has, by its path. One it lacks isn't here. */
    class Files(
        val byPath: Map<String, ByteArray>,
    ) : PeerReading
}

/** The other Stadig app on this phone, as its files. */
interface PeerFiles {
    fun isThere(): Boolean

    /**
     * Its files as they are now. It may never answer: [SharedLink] gives a reading up, and lets one wait at a time. Cancelled, it sends the
     * other app no further call after the one it's in.
     */
    suspend fun read(): PeerReading

    /** One for each time it says something changed, while collected; it ends at once where the app isn't there to say it. */
    fun changes(): Flow<Unit>
}
