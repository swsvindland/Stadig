package dev.svindland.stadig.lift.wear

import android.app.LocaleManager
import android.content.Intent
import android.os.Build
import android.os.LocaleList
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.test.core.app.ActivityScenario
import androidx.test.filters.SdkSuppress
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

/**
 * On a watch with other digits than English's, the numbers in the app's words are in English's all the same, and the window goes by the
 * watch's region. The emulator's image has no other language, so this is English in Arabic digits; the phone apps' tests have the
 * languages. It's set as the app's own, which the app reads as the watch's: nothing else on the device changes.
 */
@SdkSuppress(minSdkVersion = Build.VERSION_CODES.TIRAMISU)
class WatchLanguageTest {
    @get:Rule
    val rule = createEmptyComposeRule()

    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val languages = context.getSystemService(LocaleManager::class.java)
    private var scenario: ActivityScenario<WearActivity>? = null

    @After
    fun putBack() {
        scenario?.close()
        watchIn("")
    }

    private fun watchIn(tag: String) {
        languages.applicationLocales = LocaleList.forLanguageTags(tag)
    }

    private fun pagesLanguage(): String {
        var tag = ""
        checkNotNull(scenario).onActivity {
            tag =
                it.resources.configuration.locales[0]
                    .toLanguageTag()
        }
        return tag
    }

    @Test
    fun theSetIsInEnglishDigitsWhateverTheWatchs() {
        watchIn("en-EG-u-nu-arab")
        scenario = ActivityScenario.launch(Intent(context, WearActivity::class.java))
        rule.waitUntil("The page goes by English in Egypt", timeoutMillis = 30_000) { pagesLanguage() == "en-EG" }
        rule.waitUntil(timeoutMillis = 30_000) {
            rule.onAllNodesWithTag("scoreboard.set").fetchSemanticsNodes().isNotEmpty()
        }
        val set = rule.onNodeWithTag("scoreboard.set").fetchSemanticsNode().config
        val spoken = set[SemanticsProperties.ContentDescription].joinToString()
        val shown = set[SemanticsProperties.Text].joinToString { it.text }
        val eyebrow =
            rule
                .onNodeWithTag("scoreboard.eyebrow")
                .fetchSemanticsNode()
                .config[SemanticsProperties.Text]
                .joinToString { it.text }
        assertTrue("The set says $spoken", Regex("""[0-9]+(\.[0-9]+)? kg, [0-9]+ reps?""").matches(spoken))
        assertTrue("The set shows $shown", Regex("""[0-9]+(\.[0-9]+)?, kg, × [0-9]+ reps?""").matches(shown))
        assertTrue("The eyebrow is $eyebrow", Regex(""".*[0-9]+.*""").matches(eyebrow))
        assertEquals("No other digits in $eyebrow", null, eyebrow.find { it.isDigit() && it !in '0'..'9' })
    }
}
