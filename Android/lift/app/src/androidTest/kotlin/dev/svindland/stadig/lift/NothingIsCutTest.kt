package dev.svindland.stadig.lift

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.BasicText
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test

/** The check the 200% tests rest on: it has to know a text that lost some of itself from one that's whole. */
class NothingIsCutTest {
    @get:Rule
    val rule = createComposeRule()

    @Test
    fun aTextWithTooLittleRoomIsCutAndOneWithEnoughIsnt() {
        val words = "Two to three minutes"
        val styled = AnnotatedString(words, SpanStyle(fontWeight = FontWeight.Bold))
        val layouts = mutableMapOf<String, TextLayoutResult>()
        rule.setContent {
            Column {
                val narrow = Modifier.width(60.dp)
                BasicText(
                    styled,
                    narrow,
                    onTextLayout = { layouts["a styled line that doesn't wrap"] = it },
                    softWrap = false,
                )
                BasicText(
                    words,
                    narrow,
                    onTextLayout = { layouts["a plain line that doesn't wrap"] = it },
                    softWrap = false,
                )
                BasicText(words, narrow, onTextLayout = { layouts["one line of what takes more"] = it }, maxLines = 1)
                BasicText(styled, narrow, onTextLayout = { layouts["whole, styled, wrapped"] = it })
                BasicText(words, narrow, onTextLayout = { layouts["whole, plain, wrapped"] = it })
                BasicText(
                    styled,
                    Modifier.width(300.dp),
                    style = TextStyle(textAlign = TextAlign.Center),
                    onTextLayout = { layouts["whole, styled, centred on its line"] = it },
                    softWrap = false,
                )
            }
        }
        rule.waitForIdle()
        assertEquals(6, layouts.size)
        for ((name, layout) in layouts) assertEquals(name, !name.startsWith("whole"), isCut(layout))
    }
}
