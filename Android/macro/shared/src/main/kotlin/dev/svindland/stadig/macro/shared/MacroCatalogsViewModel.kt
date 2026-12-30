package dev.svindland.stadig.macro.shared

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.stateIn

/** What there is to say of the big catalogs on a page that names foods or supplements, in [CatalogText]'s words, and its "Try again". */
class MacroCatalogsViewModel(
    private val model: MacroAppModel,
) : ViewModel() {
    /**
     * The catalogs that aren't open, and how far each has come. One that's being opened isn't among them, and none is before they were first
     * looked for: neither is anything a person can do something about, and both are over in a moment.
     */
    val said: StateFlow<Map<Catalog, PackState>> =
        combine(model.packs.states, model.catalogFiles) { states, files ->
            if (files == null) emptyMap() else notOpen(states, files)
        }.stateIn(viewModelScope, SharingStarted.Eagerly, emptyMap())

    /** Once more for one that didn't come, hadn't the room or wouldn't open. */
    fun tryAgain(catalog: Catalog) = model.tryCatalogAgain(catalog)

    private fun notOpen(
        states: Map<Catalog, PackState>,
        files: Map<Catalog, CatalogOutcome>,
    ): Map<Catalog, PackState> =
        states.entries
            .mapNotNull { (catalog, state) ->
                val file = files[catalog]
                when {
                    file == CatalogOutcome.OPEN -> null

                    state != PackState.Here -> catalog to state

                    file == CatalogOutcome.NEXT_TIME -> catalog to PackState.NextTime

                    // All of it came, and it's no catalog: a person is as far as if it hadn't.
                    file == CatalogOutcome.UNREADABLE -> catalog to PackState.Failed

                    else -> null
                }
            }.toMap()
}
