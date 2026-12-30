package dev.svindland.stadig.lift.shared

import java.util.Locale
import kotlin.test.Test
import kotlin.test.assertEquals

/** The sentences Today builds from Swift's facts, in iOS's English (`HeroLine` and `dayNote` in TodayView.swift). */
class TodayTextTest {
    private val strings = XmlStrings()
    private val locale = Locale.UK

    private val session =
        TodaySession(
            title = "Upper A",
            minutes = 55,
            sessionIndex = 2,
            sessionCount = 4,
            stage = "week",
            blockWeek = 2,
            checkIn = false,
            liftNames = listOf("squat", "bench press", "row"),
            moreLifts = 3,
            shorterLifts = emptyList(),
            exerciseCount = 9,
            sets = 19,
            mobilityMinutes = 9,
            heatName = "sauna",
            heatMinutes = 10,
        )

    private fun contents(session: TodaySession) = TodayText.contents(session, strings, locale)

    @Test
    fun theEyebrowSaysWhereTheSessionSits() {
        assertEquals("Session 2 of 4 · Block week 2", TodayText.eyebrow(session, strings))
    }

    @Test
    fun anUnscheduledAssessmentWithACheckIn() {
        val next = session.copy(sessionIndex = null, stage = "assessment", blockWeek = null, checkIn = true)
        assertEquals("Next session · Assessment · Check-in", TodayText.eyebrow(next, strings))
        assertEquals(
            "Session 1 of 4 · Deload",
            TodayText.eyebrow(session.copy(sessionIndex = 1, stage = "deload"), strings),
        )
        assertEquals("Next session", TodayText.eyebrow(session.copy(sessionIndex = null, stage = null), strings))
    }

    @Test
    fun theContentsNameTheLiftsTheSetsAndWhatFollowsTheHour() {
        assertEquals("Squat, bench press, row and 3 more · 19 sets · +9 min mobility · 10 min sauna", contents(session))
    }

    /** The hero's line is one line of the longest that fits. What follows the hour is easy to miss, so it's in all of them. */
    @Test
    fun aNarrowerLineNamesFewerLiftsAndLosesNothingElse() {
        val fewer =
            listOf(
                LiftNamesView(listOf("squat", "bench press"), moreLifts = 4),
                LiftNamesView(listOf("squat"), moreLifts = 5),
            )
        val rest = "19 sets · +9 min mobility · 10 min sauna"
        assertEquals(
            listOf(
                "Squat, bench press, row and 3 more · $rest",
                "Squat, bench press and 4 more · $rest",
                "Squat and 5 more · $rest",
            ),
            TodayText.contentsByLength(session.copy(shorterLifts = fewer), strings, locale),
        )
        assertEquals(listOf(contents(session)), TodayText.contentsByLength(session, strings, locale))
    }

    @Test
    fun withoutExtrasOrMoreLiftsTheLineStopsAtTheSets() {
        val plain = session.copy(moreLifts = 0, mobilityMinutes = null, heatName = null, heatMinutes = null)
        assertEquals("Squat, bench press, row · 19 sets", contents(plain))
    }

    @Test
    fun aRoomWithoutMinutesIsJustItsName() {
        assertEquals(
            "Squat · 1 set · sauna",
            contents(
                session.copy(
                    liftNames = listOf("squat"),
                    moreLifts = 0,
                    sets = 1,
                    mobilityMinutes = null,
                    heatMinutes = null,
                ),
            ),
        )
    }

    @Test
    fun noLiftsSaysHowManyExercises() {
        val none =
            session.copy(
                liftNames = emptyList(),
                moreLifts = 0,
                exerciseCount = 4,
                sets = 0,
                mobilityMinutes = null,
                heatName = null,
                heatMinutes = null,
            )
        assertEquals("4 exercises", contents(none))
        assertEquals("1 exercise", contents(none.copy(exerciseCount = 1)))
    }

    @Test
    fun noSetsLeavesTheLineAlone() {
        // iOS's `sets > 0 ? "\(line) · \(sets) sets" : line`.
        val noSets = session.copy(sets = 0, mobilityMinutes = null, heatName = null, heatMinutes = null)
        assertEquals("Squat, bench press, row and 3 more", contents(noSets))
    }

    @Test
    fun aRestDayNamesTheNextDay() {
        val note = TodayNote(kind = "restDay", nextDay = "2026-10-22", text = null)
        assertEquals(
            "Rest day. Next planned: Thursday. Train today if you like; the plan just moves along.",
            TodayText.note(note, strings, locale),
        )
    }

    @Test
    fun aRestDayBeforeATripNamesNone() {
        val note = TodayNote(kind = "restDay", nextDay = null, text = null)
        assertEquals(
            "Rest day. Train today if you like; the plan just moves along.",
            TodayText.note(note, strings, locale),
        )
    }

    @Test
    fun theWeekdayIsInTheLocalesLanguage() {
        val note = TodayNote(kind = "restDay", nextDay = "2026-10-22", text = null)
        assertEquals(
            "Rest day. Next planned: torsdag. Train today if you like; the plan just moves along.",
            TodayText.note(note, strings, Locale.forLanguageTag("nb-NO")),
        )
    }

    @Test
    fun otherNotes() {
        assertEquals(
            "Nothing is expected today. If you train anyway, keep it easy.",
            TodayText.note(TodayNote("nothingExpected", null, null), strings, locale),
        )
        assertEquals(
            "Mind the shoulder.",
            TodayText.note(TodayNote("plan", null, "Mind the shoulder."), strings, locale),
        )
    }

    @Test
    fun theWeekSaysWhatWasTrainedAndWhatIsPlanned() {
        val days =
            listOf("2026-10-19", "2026-10-20", "2026-10-21", "2026-10-22", "2026-10-23")
                .map { WeekDayView(it, trained = false, planned = false, isToday = false) }
        val week =
            days.mapIndexed { i, day ->
                when (i) {
                    0, 1 -> day.copy(trained = true)
                    3 -> day.copy(planned = true)
                    else -> day
                }
            }
        assertEquals("trained Monday, Tuesday; planned Thursday", TodayText.weekSummary(week, strings, locale))
        assertEquals("planned Thursday", TodayText.weekSummary(week.filterNot { it.trained }, strings, locale))
        assertEquals("Nothing planned", TodayText.weekSummary(days, strings, locale))
    }

    // TodayView.swift:186-187: a session in progress.
    @Test
    fun aSessionInProgressSaysSo() {
        assertEquals("In progress", TodayText.inProgress(strings))
        assertEquals("42% done", TodayText.percentDone(TodayLive("Upper A", 42), strings))
    }
}
