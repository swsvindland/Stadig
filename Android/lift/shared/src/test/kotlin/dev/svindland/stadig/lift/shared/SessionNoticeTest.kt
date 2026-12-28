package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.swift.BridgeJson
import java.util.Locale
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

/** The running session's notification, held to the words of iOS's Live Activity for the same facts (SessionToolsTests.swift). */
class SessionNoticeTest {
    private val strings = XmlStrings()

    private fun words(
        notice: SessionNotice,
        now: Long = NOW,
        locale: Locale = Locale.US,
    ) = SessionNoticeText.words(notice, now, strings, locale)

    private fun sixty(reps: Int = 8) =
        SetLineView(
            LineKind.Load,
            seconds = null,
            reps = reps,
            load = LoadView(LoadKind.External, 60.0, WeightUnit.Kg),
            parts = emptyList(),
            plus = false,
        )

    private fun glance(
        warmup: Boolean = false,
        fast: Boolean = false,
        number: Int = 2,
        count: Int = 3,
        style: SetStyle? = null,
        target: SetLineView = sixty(),
    ) = LiveFixtures.glance().copy(
        position = SetPositionView(warmup = warmup, fast = fast, number = number, count = count),
        style = style,
        target = target,
    )

    private fun piece(
        words: String?,
        short: String? = null,
        mobilityTest: Boolean = false,
    ) = LiveFixtures.glance("Stair Climber").copy(
        position = null,
        target = null,
        words = words,
        short = short,
        mobilityTest = mobilityTest,
    )

    private fun notice(
        glance: SessionGlanceView = glance(),
        restEndsAt: Long? = null,
        message: String? = null,
        progress: Double = 0.45,
    ) = SessionNotice("session-1", "Upper A", progress, glance, restEndsAt, message)

    @Test
    fun restingSaysTheExerciseAndTheNextSet() {
        val said = words(notice(restEndsAt = NOW + 90_000))
        assertEquals("Rest · Barbell Bench Press", said.title)
        assertEquals("Next · Set 2 of 3 · 60 kg × 8", said.text)
        assertEquals(NOW + 90_000, said.countDownTo)
        assertNull(said.chip, "The countdown is what the status bar has")
        assertEquals("Rest", said.publicTitle)
    }

    @Test
    fun onlyARestThatsStillToEndHasAnAlarm() {
        val resting = notice(restEndsAt = NOW + 1)
        assertEquals(RestAlarmRequest("session-1", NOW + 1, "Barbell Bench Press"), resting.restToCome(NOW))
        assertNull(resting.restToCome(NOW + 1), "It has ended")
        assertNull(notice().restToCome(NOW), "There's none")
    }

    @Test
    fun betweenRestsTheExerciseIsTheTitle() {
        val said = words(notice())
        assertEquals("Barbell Bench Press", said.title)
        assertEquals("Up now · Set 2 of 3 · 60 kg × 8", said.text)
        assertNull(said.countDownTo)
        assertEquals("2 of 3", said.chip)
        assertEquals("Session running", said.publicTitle)
    }

    @Test
    fun aWarmUpAndAFastSetSayWhatTheyAre() {
        val warmup = words(notice(glance(warmup = true, number = 1, count = 2)))
        assertEquals("Up now · Warm-up · 60 kg × 8", warmup.text)
        assertEquals("Warm-up", warmup.chip)
        val fast = words(notice(glance(fast = true, number = 1, count = 2)))
        assertEquals("Up now · Fast 1 of 2 · 60 kg × 8", fast.text)
        assertEquals("1 of 2", fast.chip)
    }

    /** Swift sends the first set of it alone, and its style is said first. */
    @Test
    fun aDropSetIsItsFirstSet() {
        val said = words(notice(glance(style = SetStyle.DropSet, number = 2, count = 2, target = sixty(reps = 12))))
        assertEquals("Up now · Drop set · set 2 of 2 · 60 kg × 12", said.text)
        assertEquals("2 of 2", said.chip)
    }

    @Test
    fun aSetWithNoWeightYetAsksForOne() {
        val pick = sixty().copy(load = LoadView(LoadKind.Pick, amount = null, unit = WeightUnit.Kg))
        assertEquals("Up now · Set 2 of 3 · Pick a weight × 8", words(notice(glance(target = pick))).text)
    }

    @Test
    fun aCardioPieceSpeaksForItself() {
        val piece = piece("Level 8 until 120 floors · about 15 min", short = "Level 8")
        val said = words(notice(piece))
        assertEquals("Stair Climber", said.title)
        assertEquals("Up now · Level 8 until 120 floors · about 15 min", said.text)
        assertEquals("Level 8", said.chip)
        val resting = words(notice(piece, restEndsAt = NOW + 1))
        assertEquals("Next · Level 8 until 120 floors · about 15 min", resting.text)
    }

    @Test
    fun aMobilityTest() {
        val said = words(notice(piece(words = null, mobilityTest = true)))
        assertEquals("Up now · Mobility test", said.text)
        assertNull(said.chip)
    }

    /** Nobody has asked Swift since: the notification is made again from what's kept. */
    @Test
    fun aRestThatHasEndedIsntShown() {
        val rest = notice(restEndsAt = NOW + 1_000, message = "Same weight.")
        assertEquals("Rest", words(rest, now = NOW + 999).publicTitle)
        for (later in listOf(NOW + 1_000, NOW + 60_000)) {
            assertEquals(words(notice()), words(rest, now = later))
        }
    }

    @Test
    fun everySetDone() {
        val said = words(notice(LiveFixtures.glance(exercise = null), progress = 1.0))
        assertEquals("Finish session", said.title)
        assertEquals("Session 100% done", said.text)
        assertNull(said.chip)
        assertNull(said.countDownTo)
        assertEquals("Session running", said.publicTitle)
    }

    /** Cut, "Level 12" would be another level. */
    @Test
    fun theChipFitsItsSevenCharacters() {
        fun chip(glance: SessionGlanceView) = words(notice(glance)).chip
        assertEquals("Level 8", chip(piece("Level 8 for 20 min", short = "Level 8")))
        assertNull(chip(piece("Level 12 for 20 min", short = "Level 12")))
        assertEquals("9 of 12", chip(glance(number = 9, count = 12)))
        assertNull(chip(glance(number = 10, count = 12)))
    }

    @Test
    fun theMessageIsLast() {
        val said = words(notice(restEndsAt = NOW + 90_000, message = "Up to 62.5 kg."))
        assertEquals("Next · Set 2 of 3 · 60 kg × 8 · Up to 62.5 kg.", said.text)
    }

    @Test
    fun aWeightHasThePhonesOwnMarks() {
        val heavier = sixty().copy(load = LoadView(LoadKind.External, 82.5, WeightUnit.Kg))
        val said = words(notice(glance(target = heavier)), locale = Locale.forLanguageTag("nb-NO"))
        assertEquals("Up now · Set 2 of 3 · 82,5 kg × 8", said.text)
    }

    @Test
    fun itIsMadeOfTheSessionsScreen() {
        val live = checkNotNull(LiveFixtures.restScreen(endsAtMillis = NOW).live)
        val resting = live.copy(dock = live.dock.copy(rest = live.dock.rest?.copy(message = "Same weight.")))
        assertEquals(
            SessionNotice("session-1", "Upper A", 0.25, live.glance, restEndsAtMillis = NOW, message = "Same weight."),
            SessionNotice.of(resting),
        )
        val between = SessionNotice.of(checkNotNull(LiveFixtures.loggerScreen().live))
        assertNull(between.restEndsAtMillis)
        assertNull(between.message)
    }

    /** As it's kept, for a process that has no Swift: it reads back as the same. */
    @Test
    fun itReadsBackAsItWasWritten() {
        val kinds =
            listOf(glance(style = SetStyle.RestPause), piece("20 min", short = "20 min"), LiveFixtures.glance(null))
        for (glance in kinds) {
            val kept = notice(glance, restEndsAt = NOW, message = "Same weight.")
            assertEquals(kept, BridgeJson.decodeFromString<SessionNotice>(BridgeJson.encodeToString(kept)))
        }
    }

    private companion object {
        const val NOW = LiveFixtures.START
    }
}
