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
import androidx.lifecycle.SavedStateHandle
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.lift.shared.LiftAppBridge
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.RealLiftAppBridge
import dev.svindland.stadig.lift.shared.RestAlarm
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
                session = null,
                // 2026-12-17 is a Thursday.
                note = TodayNote(kind = "restDay", nextDay = "2026-12-17", text = null),
                hasBlock = true,
                live = null,
                shortOnTime = emptyList(),
                minutes = null,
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
                scope,
                RestAlarm.None,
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
                StadigTheme(accent = Ink.lift) { TodayPage(remember { TodayViewModel(built, SavedStateHandle()) }) }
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
        // No Start button until M2b can start a session, and no block-less card with a block.
        rule.onAllNodesWithTag("today.noBlock").assertCountEquals(0)
    }

    @Test
    fun withoutABlockTheCardSaysSo() {
        host(onboard = false)
        rule.onNodeWithTag("today.noBlock").assertExists()
        rule.onAllNodesWithTag("today.hero").assertCountEquals(0)
    }
}
