package dev.svindland.stadig.macro.shared

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow

/** The two big catalogs, which come to a phone after the app does. Each is one [file], called the same wherever it's put. */
enum class Catalog(
    val file: String,
) {
    /** The packaged foods. */
    FOODS("off.db"),

    /** The supplements' labels. */
    SUPPLEMENTS("supplements.db"),
}

/** How far a catalog has come to this phone. A size is in bytes. */
sealed interface PackState {
    data object Here : PackState

    /** [of] is 0 until it's known how much there is. */
    data class Coming(
        val done: Long,
        val of: Long,
    ) : PackState

    /** It's too much to fetch over a mobile network without being asked. */
    data class WaitingForWifi(
        val size: Long,
    ) : PackState

    /** It has all been fetched, and isn't a file yet. */
    data object PuttingInPlace : PackState

    /** The phone hasn't the room, which is [wanted]. */
    data class NoRoom(
        val wanted: Long,
    ) : PackState

    data object Failed : PackState

    /** It's there, and opens when the app is started anew: this process has had another list open, whose numbers a page may be showing. */
    data object NextTime : PackState

    /** This build has none and none is coming. */
    data object NotInThisBuild : PackState
}

/** What came of a catalog's file as it was last opened. */
internal enum class CatalogOutcome {
    OPEN,

    /** It's another list of packaged foods than this process has had open, and waits for the next one. */
    NEXT_TIME,

    /** It's no catalog that can be read. */
    UNREADABLE,
}

/** Where the big catalogs come from, one for the process. What opens them is [MacroAppModel.openCatalogs]. */
interface CatalogPacks {
    /** What's known of each: all of [Catalog] are in it. */
    val states: StateFlow<Map<Catalog, PackState>>

    /** Has [catalog] fetched, or looked for once more. What comes of it is in [states]. */
    fun ask(catalog: Catalog)

    /**
     * Where the file of [catalog] is now, for SQLite to open; null while there's none. It's asked at each opening and never kept, since
     * Android can move it, and it's looked for off the main thread.
     */
    suspend fun path(catalog: Catalog): String?
}

/** A build that has neither catalog and fetches none. */
object NoCatalogs : CatalogPacks {
    override val states: StateFlow<Map<Catalog, PackState>> =
        MutableStateFlow(Catalog.entries.associateWith { PackState.NotInThisBuild })

    override fun ask(catalog: Catalog) = Unit

    override suspend fun path(catalog: Catalog): String? = null
}
