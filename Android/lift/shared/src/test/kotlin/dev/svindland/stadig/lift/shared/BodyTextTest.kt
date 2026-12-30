package dev.svindland.stadig.lift.shared

import java.util.Locale
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

/** The sentences of Body and Proportions, each iOS's own English (BodyView.swift). */
class BodyTextTest {
    private val strings = XmlStrings()
    private val uk = Locale.UK
    private val body = golden<BodyScreen>("body-screen.json")
    private val waist = checkNotNull(body.waist)
    private val proportions = checkNotNull(body.proportions)

    @Test
    fun theLastCheckInIsSaidByHowLongAgoItWas() {
        val patterns = DayPatterns(dayAndMonth = "d MMM", weekday = "EEE d MMM", date = "d MMM yyyy")

        fun said(kind: String) = BodyText.lastCheckIn(LastCheckInView(kind, "2026-12-12"), patterns, strings, uk)
        assertEquals("Last check-in today", said("today"))
        assertEquals("Last check-in Saturday", said("thisWeek"))
        assertEquals("Last check-in 12 Dec", said("earlier"))
    }

    @Test
    fun aSizeHasItsUnitAndOneDecimalAtMost() {
        assertEquals("82.5 cm", BodyText.length(82.5, "cm", strings, uk))
        assertEquals("33 in", BodyText.length(33.04, "inch", strings, uk))
        assertEquals("82,5 cm", BodyText.length(82.5, "cm", strings, Locale.GERMANY))
        assertEquals("180.8 lb", BodyText.weight(180.78, "lb", strings, uk))
        assertEquals("82 kg", BodyText.weight(82.0, "kg", strings, uk))
    }

    /** A change too small to be written is none, with no sign. */
    @Test
    fun aChangeHasItsSign() {
        assertEquals(
            listOf("+1.5", "\u22123.5", "0", "0", "0"),
            listOf(1.5, -3.5, 0.0, 0.04, -0.04).map { BodyText.change(it, strings, uk) },
        )
    }

    @Test
    fun physiqueIsSaidWithHowItHasMoved() {
        val line = checkNotNull(body.physique)
        val since = ScoreChangeView(6, "since", since = "2026-09-01", withYear = false)
        assertEquals(
            "Physique 26 of 100, up 6 since September",
            BodyText.physique(line.copy(change = since), 26, strings, uk),
        )
        assertEquals("Physique 26 of 100", BodyText.physique(line.copy(change = null), 26, strings, uk))
    }

    /** One week is one: iOS says it so too. */
    @Test
    fun theWaistsSentenceSaysWhichWayAndHowFast() {
        val down = waist.copy(change = -3.5, weeks = 12, perWeek = 0.29)
        assertEquals("Down 3.5 cm in 12 weeks,", BodyText.waistMoved(down, "cm", strings, uk))
        assertEquals("about 0.3 a week.", BodyText.waistRate(down, strings, uk))
        val up = down.copy(change = 1.0, weeks = 1)
        assertEquals("Up 1 in in 1 week,", BodyText.waistMoved(up, "inch", strings, uk))
        val level = down.copy(change = 0.0, perWeek = 0.0)
        assertEquals("Level over 12 weeks.", BodyText.waistMoved(level, "cm", strings, uk))
        assertNull(BodyText.waistRate(level, strings, uk))
        assertEquals("From 98 to 95.5 cm", BodyText.waistFromTo(waist, "cm", strings, uk))
    }

    @Test
    fun theRowOnProportionsSaysWhatsInIt() {
        assertEquals("V-taper targets · a side lagging · 3 to work on", BodyText.proportions(proportions, strings))
        val even = proportions.copy(targets = null, lagging = emptyList(), toWorkOn = 0)
        assertEquals("Targets off", BodyText.proportions(even, strings))
        assertEquals(
            "Measure once a block, at the deload check-in",
            BodyText.proportions(even.copy(measured = false), strings),
        )
    }

    @Test
    fun theTapesSheetSaysWhichCheckInItIs() {
        val patterns = DayPatterns(dayAndMonth = "d MMM", weekday = "EEE d MMM", date = "d MMM yyyy")
        val screen = golden<MeasurementScreen>("measurement-screen.json")
        assertEquals("Body · Thu 10 Dec", BodyText.eyebrow(screen, patterns, strings, uk))
        assertEquals("Body · check-in", BodyText.eyebrow(screen.copy(isNew = true), patterns, strings, uk))
    }

    /** Every field Swift has a place for (`MeasurementField`), in the sheet's order. */
    @Test
    fun everySizeHasItsName() {
        val fields =
            "neck shoulders chest waist naturalWaist hips glutes armLeft armRight thighLeft thighRight calfLeft calfRight arm thigh calf"
                .split(" ")
                .map { "${it}Cm" } + listOf("weightKg", "bodyFatPercent")
        assertEquals(
            listOf(
                "Neck",
                "Shoulders",
                "Chest",
                "Waist at the navel",
                "Waist at its narrowest",
                "Hips, at the hip bones",
                "Glutes, at the widest",
                "Left upper arm, flexed",
                "Right upper arm, flexed",
                "Left thigh",
                "Right thigh",
                "Left calf",
                "Right calf",
                "Upper arm",
                "Thigh",
                "Calf",
                "Body weight",
                "Body fat",
            ),
            fields.map { BodyText.size(it, strings) },
        )
    }

    @Test
    fun aSizeIsWrittenTwoWays() {
        assertEquals("1050.5" to "1,050.5", BodyText.typing(1050.5, uk) to BodyText.written(1050.5, uk))
        assertEquals("" to "", BodyText.typing(null, uk) to BodyText.written(null, uk))
        assertEquals(listOf("0.40", "0.50", "0.60"), BodyText.scale(uk))
    }

    /** With a decimal on all of them or on none, as iOS's chart has them. */
    @Test
    fun aScalesNumbersAreWrittenAlike() {
        assertEquals(listOf("85.0", "85.5", "86.0"), BodyText.marks(listOf(85.0, 85.5, 86.0), uk))
        assertEquals(listOf("80", "85", "90"), BodyText.marks(listOf(80.0, 85.0, 90.0), uk))
    }

    @Test
    fun aCheckInSaysWhatWasMeasured() {
        fun said(row: CheckInRowView) = BodyText.checkIn(row, "cm", "kg", strings, uk)
        val row = body.checkIns.first()
        assertEquals("waist 95.5 cm · shoulders 113 cm · 82.5 kg", said(row))
        assertEquals("82.5 kg", said(row.copy(waist = null, shoulders = null)))
        assertEquals("", said(row.copy(waist = null, shoulders = null, weight = null)))
    }

    @Test
    fun proportionsSayWhatEachNumberIsAgainst() {
        val ratio = proportions.ratios.first()
        assertEquals("target 1.50 or more", BodyText.caption(ratio, strings))
        assertEquals("fat loss closes it", BodyText.caption(ratio.copy(caption = "fatLoss", target = null), strings))
        assertEquals("on target", BodyText.caption(ratio.copy(caption = "onTarget", target = null), strings))
        assertEquals("1.18", BodyText.ratio(ratio.value, uk))
        assertEquals(
            listOf("from Health Connect", "entered", "tape estimate, a soft signal"),
            listOf("health", "entered", "tape").map { BodyText.source(BodyFatView(22.5, it), strings) },
        )
        val ffmi = checkNotNull(proportions.ffmi)
        assertEquals("lots of room to build", BodyText.ffmi(ffmi, strings))
        assertEquals("lots of room to build, about ±1", BodyText.ffmi(ffmi.copy(estimated = true), strings))
        assertEquals("\u22122.5 cm since first", BodyText.sinceFirst(-2.5, "cm", strings, uk))
        assertEquals("+1 in since first", BodyText.sinceFirst(1.0, "inch", strings, uk))
    }
}
