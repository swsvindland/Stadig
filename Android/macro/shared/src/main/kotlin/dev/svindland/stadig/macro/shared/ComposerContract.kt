package dev.svindland.stadig.macro.shared

import kotlinx.serialization.Serializable

// The composer's words and what they come to: the mirror of MacroCore's ComposerContract.swift, held to it as MacroContract.kt is to
// MacroContract.swift.

/** What's typed in a composer's field, and the day that field logs to. */
@Serializable
data class MacroComposerRequest(
    val text: String,
    /** "2026-12-14", or null for today, whichever day that is by now. */
    val day: String?,
    /**
     * Whether to search for the words that have no answer yet. Without it only what's known already answers, at once: the person's
     * own foods, and what was found before.
     */
    val search: Boolean,
    /**
     * The text that was logged while the person typed on, for [text] to be told from it ([MacroComposerScreen.text]), and what that
     * log answered to keep of it. Null when nothing was logged since the field was last put right.
     */
    val submitted: String?,
    val keeping: String?,
)

/** What the words typed come to, and what logging them would leave of the day. */
@Serializable
data class MacroComposerScreen(
    /** The text this is about: the one it was asked for, or what's left of that once what was `submitted` is taken out. */
    val text: String,
    /** Whether some of the words have no answer yet, so that asking with `search` would say more. */
    val searching: Boolean,
    /**
     * Whether there's a food catalog to search. Without one only the person's own foods are found, and words that nothing was found
     * for aren't said to be in no catalog.
     */
    val hasCatalog: Boolean,
    /** What the food being typed could be, best first, at the amount typed. */
    val matches: List<MacroMatch>,
    /** The foods typed before it, as they'd be logged with it. */
    val earlier: List<MacroComposerPart>,
    /**
     * The one-tap foods, best first. Only with nothing typed, and where the composer logs to today. The screens keep the first they
     * get while the field is open, and after a log too, as iOS does: the next answer has others, and a second tap would land on one
     * of them.
     */
    val tiles: List<MacroTile>,
    /** The food the tiles go with, in lower case: "chicken" for "Goes with chicken". Null when they're what's usually eaten around now. */
    val goesWith: String?,
    val header: MacroTypingHeader,
    /** How many foods and quick adds Return would log. */
    val foods: Int,
)

/** One thing the food being typed could be. */
@Serializable
data class MacroMatch(
    /**
     * What a tap on it sends back ([MacroComposerLog.pick]): that logs what this row says, whatever has been logged or found since.
     * It's another in each answer, also for a row that says the same.
     */
    val id: String,
    /** One of [MacroMatches]. */
    val kind: String,
    /** The name a food is said by, or the words nothing was found for. */
    val name: String,
    /** The rest of the catalog's name, which tells it from the next one. */
    val rest: String?,
    /** As the catalog has it, "Yogurt, Greek, plain, nonfat", for the line that says it couldn't be saved. */
    val fullName: String,
    /** Null for what isn't a food. */
    val amount: String?,
    val kcal: Int,
    val protein: Int,
    /** The food's emoji. Null for what isn't a food. */
    val marker: String?,
)

/** What a [MacroMatch] is. */
object MacroMatches {
    const val FOOD = "food"

    /** Calories with no food. */
    const val QUICK_ADD = "quickAdd"

    /** Words that nothing was found for. */
    const val UNMATCHED = "unmatched"
}

/** A food typed before the one being typed. With neither [kcal] nor [unmatched] there's no answer for it yet. */
@Serializable
data class MacroComposerPart(
    /** As typed. */
    val text: String,
    /** The food's name and amount; null for calories with no food. */
    val name: String?,
    val amount: String?,
    val marker: String?,
    val kcal: Int?,
    /** Whether nothing was found for it. */
    val unmatched: Boolean,
)

/** A food logged with one tap, at its usual amount. */
@Serializable
data class MacroTile(
    /** What a tap on it sends back ([MacroComposerLog.tile]). */
    val id: String,
    val name: String,
    /** The name it's said by, with how it was cooked when the catalog says. */
    val spokenName: String,
    /** As the catalog has it, for the line that says it couldn't be saved. */
    val fullName: String,
    val amount: String,
    val kcal: Int,
    val marker: String,
)

/** What's left of the day now, and after what's typed. */
@Serializable
data class MacroTypingHeader(
    /** [MacroReadings.LEFT], under a calorie target; or [MacroReadings.LOGGED]. */
    val reading: String,
    /** Calories now: below 0 when more than the target is logged. */
    val now: Int,
    /** Calories with what's typed. Null while nothing typed would add any food. */
    val after: Int?,
    /** How much of the calorie target is counted after it, 0 to 1. Null without one. */
    val fraction: Double?,
    /** Grams left of each target after it, never below 0. Null without a target. */
    val protein: Int?,
    val carbs: Int?,
    val fat: Int?,
)

/** A tap that logs from the composer. With neither [pick] nor [tile] it's Return: every food typed. */
@Serializable
data class MacroComposerLog(
    /**
     * A UUID of the tap's own. The same request tried again has the same one, since it can be several foods: none goes in twice. It then
     * logs on the first tap's day and at its time, however much later it is, so anything typed or tapped anew has an id of its own.
     */
    val action: String,
    /** What's typed; for a [pick], the text its answer was about ([MacroComposerScreen.text]). */
    val text: String,
    /** The day to log to; null for today. */
    val day: String?,
    /** The [MacroMatch] tapped: it's logged with the foods typed before it. */
    val pick: String?,
    /** The [MacroTile] tapped: it's logged by itself, and what's typed stays. */
    val tile: String?,
)

/** What a tap in the composer logged, and what of its words is still to be logged. */
@Serializable
data class MacroComposerLogged(
    /** [MacroReceipts.NOTHING], which isn't said, when nothing typed could be logged. */
    val receipt: MacroReceipt,
    /**
     * What stays in the field. With nothing logged it's all of it, with what hasn't been read yet in front for the next Return: a
     * field takes this then too. Else it's that, the words nothing was found for, and after Return a last letter, which is a food
     * still being typed. A tap on a match drops that one, and either drops an amount of nothing ("200"), as on iOS.
     */
    val keeping: String,
    /**
     * The words nothing was found for, for the logger to open with. They're in [keeping] too, for as long as Android has no logger
     * that takes them.
     */
    val find: String?,
)
