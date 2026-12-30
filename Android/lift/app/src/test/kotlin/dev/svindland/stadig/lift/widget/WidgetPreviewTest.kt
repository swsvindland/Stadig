package dev.svindland.stadig.lift.widget

import androidx.compose.ui.graphics.toArgb
import dev.svindland.stadig.design.Ink
import org.junit.Assert.assertEquals
import org.junit.Test
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory

/** The colours of the preview before Android 15, which is a layout and can't have Ink's own. */
class WidgetPreviewTest {
    private val inks =
        mapOf(
            "ground" to Ink.ground,
            "widget_text" to Ink.text,
            "widget_text2" to Ink.text2,
            "widget_text3" to Ink.text3,
            "widget_track" to Ink.track,
            "widget_accent" to Ink.lift,
        )

    private fun colours(folder: String): Map<String, String> {
        val file = File("src/main/res/$folder/colors.xml")
        val found =
            DocumentBuilderFactory
                .newInstance()
                .newDocumentBuilder()
                .parse(file)
                .getElementsByTagName("color")
        return (0 until found.length)
            .map { found.item(it) }
            .associate { it.attributes.getNamedItem("name").nodeValue to it.textContent }
            .filterKeys { it in inks }
    }

    @Test
    fun itsColoursAreInks() {
        for ((folder, dark) in listOf("values" to false, "values-night" to true)) {
            val expected =
                inks.mapValues { (_, ink) ->
                    "#%06X".format(ink.at(dark, increased = false).toArgb() and 0xFFFFFF)
                }
            assertEquals(folder, expected, colours(folder))
        }
    }
}
