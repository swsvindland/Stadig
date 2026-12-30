package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.design.Strings
import java.util.Locale

/** What a page says of a catalog that isn't open, and whether "Try again" goes under it. */
data class CatalogWords(
    val sentence: String,
    val tryAgain: Boolean = false,
)

/**
 * What's said of the big catalogs until they're there. The words are Android's own: an iPhone has both from the first launch.
 * `locale` is the one for numbers (`numberLocale()`).
 */
object CatalogText {
    /** Null for one that's there. */
    fun words(
        catalog: Catalog,
        state: PackState,
        strings: Strings,
        locale: Locale,
    ): CatalogWords? {
        fun say(
            foods: Int,
            labels: Int,
            vararg numbers: Any,
        ) = strings.get(if (catalog == Catalog.FOODS) foods else labels, *numbers)

        fun megabytes(bytes: Int) = MacroNumbers.whole(bytes, locale)
        return when (state) {
            PackState.Here -> {
                null
            }

            is PackState.Coming -> {
                CatalogWords(
                    if (state.of > 0) {
                        val of = nearest(state.of)
                        // One short of it until it's whole.
                        val most = if (state.done < state.of) of - 1 else of
                        val done = (state.done / MEGABYTE).toInt().coerceIn(0, most)
                        say(
                            R.string.catalogs_foods_coming,
                            R.string.catalogs_labels_coming,
                            megabytes(done),
                            megabytes(of),
                        )
                    } else {
                        say(R.string.catalogs_foods_begun, R.string.catalogs_labels_begun)
                    },
                )
            }

            is PackState.WaitingForWifi -> {
                CatalogWords(
                    say(R.string.catalogs_foods_wifi, R.string.catalogs_labels_wifi, megabytes(nearest(state.size))),
                )
            }

            PackState.PuttingInPlace -> {
                CatalogWords(say(R.string.catalogs_foods_placing, R.string.catalogs_labels_placing))
            }

            is PackState.NoRoom -> {
                CatalogWords(
                    say(R.string.catalogs_foods_room, R.string.catalogs_labels_room, megabytes(about(state.wanted))),
                    tryAgain = true,
                )
            }

            PackState.Failed -> {
                CatalogWords(say(R.string.catalogs_foods_failed, R.string.catalogs_labels_failed), tryAgain = true)
            }

            // Of the foods only: the labels are opened whichever list they are.
            PackState.NextTime -> {
                CatalogWords(strings.get(R.string.catalogs_foods_next_time))
            }

            PackState.NotInThisBuild -> {
                CatalogWords(say(R.string.catalogs_foods_missing, R.string.catalogs_labels_missing))
            }
        }
    }

    /** Megabytes as Google Play and Android's own settings count them, a million bytes each. What's there at all is one at least. */
    private fun nearest(bytes: Long): Int = ((bytes + MEGABYTE / 2) / MEGABYTE).toInt().coerceAtLeast(1)

    /** The room to make, to the nearest ten from a hundred on: "about 600" of 602. */
    private fun about(bytes: Long): Int = nearest(bytes).let { if (it < 100) it else (it + 5) / 10 * 10 }

    private const val MEGABYTE = 1_000_000L
}
