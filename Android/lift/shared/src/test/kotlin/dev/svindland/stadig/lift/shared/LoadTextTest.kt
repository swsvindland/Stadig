package dev.svindland.stadig.lift.shared

import java.util.Locale
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotSame
import kotlin.test.assertNull
import kotlin.test.assertSame

/**
 * A load as the person reads it, from the kind, amount and unit Swift sends: the number as the locale writes it,
 * rounded as iOS rounds, and iOS's words around it (Format.load on the phone, WatchFormat.loadParts on the watch).
 */
class LoadTextTest {
    private val english = XmlStrings()

    @Test
    fun numbersHaveAtMostTwoDecimals() {
        assertEquals("82.5", formatLoadNumber(82.5, Locale.US))
        assertEquals("220.46", formatLoadNumber(220.46226, Locale.US))
        assertEquals("20", formatLoadNumber(20.0, Locale.US))
    }

    @Test
    fun aTieRoundsToEvenAsIOSDoes() {
        // 0.125 is exact in binary, so this is a true tie: ICU, iOS's formatter, rounds it to the even digit.
        assertEquals("0.12", formatLoadNumber(0.125, Locale.US))
    }

    @Test
    fun theLocaleWritesTheNumber() {
        assertEquals("82,5", formatLoadNumber(82.5, Locale.GERMANY))
        assertEquals("82,5 kg", LoadView(LoadKind.External, 82.5, WeightUnit.Kg).line(Locale.GERMANY, english))
    }

    /** What a field to type over begins with: Swift reads a load's one mark as its decimal's. */
    @Test
    fun aLoadToTypeOverHasOnlyItsDecimalMark() {
        assertEquals("1,250.5", formatLoadNumber(1250.5, Locale.US))
        assertEquals("1250.5", loadToTypeOver(1250.5, Locale.US))
        assertEquals("1250,5", loadToTypeOver(1250.5, Locale.GERMANY))
        assertEquals("82.5", loadToTypeOver(82.5, Locale.US))
    }

    @Test
    fun eachKindPicksItsWords() {
        assertEquals(R.string.load_external, LoadKind.External.textRes())
        assertEquals(R.string.load_each, LoadKind.PerHand.textRes())
        assertEquals(R.string.load_added, LoadKind.Added.textRes())
        assertEquals(R.string.load_assist, LoadKind.Assisted.textRes())
        assertEquals(R.string.bodyweight, LoadKind.Bodyweight.textRes())
        assertEquals(R.string.pick_weight, LoadKind.Pick.textRes())
        assertNull(LoadKind.None.textRes())
    }

    @Test
    fun thePhoneReadsALoadAsIOSDoes() {
        assertEquals("82.5 kg", load(LoadKind.External, 82.5).line(Locale.US, english))
        assertEquals("12 kg each", load(LoadKind.PerHand, 12.0).line(Locale.US, english))
        assertEquals("+10 kg", load(LoadKind.Added, 10.0).line(Locale.US, english))
        assertEquals("20 kg assist", load(LoadKind.Assisted, 20.0).line(Locale.US, english))
        assertEquals("Bodyweight", load(LoadKind.Bodyweight).line(Locale.US, english))
        assertEquals("Pick a weight", load(LoadKind.Pick).line(Locale.US, english))
        assertEquals("220.46 lb", LoadView(LoadKind.External, 220.46226, WeightUnit.Lb).line(Locale.US, english))
        // An exercise that takes no load: the set shows its reps alone, as iOS's scoreboard does.
        assertNull(load(LoadKind.None).line(Locale.US, english))
    }

    @Test
    fun thePhonesFigureSplitsTheNumberFromItsWords() {
        // iOS's scoreboard: Format.load split at its first space.
        assertEquals(LoadParts("82.5", "kg"), load(LoadKind.External, 82.5).figure(Locale.US, english))
        assertEquals(LoadParts("12", "kg each"), load(LoadKind.PerHand, 12.0).figure(Locale.US, english))
        assertEquals(LoadParts("+10", "kg"), load(LoadKind.Added, 10.0).figure(Locale.US, english))
        assertEquals(LoadParts("20", "kg assist"), load(LoadKind.Assisted, 20.0).figure(Locale.US, english))
        // Words alone, or nothing: the reps take the figure.
        assertNull(load(LoadKind.Bodyweight).figure(Locale.US, english))
        assertNull(load(LoadKind.Pick).figure(Locale.US, english))
        assertNull(load(LoadKind.None).figure(Locale.US, english))
    }

    @Test
    fun theWatchReadsALoadAsTheWatchAppDoes() {
        // WatchFormat.loadParts' own examples.
        assertEquals(LoadParts("70", "kg"), load(LoadKind.External, 70.0).watchParts(Locale.US, english))
        assertEquals(LoadParts("20", "kg each"), load(LoadKind.PerHand, 20.0).watchParts(Locale.US, english))
        assertEquals(LoadParts("+10", "kg added"), load(LoadKind.Added, 10.0).watchParts(Locale.US, english))
        assertEquals(LoadParts("20", "kg assist"), load(LoadKind.Assisted, 20.0).watchParts(Locale.US, english))
        assertEquals(LoadParts("BW", "bodyweight"), load(LoadKind.Bodyweight).watchParts(Locale.US, english))
        assertEquals(LoadParts("–", "pick a weight"), load(LoadKind.Pick).watchParts(Locale.US, english))
        // An exercise that takes no load: the face shows the reps alone, as the Watch app's set face does.
        assertNull(load(LoadKind.None).watchParts(Locale.US, english))
    }

    private fun load(
        kind: LoadKind,
        amount: Double? = null,
    ) = LoadView(kind, amount, WeightUnit.Kg)

    @Test
    fun aFormatIsMadeOncePerLocale() {
        // A NumberFormat is costly to make: the same locale and digits on one thread gets the same one back.
        assertSame(numberFormat(Locale.US, 2), numberFormat(Locale.US, 2))
        assertNotSame(numberFormat(Locale.US, 2), numberFormat(Locale.US, 1))
        assertNotSame(numberFormat(Locale.US, 2), numberFormat(Locale.GERMANY, 2))
    }

    @Test
    fun anEstimateTakesOneDecimalAndAShareNone() {
        assertEquals("98.4", formatNumber(98.44, 1, Locale.US))
        assertEquals("73%", formatPercent(0.73, Locale.US))
    }
}
