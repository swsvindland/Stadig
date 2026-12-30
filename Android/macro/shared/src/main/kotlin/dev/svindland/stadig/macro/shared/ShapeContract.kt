package dev.svindland.stadig.macro.shared

import kotlinx.serialization.Serializable

// Your shape: the mirror of MacroCore's ShapeContract.swift, held to it as MacroContract.kt is to MacroContract.swift. The scores and what's
// said of them are SystemCore's, as on iOS. Stadig Lift's four are nobody's until the Android apps share what they publish.

/** Your shape where it's small: the figure, and the first scores there are. */
@Serializable
data class MacroShapeRow(
    /** The figure's corners, clockwise from the top. None has an [MacroShapeAxis.earlier]. */
    val axes: List<MacroShapeAxis>,
    /** Three at most. */
    val known: List<MacroShapeScore>,
)

/** A corner of the figure. */
@Serializable
data class MacroShapeAxis(
    /** "vitality". */
    val stat: String,
    /** "Vitality". */
    val label: String,
    /** Null when it isn't measured. */
    val score: Int?,
    /** The score when the outline behind the figure is from. */
    val earlier: Int?,
    /** Which app measures it, one of [MacroStatApps]. */
    val app: String,
)

object MacroStatApps {
    const val MACRO = "macro"
    const val LIFT = "lift"
}

@Serializable
data class MacroShapeScore(
    val label: String,
    val score: Int,
)

/** Your shape, a page. */
@Serializable
data class MacroShapeScreen(
    val revision: Long,
    val analysis: Long,
    val today: String,
    /** How many scores come from the food. Null once all six are known, when the line over the figure says what it is. */
    val known: Int?,
    val axes: List<MacroShapeAxis>,
    /** Those that are measured first. */
    val rows: List<MacroShapeLine>,
    /** When the outline behind the figure is from; null without one. */
    val earlier: MacroSince?,
)

/** A score's row. */
@Serializable
data class MacroShapeLine(
    val stat: String,
    val label: String,
    val score: Int?,
    /** One of [MacroStatApps]. */
    val app: String,
    /** Only Stadig Lift can give it, and the row says so in place of [says]. */
    val lifts: Boolean,
    /** Swift's words for what it's made of: "Logged 96% of days". */
    val says: String,
    val change: MacroScoreChange?,
)

/** How far a score has moved, in whole points; 0 is steady. */
@Serializable
data class MacroScoreChange(
    val points: Int,
    /** One of [MacroPeriods]. */
    val period: String,
    /** With [MacroPeriods.SINCE]. */
    val since: MacroSince?,
)

object MacroPeriods {
    const val THIS_MONTH = "thisMonth"
    const val SINCE = "since"
}

/** A month: its first day, and whether its year is said, as it is a year or more back. */
@Serializable
data class MacroSince(
    val month: String,
    val withYear: Boolean,
)
