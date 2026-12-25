package dev.svindland.stadig.lift.shared

import java.util.Locale
import kotlin.test.Test
import kotlin.test.assertEquals

/** How a score's change reads, as SystemCore's `ScoreChange` writes it for iOS. */
class ScoreTextTest {
    private val strings = XmlStrings()
    private val uk = Locale.UK

    private fun change(
        points: Int,
        period: String = "thisMonth",
        since: String? = null,
        withYear: Boolean = false,
    ) = ScoreChangeView(points, period, since, withYear)

    @Test
    fun aChangeReadsAsIOSWritesIt() {
        assertEquals("+2", ScoreText.change(change(2), strings))
        assertEquals("\u22121", ScoreText.change(change(-1), strings))
        val all =
            listOf(
                change(2),
                change(12, "thisYear"),
                change(-1, "since", "2026-08-01"),
                change(3, "since", "2025-08-01", withYear = true),
                change(-4, "sinceCheckIn"),
            )
        assertEquals(
            listOf(
                "+2 this month",
                "+12 this year",
                "\u22121 since August",
                "+3 since August 2025",
                "\u22124 since the last check-in",
            ),
            all.map { ScoreText.chip(it, strings, uk) },
        )
        assertEquals(
            listOf(
                "up 2 this month",
                "up 12 this year",
                "down 1 since August",
                "up 3 since August 2025",
                "down 4 since the last check-in",
            ),
            all.map { ScoreText.changeSpoken(it, strings, uk) },
        )
    }

    /** In a chip it begins the line, and beside a score it doesn't. */
    @Test
    fun aSteadyScoreSaysSteady() {
        assertEquals("steady", ScoreText.change(change(0), strings))
        assertEquals("Steady this month", ScoreText.chip(change(0), strings, uk))
        assertEquals("steady this month", ScoreText.changeSpoken(change(0), strings, uk))
        assertEquals("Steady since November", ScoreText.chip(change(0, "since", "2026-11-01"), strings, uk))
    }

    @Test
    fun aScoreIsSaidWithItsChange() {
        assertEquals("57", ScoreText.score(57, strings))
        assertEquals("–", ScoreText.score(null, strings))
        assertEquals("57, up 12 this year", ScoreText.spoken(57, change(12, "thisYear"), strings, uk))
        assertEquals("57", ScoreText.spoken(57, null, strings, uk))
        assertEquals("Not measured yet", ScoreText.spoken(null, null, strings, uk))
    }

    /** A card of them is one button, and says each. */
    @Test
    fun aCardOfScoresIsSaidInTurn() {
        val said =
            listOf(
                ScoreText.named("Endurance", 57, change(12, "thisYear"), strings, uk),
                ScoreText.named("Agility", 65, null, strings, uk),
                ScoreText.named("Discipline", null, null, strings, uk),
            )
        val all = "Endurance: 57, up 12 this year. Agility: 65. Discipline: Not measured yet"
        assertEquals(all, ScoreText.together(said, strings))
    }

    @Test
    fun aTrendIsAWord() {
        val trends = listOf("ahead", "onPace", "stalled", "regressing", "notEnoughData")
        assertEquals(
            listOf("rising", "on pace", "steady", "slipping", null),
            trends.map { ScoreText.trend(it, strings) },
        )
        assertEquals(
            listOf("Rising", "On pace", "Steady", "Slipping", null),
            trends.map { ScoreText.trendChip(it, strings, uk) },
        )
    }

    /** Behind the figure, and in the text's own language. */
    @Test
    fun theEarlierShapeIsAMonths() {
        val shape = golden<ShapeScreen>("shape-screen.json")
        val earlier = checkNotNull(shape.earlier)
        assertEquals("November", ScoreText.month(earlier, uk))
        assertEquals("November 2025", ScoreText.month(earlier.copy(since = "2025-11-01", withYear = true), uk))
        assertEquals("november", ScoreText.month(earlier, Locale.forLanguageTag("nb-NO")))
    }
}
