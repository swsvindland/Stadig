package dev.svindland.stadig.macro.shared

import java.util.Locale
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse

class CatalogTextTest {
    private fun words(
        state: PackState,
        catalog: Catalog = Catalog.FOODS,
        locale: Locale = Locale.US,
    ) = CatalogText.words(catalog, state, XmlStrings(locale), locale)

    private fun both(state: PackState) = Catalog.entries.map { checkNotNull(words(state, it)) }

    @Test
    fun eachStateHasItsWords() {
        val coming = " are on their way from Google Play: 120 of 249 MB. Everything else works."
        assertEquals(
            listOf(CatalogWords("Packaged foods$coming"), CatalogWords("Supplement labels$coming")),
            both(PackState.Coming(done = 120_000_000, of = 249_067_864)),
        )
        val begun = " are on their way from Google Play. Everything else works."
        assertEquals(
            listOf(CatalogWords("Packaged foods$begun"), CatalogWords("Supplement labels$begun")),
            both(PackState.Coming(done = 0, of = 0)),
        )
        assertEquals(
            listOf(
                CatalogWords("Packaged foods (249 MB) are waiting for Wi-Fi."),
                CatalogWords("Supplement labels (249 MB) are waiting for Wi-Fi."),
            ),
            both(PackState.WaitingForWifi(249_067_864)),
        )
        assertEquals(
            listOf(
                CatalogWords("Putting the packaged foods in place…"),
                CatalogWords("Putting the supplement labels in place…"),
            ),
            both(PackState.PuttingInPlace),
        )
        assertEquals(
            listOf(
                CatalogWords("There isn't room for the packaged foods. They need about 600 MB.", tryAgain = true),
                CatalogWords("There isn't room for the supplement labels. They need about 600 MB.", tryAgain = true),
            ),
            both(PackState.NoRoom(601_759_744)),
        )
        assertEquals(
            listOf(
                CatalogWords("The packaged foods didn't arrive.", tryAgain = true),
                CatalogWords("The supplement labels didn't arrive.", tryAgain = true),
            ),
            both(PackState.Failed),
        )
        assertEquals(
            CatalogWords("The new packaged foods are there the next time Stadig Macro is opened."),
            words(PackState.NextTime),
        )
        assertEquals(listOf(null, null), Catalog.entries.map { words(PackState.Here, it) })
    }

    /** Nothing is on its way to such a build, and there's nothing to try. */
    @Test
    fun aBuildWithoutThemPromisesNothing() {
        assertEquals(
            listOf(
                CatalogWords("Packaged foods aren't in this version."),
                CatalogWords("Supplement labels aren't in this version."),
            ),
            both(PackState.NotInThisBuild),
        )
    }

    @Test
    fun theMegabytesAreRounded() {
        fun coming(
            done: Long,
            of: Long,
        ) = checkNotNull(words(PackState.Coming(done, of))).sentence.substringAfter(": ").substringBefore(".")
        assertEquals("0 of 249 MB", coming(done = 0, of = 249_067_864))
        assertEquals("248 of 249 MB", coming(done = 248_999_999, of = 249_067_864))
        assertEquals("248 of 249 MB", coming(done = 249_067_863, of = 249_067_864), "It isn't whole")
        assertEquals("249 of 249 MB", coming(done = 249_067_864, of = 249_067_864))
        assertEquals("249 of 249 MB", coming(done = 260_000_000, of = 249_067_864), "More came than was said")
        assertEquals("0 of 1 MB", coming(done = 400_000, of = 400_001))

        fun room(wanted: Long) = checkNotNull(words(PackState.NoRoom(wanted))).sentence.substringAfter("about ")
        assertEquals(
            listOf("43 MB.", "99 MB.", "100 MB.", "610 MB."),
            listOf(43_081_728L, 99_000_000L, 99_600_000L, 606_000_000L).map(::room),
        )
    }

    @Test
    fun theNumbersAreInThePhonesLocale() {
        val german = checkNotNull(words(PackState.NoRoom(1_204_000_000), locale = Locale.GERMANY)).sentence
        assertEquals("There isn't room for the packaged foods. They need about 1.200 MB.", german)
        val norwegian =
            checkNotNull(
                words(PackState.WaitingForWifi(1_204_000_000), locale = Locale.forLanguageTag("nb-NO")),
            ).sentence
        assertFalse("1204" in norwegian || "1,204" in norwegian, norwegian)
    }
}
