package dev.svindland.stadig.lift

import android.content.res.Configuration
import android.os.LocaleList
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assertTextContains
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.lifecycle.SavedStateHandle
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.lift.shared.LiftAppBridge
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.RealLiftAppBridge
import dev.svindland.stadig.lift.shared.RestAlarm
import dev.svindland.stadig.lift.shared.SessionActions
import dev.svindland.stadig.lift.shared.SessionRequest
import dev.svindland.stadig.lift.shared.TodayNote
import dev.svindland.stadig.lift.shared.TodayScreen
import dev.svindland.stadig.lift.shared.TodayViewModel
import dev.svindland.stadig.lift.shared.WeekDayView
import dev.svindland.stadig.lift.today.TodayPage
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.DeviceZone
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.util.Locale
import java.util.concurrent.atomic.AtomicBoolean

/**
 * The real Swift bridge, except that Today is a rest day with a next planned day: the one note that names a weekday,
 * which the real clock only produces on some days of the week.
 */
private class RestDayToday(
    private val real: LiftAppBridge,
) : LiftAppBridge by real {
    override suspend fun today(
        minutes: Int?,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<TodayScreen> {
        val days =
            listOf("2026-12-07", "2026-12-08", "2026-12-09", "2026-12-10", "2026-12-11", "2026-12-12", "2026-12-13")
        return BridgeResult.Ok(
            TodayScreen(
                today = "2026-12-12",
                week = days.map { WeekDayView(it, trained = false, planned = false, isToday = it == "2026-12-12") },
                banners = emptyList(),
                reentry = false,
                session = null,
                // 2026-12-17 is a Thursday.
                note = TodayNote(kind = "restDay", nextDay = "2026-12-17", text = null),
                hasBlock = true,
                live = null,
                shortOnTime = emptyList(),
                minutes = null,
                scores = emptyList(),
                assessment = null,
                actions = emptyList(),
                recovery = null,
                quests = emptyList(),
                declared = emptyList(),
                logged = emptyList(),
                weekQuestions = null,
            ),
        )
    }
}

/** Today on a device, over the real Swift app model in memory: before a block, and after onboarding's assessment. */
class TodayPageTest {
    @get:Rule
    val rule = createComposeRule()

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var model: LiftAppModel? = null

    /** Whether Today asked for the session's page to open. */
    private val opened = AtomicBoolean(false)

    @After
    fun letGo() {
        model?.close()
        scope.cancel()
    }

    private fun host(
        onboard: Boolean,
        deviceLanguage: String? = null,
        restDay: Boolean = false,
    ) {
        val real = RealLiftAppBridge("", inMemory = true)
        val built =
            LiftAppModel(
                if (restDay) RestDayToday(real) else real,
                System::currentTimeMillis,
                DeviceZone.zone,
                { DeviceZone.check().join() },
                scope,
                RestAlarm.None,
                { true },
            )
        model = built
        // Onboard with the welcome's answers and the one goal "stronger", as `-skipOnboarding` does.
        if (onboard) runBlocking { built.skipOnboarding() }
        rule.setContent {
            val base = LocalConfiguration.current
            // A device in another language than the app's: the configuration says so, as the system would.
            val configuration =
                remember(base) {
                    Configuration(base).apply {
                        deviceLanguage?.let { setLocales(LocaleList(Locale.forLanguageTag(it))) }
                    }
                }
            CompositionLocalProvider(LocalConfiguration provides configuration) {
                StadigTheme(accent = Ink.lift) {
                    TodayPage(
                        remember { TodayViewModel(built, SavedStateHandle()) },
                        onOpenSession = { opened.set(true) },
                        arguments = LaunchArguments.NONE.copy(uiTesting = true),
                    )
                }
            }
        }
        // The first call loads the Swift libraries: a slow emulator takes a while.
        rule.waitUntil(
            timeoutMillis = 30_000,
        ) { rule.onAllNodesWithTag("today.date").fetchSemanticsNodes().isNotEmpty() }
    }

    @Test
    fun underNorwegianTodaySaysItsDaysInEnglish() {
        host(onboard = true, deviceLanguage = "nb-NO", restDay = true)
        val norwegian =
            Regex(
                "mandag|tirsdag|onsdag|torsdag|fredag|lørdag|søndag|januar|februar|mars|mai|juni|juli|desember",
                RegexOption.IGNORE_CASE,
            )
        val english = Regex("Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday", RegexOption.IGNORE_CASE)

        fun words(tag: String) =
            rule
                .onNodeWithTag(tag)
                .fetchSemanticsNode()
                .config
                .getOrNull(SemanticsProperties.Text)
                ?.joinToString { it.text }
                .orEmpty()
        val date = words("today.date")
        assertTrue("The date line says $date", english.containsMatchIn(date) && !norwegian.containsMatchIn(date))
        // The note names its next day, and says it in English.
        rule.waitUntil(timeoutMillis = 10_000) {
            rule.onAllNodesWithTag("today.heroNotes").fetchSemanticsNodes().isNotEmpty()
        }
        val note = words("today.heroNotes")
        assertTrue("The note says $note", note.contains("Thursday") && !norwegian.containsMatchIn(note))
    }

    @Test
    fun afterOnboardingTodayIsTheAssessment() {
        host(onboard = true)
        rule.onNodeWithTag("today.screen").assertExists()
        rule.waitUntil(timeoutMillis = 10_000) {
            rule.onAllNodesWithTag("today.heroEyebrow").fetchSemanticsNodes().isNotEmpty()
        }
        rule.onNodeWithTag("today.heroEyebrow").assertTextContains("Assessment", substring = true, ignoreCase = true)
        rule.onNodeWithTag("today.heroTitle").assertExists()
        rule.onNodeWithTag("today.heroContents").assertExists()
        rule.onNodeWithTag("today.week").assertExists()
        rule.onNodeWithTag("today.startSession").assertExists()
        // No block-less card with a block.
        rule.onAllNodesWithTag("today.noBlock").assertCountEquals(0)
    }

    @Test
    fun withoutABlockTheCardSaysSo() {
        host(onboard = false)
        rule.onNodeWithTag("today.noBlock").assertExists()
        rule.onAllNodesWithTag("today.hero").assertCountEquals(0)
    }

    private fun heroMinutes(): Int {
        val text =
            rule
                .onNodeWithTag("today.heroMinutes")
                .fetchSemanticsNode()
                .config
                .getOrNull(SemanticsProperties.Text)
                ?.joinToString { it.text }
                .orEmpty()
        return Regex("""\d+""").find(text)?.value?.toInt() ?: error("No minutes in '$text'")
    }

    @Test
    fun startOpensTheSession() {
        host(onboard = true)
        rule.waitUntil(timeoutMillis = 10_000) {
            rule.onAllNodesWithTag("today.startSession").fetchSemanticsNodes().isNotEmpty()
        }
        rule.onNodeWithTag("today.startSession").performClick()
        // Swift started the session, and Today then asked for its page; a second tap on a page that is on its way adds nothing.
        rule.waitUntil(timeoutMillis = 10_000) { opened.get() }
        // Today now says it is running: Resume in Start's place.
        rule.waitUntil(timeoutMillis = 10_000) {
            rule.onAllNodesWithTag("today.resumeSession").fetchSemanticsNodes().isNotEmpty()
        }
        rule.onAllNodesWithTag("today.startSession").assertCountEquals(0)
    }

    @Test
    fun shortOnTimeChangesThePlan() {
        host(onboard = true)
        rule.waitUntil(timeoutMillis = 10_000) {
            rule.onAllNodesWithTag("today.minutes30").fetchSemanticsNodes().isNotEmpty()
        }
        rule.onNodeWithTag("today.minutes30").performClick()
        // Swift planned the session for the length picked: its estimate is that or less.
        rule.waitUntil(timeoutMillis = 10_000) { heroMinutes() <= 30 }
        // The chip says it is picked, and picking it again goes back to the block's own length.
        val picked =
            rule
                .onNodeWithTag(
                    "today.minutes30",
                ).fetchSemanticsNode()
                .config
                .getOrNull(SemanticsProperties.Selected)
        assertTrue("The picked length is marked, not $picked", picked == true)
        rule.onNodeWithTag("today.minutes30").performClick()
        rule.waitUntil(timeoutMillis = 10_000) { heroMinutes() > 30 }
    }

    @Test
    fun aSessionRunningShowsResume() {
        host(onboard = true)
        runBlocking { checkNotNull(model).session(SessionRequest.of(SessionActions.START)) }
        rule.waitUntil(timeoutMillis = 10_000) {
            rule.onAllNodesWithTag("today.resumeSession").fetchSemanticsNodes().isNotEmpty()
        }
        rule.onAllNodesWithTag("today.startSession").assertCountEquals(0)
        rule.onAllNodesWithTag("today.minutes30").assertCountEquals(0)
        rule.onNodeWithTag("today.heroEyebrow").assertTextContains("In progress", ignoreCase = true)
        rule.onNodeWithTag("today.resumeSession").performClick()
        rule.waitUntil(timeoutMillis = 10_000) { opened.get() }
    }
}
