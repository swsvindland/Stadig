package dev.svindland.stadig.macro

import dev.svindland.stadig.macro.shared.MacroReadLine
import dev.svindland.stadig.macro.shared.MacroReadWord

/** A made-up label's rows as a recogniser gives them: words with their corners, in a picture 1080 wide. */
object LabelRows {
    val PANEL =
        listOf(
            "Nutrition Facts",
            "Serving size 2/3 cup (55g)",
            "Calories 230",
            "Total Fat 8g",
            "Saturated Fat 1g",
            "Sodium 160mg",
            "Total Carb. 37g",
            "Dietary Fiber 4g",
            "Total Sugars 12g",
            "Protein 3g",
            "Vitamin D 2mcg",
        )
    val PANEL_WORDS = PANEL.sumOf { it.split(" ").size }

    /** As many as a label under a camera has, with what's printed round it. */
    const val WORDS = 120

    private const val LETTER = 14.0
    private const val HEIGHT = 24.0

    fun of(rows: List<String>): List<MacroReadLine> =
        rows.mapIndexed { row, text ->
            val top = 40 + row * 1.8 * HEIGHT
            var left = 40.0
            MacroReadLine(
                text.split(" ").map { word ->
                    val right = left + word.length * LETTER
                    val corners = listOf(left, top, right, top, right, top + HEIGHT, left, top + HEIGHT)
                    left = right + LETTER
                    MacroReadWord(word, corners)
                },
            )
        }
}
