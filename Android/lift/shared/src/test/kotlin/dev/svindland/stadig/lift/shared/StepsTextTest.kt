package dev.svindland.stadig.lift.shared

import java.util.Locale
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** What's said of the steps, in iOS's words, and of the wait for them. */
class StepsTextTest {
    private val strings = XmlStrings()
    private val uk = Locale.UK

    /** Behind: 3,000 of 6,500 today, and as many a day over the week. */
    private val behind = checkNotNull(golden<TodayScreen>("today-screen-steps.json").steps)

    @Test
    fun aDayAndAWeekThatAreBehind() {
        assertEquals("3,000 of 6,500", StepsText.soFar(behind, strings, uk))
        assertEquals("Aim 6,500 a day", StepsText.aim(behind, strings, uk))
        assertEquals("3,500 to go", StepsText.left(behind, strings, uk))
        assertEquals("3,000 a day over the last week, 3,500 short", StepsText.week(behind, strings, uk))
        assertEquals("Heading for 8,000 a day.", StepsText.heading(behind, strings, uk))
        assertFalse(behind.isReached)
    }

    @Test
    fun aDayAndAWeekThatAreThere() {
        val there =
            behind.copy(
                today = 6_500,
                aim = 6_500,
                target = 6_500,
                recent = 6_600,
                short = null,
                onTrack = true,
            )
        assertEquals("Aim reached", StepsText.left(there, strings, uk))
        assertEquals("6,600 a day over the last week: on track", StepsText.week(there, strings, uk))
        assertNull(StepsText.heading(there, strings, uk), "It's heading nowhere else")
        assertTrue(there.isReached)
        assertEquals("1 to go", StepsText.left(there.copy(today = 6_499), strings, uk))
    }

    @Test
    fun tooFewDaysAreNoJudgement() {
        val new = behind.copy(recent = null, short = null, onTrack = null)
        assertEquals(
            "Too few days with your phone or watch to judge the week yet",
            StepsText.week(new, strings, uk),
        )
    }

    /** As the phone's region parts the thousands. */
    @Test
    fun aCountIsWrittenAsThePhoneWritesIt() {
        assertEquals("3.000 of 6.500", StepsText.soFar(behind, strings, Locale.GERMANY))
        assertEquals("0", StepsText.count(0, uk))
    }

    /** Swift's words for the wait (StepsWaiting), each with what there is to do about it. */
    @Test
    fun eachWaitSaysWhatThereIsToDo() {
        val why = checkNotNull(golden<TodayScreen>("today-screen-steps-waiting.json").stepsWaiting)
        assertEquals("notAllowed", why)
        assertTrue(StepsText.waiting(why, strings).endsWith("Steps aren't allowed for Stadig Lift there."))
        assertEquals("Choose what's shared", StepsText.way(why, strings))
        assertTrue(StepsText.waiting("connect", strings).endsWith("from your usual count, read from Health Connect."))
        assertEquals("Connect to Health Connect", StepsText.way("connect", strings))
        assertTrue(StepsText.waiting("week", strings).startsWith("A daily aim comes once Health Connect has a week"))
        assertNull(StepsText.way("week", strings))
    }

    @Test
    fun theShareOfAnAim() {
        assertEquals(3_000f / 6_500f, behind.share)
        assertEquals(0f, behind.copy(today = 0, aim = 0).share, "No aim divides by nothing")
    }
}
