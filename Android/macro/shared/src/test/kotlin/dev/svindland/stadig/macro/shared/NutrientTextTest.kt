package dev.svindland.stadig.macro.shared

import java.util.Locale
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

/** What nutrients and food quality say, word for word as iOS has it (NutrientViews.swift, QualityViews.swift). */
class NutrientTextTest {
    private val strings = XmlStrings()
    private val us = Locale.US
    private val norwegian = Locale.forLanguageTag("nb-NO")
    private val short = NutrientFixtures.SHORT
    private val quality = NutrientFixtures.QUALITY

    @Test
    fun anAmountIsWrittenAsThePhoneDoes() {
        fun both(
            value: Double,
            unit: String,
        ) = listOf(us, norwegian).map { NutrientText.quantity(MacroQuantity(value, unit), strings, it) }
        assertEquals(listOf("2,150 mg", "2\u00A0150 mg"), both(2150.0, "mg"))
        assertEquals(listOf("3.2 µg", "3,2 µg"), both(3.2, "µg"))
        assertEquals(listOf("0.45 g", "0,45 g"), both(0.45, "g"))
        assertEquals("≈ 3.2 µg", NutrientText.amount(short.copy(amount = MacroQuantity(3.2, "µg")), strings, us))
    }

    @Test
    fun aRowSaysItsAmountAndItsTarget() {
        assertEquals("≈ 210 mg", NutrientText.amount(short, strings, us))
        assertEquals("/ 420 mg", NutrientText.target(short, strings, us))
        assertEquals("58.5 mg", NutrientText.amount(NutrientFixtures.PAST_LIMIT, strings, us))
        assertEquals("not enough data", NutrientText.amount(NutrientFixtures.UNKNOWN, strings, us))
        assertNull(NutrientText.target(NutrientFixtures.UNKNOWN, strings, us))
    }

    @Test
    fun aRowIsReadAloudWithHowItStands() {
        fun spoken(standing: String) =
            NutrientText.spoken(short.copy(standing = standing, estimated = false), strings, us)
        assertEquals("Magnesium: 210 mg of 420 mg, low", spoken(MacroStandings.LOW))
        assertEquals("Magnesium: 210 mg of 420 mg, over the safe upper limit", spoken(MacroStandings.OVER_LIMIT))
        assertEquals("Magnesium: 210 mg of 420 mg, over", spoken(MacroStandings.OVER))
        assertEquals("Magnesium: 210 mg of 420 mg, fine", spoken(MacroStandings.FINE))
        assertEquals("Magnesium: ≈ 210 mg of 420 mg, low", NutrientText.spoken(short, strings, us))
        assertEquals("Omega-3: not enough data, unknown", NutrientText.spoken(NutrientFixtures.UNKNOWN, strings, us))
    }

    @Test
    fun aRowSaysWhatItRestsOn() {
        assertEquals(
            "Listed for 72% of the calories eaten · Most from Oats and Banana",
            NutrientText.notes(short, strings, us),
        )
        assertEquals(
            "50 mg a day from supplements · Most from Zinc 50",
            NutrientText.notes(NutrientFixtures.PAST_LIMIT, strings, us),
        )
        assertNull(NutrientText.notes(NutrientFixtures.FINE, strings, us))
    }

    /** Only for one that's past a safe limit: not for one that's past a limit to stay under. */
    @Test
    fun theSafeLimitIsNamed() {
        assertEquals(
            "Over the safe upper limit of 40 mg a day",
            NutrientText.pastLimit(NutrientFixtures.PAST_LIMIT, strings, us),
        )
        assertNull(NutrientText.pastLimit(short, strings, us))
    }

    @Test
    fun aPortionsShareOfTheDay() {
        val iron =
            AmountFixtures.CUPS.amount!!
                .nutrients!!
                .rows[0]
        assertEquals("35%", NutrientText.share(iron, strings, us))
        assertEquals("1,234%", NutrientText.share(iron.copy(percent = 1_234), strings, us))
        assertNull(NutrientText.share(iron.copy(percent = null), strings, us), "a nutrient without a target")
    }

    @Test
    fun theCardSaysItsDaysAndHowManyThereAre() {
        val card = NutrientFixtures.READY
        assertEquals("All 27", NutrientText.all(card, strings))
        assertEquals("Vitamins and minerals, all 27 nutrients", NutrientText.allSpoken(card, strings))
        assertEquals(
            "Daily, from the last 7 complete days. Packaged foods often list only what the label " +
                "must, so a nutrient they skip is shown as unknown rather than low.",
            NutrientText.daily(card, strings),
        )
        assertEquals(
            "A day, from the last 7 complete days. The line on each ruler is its target.",
            NutrientText.summary(NutrientFixtures.ALL, strings),
        )
    }

    @Test
    fun aBandSaysWhatPutsANutrientInIt() {
        assertEquals(
            listOf(
                NutrientBandWords("Running short", "Under 70% of target"),
                NutrientBandWords("Over", "Past a limit"),
                NutrientBandWords("On target", null),
                NutrientBandWords("Not enough data", "Too few foods list it"),
            ),
            NutrientFixtures.ALL.bands.map { NutrientText.band(it.status, strings) },
        )
    }

    @Test
    fun foodQualitySaysHowMuchIsUltraProcessed() {
        assertEquals("Last 7 complete days", NutrientText.lastDays(quality.days, strings))
        assertEquals("Last 1 complete day", NutrientText.lastDays(1, strings))
        assertNull(NutrientText.lastDays(0, strings))
        assertEquals("22%", NutrientText.percent(22, strings))
        assertEquals("aim under 20%", NutrientText.aim(quality.aim, strings))
        assertEquals("Whole 50%", NutrientText.group(quality.groups[0], strings))
        assertEquals("Whole 50%, Cooking 3%, Processed 25%, Ultra-processed 22%", NutrientText.groups(quality, strings))
        assertEquals("Most from Protein bar (9%) and Frozen pizza (6%).", NutrientText.mostFrom(quality, strings))
        val one = quality.copy(mostFrom = quality.mostFrom.take(1))
        assertEquals("Most from Protein bar (9%).", NutrientText.mostFrom(one, strings))
        assertNull(NutrientText.mostFrom(NutrientFixtures.QUALITY_UNKNOWN, strings))
    }

    @Test
    fun foodQualitySaysHowMuchIsKnown() {
        assertEquals(
            "How processed it is is known for 81% of the calories logged.",
            NutrientText.known(quality, strings),
        )
        assertNull(NutrientText.known(quality.copy(partly = false), strings))
        assertEquals(
            "Too little of what was logged says how processed it is (41% of the calories). Foods " +
                "from the catalogs and barcodes usually do; quick adds and your own foods don't.",
            NutrientText.known(NutrientFixtures.QUALITY_UNKNOWN, strings),
        )
    }

    @Test
    fun foodQualitySaysWhatWasFermented() {
        assertEquals("3 of 7 days", NutrientText.fermentedDays(quality, strings))
        assertEquals("From Greek yogurt and Kefir.", NutrientText.fermentedFrom(quality, strings))
        assertEquals(
            "In a small Stanford trial, yogurt, kefir, kimchi or sauerkraut every day made gut " +
                "bacteria more varied and lowered markers of inflammation.",
            NutrientText.fermentedFrom(NutrientFixtures.QUALITY_UNKNOWN, strings),
        )
    }
}
