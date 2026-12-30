package dev.svindland.stadig.macro.catalog

import dev.svindland.stadig.macro.shared.Catalog
import dev.svindland.stadig.macro.shared.CatalogPacks
import dev.svindland.stadig.macro.shared.PackState
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.withContext
import java.io.File

/**
 * The big catalogs of a debug build, which come from the Mac: `Scripts/build.sh android-catalogs` puts the files in [folder]. They're looked
 * for at each opening, so what it put there while the app was open is found the next time the app comes to the front. A release build makes
 * none of these.
 */
class DebugCatalogs(
    private val folder: File,
    private val disk: CoroutineDispatcher = Dispatchers.IO,
) : CatalogPacks {
    private val known = MutableStateFlow(allOf(PackState.NotInThisBuild))
    override val states: StateFlow<Map<Catalog, PackState>> = known.asStateFlow()

    private var pretending = false

    /**
     * `-catalogs <state>`: has both say they're so far, without a file of either: `coming`, `wifi`, `placing`, `noRoom`, `failed` or, of
     * the foods alone, `nextTime`. With another word or none they're what they are.
     */
    fun pretend(state: String?) {
        val pretended =
            Catalog.entries
                .mapNotNull { catalog ->
                    pretended(catalog, state)?.let { catalog to it }
                }.toMap()
        // Back to what's so: the next look says which are there.
        if (pretended.isNotEmpty() || pretending) known.value = pretended.ifEmpty { allOf(PackState.NotInThisBuild) }
        pretending = pretended.isNotEmpty()
    }

    /** There's nobody to ask: the look that follows says what's there. */
    override fun ask(catalog: Catalog) = Unit

    override suspend fun path(catalog: Catalog): String? {
        val file = File(folder, catalog.file)
        val here = withContext(disk) { file.isFile }
        // Asked after the look, which was perhaps under way as the pretending began.
        if (pretending) return null
        known.update { it + (catalog to if (here) PackState.Here else PackState.NotInThisBuild) }
        return if (here) file.path else null
    }

    private fun allOf(state: PackState): Map<Catalog, PackState> = Catalog.entries.associateWith { state }

    private fun pretended(
        catalog: Catalog,
        state: String?,
    ): PackState? {
        val (toFetch, size) = SIZES.getValue(catalog)
        return when (state) {
            "coming" -> PackState.Coming(done = toFetch * 48 / 100, of = toFetch)
            "wifi" -> PackState.WaitingForWifi(toFetch)
            "placing" -> PackState.PuttingInPlace
            "noRoom" -> PackState.NoRoom(size)
            "failed" -> PackState.Failed
            "nextTime" -> if (catalog == Catalog.FOODS) PackState.NextTime else PackState.NotInThisBuild
            else -> null
        }
    }

    private companion object {
        /** What there is to fetch of each and what it takes up then, about as they are. */
        val SIZES =
            mapOf(
                Catalog.FOODS to (249_000_000L to 602_000_000L),
                Catalog.SUPPLEMENTS to (11_000_000L to 43_000_000L),
            )
    }
}
