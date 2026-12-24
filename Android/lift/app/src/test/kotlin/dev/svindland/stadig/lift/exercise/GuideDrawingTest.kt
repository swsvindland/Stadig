package dev.svindland.stadig.lift.exercise

import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.vector.PathNode
import androidx.compose.ui.graphics.vector.PathParser
import dev.svindland.stadig.lift.shared.ExerciseScreen
import dev.svindland.stadig.swift.BridgeJson
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.w3c.dom.Element
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory

/**
 * The drawings iOS ships, read as the app reads them. It isn't an SVG reader, so a drawing with anything in it but one path, drawn from
 * the corner of its `viewBox`, fails here and not on a phone. iOS's ExerciseDrawingTests hold every step to having one.
 */
class GuideDrawingTest {
    private fun resource(name: String) = File(checkNotNull(javaClass.classLoader?.getResource(name)) { name }.toURI())

    private val drawings: Map<String, File> =
        checkNotNull(resource("wall-slides-1.imageset/wall-slides-1.svg").parentFile?.parentFile)
            .walk()
            .filter { it.extension == "svg" }
            .associateBy { it.nameWithoutExtension }

    private val steps =
        BridgeJson.decodeFromString<ExerciseScreen>(resource("exercise-screen-drill.json").readText()).steps

    private fun elements(svg: File): List<Element> {
        val document = DocumentBuilderFactory.newInstance().newDocumentBuilder().parse(svg)
        val all = document.getElementsByTagName("*")
        return (0 until all.length).map { all.item(it) as Element }
    }

    private fun attributes(element: Element): Set<String> =
        (0 until element.attributes.length).map { element.attributes.item(it).nodeName }.toSet()

    @Test
    fun everyStepHasADrawingThatParses() {
        for (step in steps) assertTrue("No drawing for ${step.drawing}", step.drawing in drawings)
        for ((name, file) in drawings) {
            val elements = elements(file)
            assertEquals("$name's elements", listOf("svg", "path"), elements.map { it.tagName })
            val (svg, path) = elements
            // A transform, a stroke or a fill rule would be drawn otherwise than iOS draws it, without a word.
            assertEquals(name, setOf("xmlns", "width", "height", "viewBox"), attributes(svg))
            assertEquals(name, setOf("d"), attributes(path))
            val (left, top, width, height) = svg.getAttribute("viewBox").split(' ').map(String::toFloat)
            assertEquals(name, listOf(0f, 0f), listOf(left, top))

            val text = file.readText()
            assertEquals("$name's size", Size(width, height), guideSize(text.take(256)))
            assertEquals("$name's path", path.getAttribute("d"), guidePath(text))
            val nodes: List<PathNode> = PathParser().parsePathString(checkNotNull(guidePath(text))).toNodes()
            assertTrue("$name starts somewhere", nodes.first() is PathNode.MoveTo)
            assertEquals(
                "$name has a shape for each start",
                nodes.count { it is PathNode.MoveTo },
                nodes.count {
                    it ===
                        PathNode.Close
                },
            )
        }
    }

    @Test
    fun noDrawingIsLeftOut() {
        assertEquals(12, drawings.size)
        assertEquals(
            "Two are the same",
            12,
            drawings.values
                .map { it.readText() }
                .toSet()
                .size,
        )
    }

    @Test
    fun whatIsntADrawingIsNone() {
        for (head in listOf("", "<svg>", """<svg viewBox="4 4 20 20">""", """<svg viewBox="0 0 wide tall">""")) {
            assertEquals(head, null, guideSize(head))
        }
        for (svg in listOf(
            "",
            "<svg></svg>",
            """<path d="">""",
            """<path d="M0 0""",
        )) {
            assertEquals(svg, null, guidePath(svg))
        }
    }
}
