package dev.svindland.stadig.lift.shared

import java.io.File
import java.util.Locale
import javax.xml.parsers.DocumentBuilderFactory
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

/**
 * A load as the person reads it, from the kind, amount and unit Swift sends: the number as the locale writes it,
 * rounded as iOS rounds, and iOS's words around it (Format.load on the phone, WatchFormat.loadParts on the watch).
 */
class LoadTextTest {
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
        assertEquals("82,5 kg", LoadView(LoadKind.External, 82.5, WeightUnit.Kg).line(Locale.GERMANY, English))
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
        assertEquals("82.5 kg", load(LoadKind.External, 82.5).line(Locale.US, English))
        assertEquals("12 kg each", load(LoadKind.PerHand, 12.0).line(Locale.US, English))
        assertEquals("+10 kg", load(LoadKind.Added, 10.0).line(Locale.US, English))
        assertEquals("20 kg assist", load(LoadKind.Assisted, 20.0).line(Locale.US, English))
        assertEquals("Bodyweight", load(LoadKind.Bodyweight).line(Locale.US, English))
        assertEquals("Pick a weight", load(LoadKind.Pick).line(Locale.US, English))
        assertEquals("220.46 lb", LoadView(LoadKind.External, 220.46226, WeightUnit.Lb).line(Locale.US, English))
        // An unloaded exercise says nothing on the phone, whatever its number (P14).
        assertNull(load(LoadKind.None, 40.0).line(Locale.US, English))
    }

    @Test
    fun thePhonesFigureSplitsTheNumberFromItsWords() {
        // iOS's scoreboard: Format.load split at its first space.
        assertEquals(LoadParts("82.5", "kg"), load(LoadKind.External, 82.5).figure(Locale.US, English))
        assertEquals(LoadParts("12", "kg each"), load(LoadKind.PerHand, 12.0).figure(Locale.US, English))
        assertEquals(LoadParts("+10", "kg"), load(LoadKind.Added, 10.0).figure(Locale.US, English))
        assertEquals(LoadParts("20", "kg assist"), load(LoadKind.Assisted, 20.0).figure(Locale.US, English))
        // Words alone, or nothing: the reps take the figure.
        assertNull(load(LoadKind.Bodyweight).figure(Locale.US, English))
        assertNull(load(LoadKind.Pick).figure(Locale.US, English))
        assertNull(load(LoadKind.None, 40.0).figure(Locale.US, English))
    }

    @Test
    fun theWatchReadsALoadAsTheWatchAppDoes() {
        // WatchFormat.loadParts' own examples.
        assertEquals(LoadParts("70", "kg"), load(LoadKind.External, 70.0).watchParts(Locale.US, English))
        assertEquals(LoadParts("20", "kg each"), load(LoadKind.PerHand, 20.0).watchParts(Locale.US, English))
        assertEquals(LoadParts("+10", "kg added"), load(LoadKind.Added, 10.0).watchParts(Locale.US, English))
        assertEquals(LoadParts("20", "kg assist"), load(LoadKind.Assisted, 20.0).watchParts(Locale.US, English))
        assertEquals(LoadParts("BW", "bodyweight"), load(LoadKind.Bodyweight).watchParts(Locale.US, English))
        assertEquals(LoadParts("–", "pick a weight"), load(LoadKind.Pick).watchParts(Locale.US, English))
        // An unloaded exercise's number still shows on the watch, with its unit (P14).
        assertEquals(LoadParts("40", "kg"), load(LoadKind.None, 40.0).watchParts(Locale.US, English))
    }

    @Test
    fun aKindWithoutItsNumberReadsAsAWeightToPick() {
        // Swift never sends one (ContractTests.everyReadingMapsToAKind); LoadReading reads a missing weight this way.
        val external = load(LoadKind.External)
        assertEquals("Pick a weight", external.line(Locale.US, English))
        assertNull(external.figure(Locale.US, English))
        assertEquals(LoadParts("–", "pick a weight"), external.watchParts(Locale.US, English))
        assertEquals("Pick a weight", load(LoadKind.None).line(Locale.US, English))
    }

    private fun load(
        kind: LoadKind,
        amount: Double? = null,
    ) = LoadView(kind, amount, WeightUnit.Kg)

    /**
     * This module's own English strings, read from its strings.xml, so the tests check the words a person sees. A
     * unit test runs in the module's folder.
     */
    private object English : Strings {
        private val templates: Map<Int, String> by lazy {
            val document =
                DocumentBuilderFactory
                    .newInstance()
                    .newDocumentBuilder()
                    .parse(File("src/main/res/values/strings.xml"))
            val strings = document.getElementsByTagName("string")
            val byName =
                (0 until strings.length).associate { index ->
                    val node = strings.item(index)
                    node.attributes.getNamedItem("name").nodeValue to node.textContent.replace("\\'", "'")
                }
            R.string::class.java.fields
                .filter { it.name in byName }
                .associate { it.getInt(null) to byName.getValue(it.name) }
        }

        override fun get(
            id: Int,
            vararg args: Any,
        ): String = String.format(Locale.US, templates.getValue(id), *args)
    }
}
