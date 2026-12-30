package dev.svindland.stadig.macro.shared

import kotlinx.serialization.Serializable

// The stack of supplements, the editor one is typed into, the cut-back on caffeine, and the switches of what's tracked, as Swift sends them.
// The mirror of MacroCore's `StackContract.swift`; MacroContractTest holds the two to one set of files. The days of a dose, the times of
// day and a nutrient's name are Swift's words; how a number is written and its unit's word go by the phone's language.

/** What the person keeps, with what's paused apart. Both are by name. */
@Serializable
data class MacroSupplementsScreen(
    val today: String,
    val revision: Long,
    val analysis: Long,
    /** Whether supplements are on: the person's choice, or until they've made one, whether there's a stack. */
    val isOn: Boolean,
    /** Everything that's kept, and how many of it are paused. */
    val count: Int,
    val pausedCount: Int,
    val active: List<MacroStackItem>,
    val paused: List<MacroStackItem>,
)

@Serializable
data class MacroStackItem(
    val id: String,
    val name: String,
    val brand: String?,
    /** For its picture: "softgel", "powder". */
    val form: String,
    /** When it's taken, morning first. Of a paused one too, though it says no more than that it's paused. */
    val schedule: List<MacroSchedule>,
    val paused: Boolean,
)

/** As many at some times of day, on the same days: "1 tablet · morning and evening". */
@Serializable
data class MacroSchedule(
    val serving: MacroServing,
    /** As they're said in a sentence: "morning". */
    val times: List<String>,
    /** The same: "training days", "mon, thu". Null for every day. */
    val days: String?,
)

/** What's typed to find a bottle by, of its name or its brand. */
@Serializable
data class MacroSupplementSearch(
    val text: String,
)

@Serializable
data class MacroSupplementMatches(
    /**
     * Whether the label database was there to look in. Without it, and when it couldn't be read just now, only the person's own are here, and
     * nothing is said of what's in it.
     */
    val isHere: Boolean,
    /**
     * Whether the database was looked in and there's nothing to show, of the person's own neither: "No labels match". It's not so of a single
     * letter, which is too little to look for.
     */
    val noMatches: Boolean,
    /** The person's own first, and then the database's, 30 at most. */
    val matches: List<MacroSupplementMatch>,
)

@Serializable
data class MacroSupplementMatch(
    /** Of one of the person's: its id, to open. Null for a label that isn't in the stack. */
    val stack: String?,
    /** Of a label that isn't: "dsld:12345", to open the editor on. Null for one of the person's. */
    val label: String?,
    val name: String,
    val brand: String?,
    val serving: MacroServing,
    /** Two at most: caffeine before all, and then what gives the most of a day's need. */
    val highlights: List<MacroNutrientAmount>,
)

/** The editor as it opens, or what's to be said of what has been typed in it by now, with an [edit] done to it. */
@Serializable
data class MacroSupplementEditorRequest(
    /** The supplement to open. Null for a new one, and with a [draft], which has its own. */
    val id: String?,
    /** What's known of a new one as it opens. Null for a blank one, and with an [id] or a [draft]. */
    val start: MacroSupplementStart?,
    /** Null as it opens. */
    val draft: MacroSupplementDraft?,
    val edit: MacroSupplementEdit?,
    /**
     * The phone's decimal mark as it is now ([MacroNumbers.mark]). The editor opens with it, and a [draft] with another, from before the
     * phone's language was changed, has its numbers written anew in the answer.
     */
    val mark: String,
)

/** What a new supplement opens with: a label of the database's, or else what the person has typed in looking for one. */
@Serializable
data class MacroSupplementStart(
    /** "dsld:12345", from a [MacroSupplementMatch] or a [MacroScannedSupplement]. Of one in the stack, that one opens. Nothing goes with it. */
    val label: String?,
    /** The bottle's, which nothing knew: it's kept with what's typed in, and known the next time. */
    val barcode: String?,
    /** What was searched for. */
    val name: String?,
)

/**
 * A supplement as it's being typed. It's the page's own: Swift keeps nothing of it, and an answer has what the page sent, but for what an
 * edit did, the day a new "every other day" counts from, and the numbers when the phone's [mark] is another by now.
 */
@Serializable
data class MacroSupplementDraft(
    /** Made with the draft, so that however often it's saved, and also when the app was ended meanwhile, it's one supplement. */
    val id: String,
    /** Whether it wasn't in the stack when it opened. */
    val isNew: Boolean,
    val name: String,
    val brand: String,
    /** How many of [unit] the label's amounts are for. */
    val serving: String,
    val unit: String,
    val lines: List<MacroLineDraft>,
    /** The next line's id: a deleted line's isn't given again. */
    val nextLine: Int,
    val doses: List<MacroDoseDraft>,
    val paused: Boolean,
    /** Whether every line is shown, however many there are. */
    val showsAll: Boolean,
    /** The decimal mark the numbers are written with: "1,000" is a thousand where that's a point, and one where it's a comma. */
    val mark: String,
    /** For a new one that came with a label: where that's from. Null for one that's typed in, and for one in the stack, which knows it itself. */
    val origin: MacroLabelOrigin?,
)

/** Where a new supplement's label is from. The page sends it back as it was. */
@Serializable
data class MacroLabelOrigin(
    /** The label's own: "dsld:12345", or "custom:" and a UUID. */
    val id: String,
    /** As [MacroSupplementEditor.source]. */
    val source: String,
    /** The bottle's, as the stack keeps it: the next time it's scanned it's found by it. */
    val barcode: String?,
)

/** A line of the label. */
@Serializable
data class MacroLineDraft(
    val id: Int,
    val name: String,
    val amount: String,
    val unit: String,
)

@Serializable
data class MacroDoseDraft(
    val id: String,
    /** One of [MacroDoseTimes]. */
    val time: String,
    val count: Double,
    val days: MacroDoseDays,
)

/** The days a dose is due. */
@Serializable
data class MacroDoseDays(
    /** One of [MacroDoseDaysKinds]. */
    val kind: String,
    /** 1 for Monday to 7 for Sunday, for [MacroDoseDaysKinds.WEEKDAYS], and none for the rest. All seven come back as every day. */
    val weekdays: List<Int>,
    /** The day "every other day" counts from. Null when it's just been chosen: then it's today, and the answer has it. */
    val from: String?,
)

/** The kinds of [MacroDoseDays]. */
object MacroDoseDaysKinds {
    const val EVERY_DAY = "everyDay"
    const val WEEKDAYS = "weekdays"
    const val EVERY_OTHER_DAY = "everyOtherDay"
    const val TRAINING_DAYS = "trainingDays"
    const val REST_DAYS = "restDays"
}

/** What a button in the editor does to the draft it's sent with. */
@Serializable
data class MacroSupplementEdit(
    /** One of [MacroSupplementEdits]. */
    val kind: String,
    /** The dose that [MacroSupplementEdits.MORE] and [MacroSupplementEdits.LESS] are of. */
    val id: String?,
)

object MacroSupplementEdits {
    /** Another line of the label, which is the last. All of them are shown then. */
    const val ADD_LINE = "addLine"

    /** Another time of day. */
    const val ADD_TIME = "addTime"
    const val MORE = "more"
    const val LESS = "less"
}

@Serializable
data class MacroSupplementEditorScreen(
    /** Null when the supplement has gone: the editor closes. */
    val editor: MacroSupplementEditor?,
)

@Serializable
data class MacroSupplementEditor(
    val draft: MacroSupplementDraft,
    /** Where its label is from: "dsld" for the label database, "label" when it was read from one, else "custom". */
    val source: String,
    val canSave: Boolean,
    /** The units a serving is in, with the draft's own when that's another, and those of a line, whose own may be another too. */
    val units: List<String>,
    val lineUnits: List<String>,
    /** The times of day, by [MacroDoseTimes]. */
    val times: List<MacroChoice>,
    /** How many of the lines to show, from the first. */
    val shownLines: Int,
    /** What the lines count as, for those that say something. */
    val lineNotes: List<MacroLineNote>,
    /** Whether [MacroSupplementDraft.serving] is a number. It can't be saved without. */
    val servingReads: Boolean,
    val doses: List<MacroDoseRow>,
    /** Whether a dose goes by training or rest days, which has to be explained. */
    val usesTrainingDays: Boolean,
    /** What a serving counts for, as it would be saved: its calories, null for none, and its nutrients. With neither, it adds no numbers. */
    val kcal: Int?,
    val counted: List<MacroNutrientAmount>,
)

/** What's said under a line. */
@Serializable
data class MacroLineNote(
    /** The line's id. */
    val id: Int,
    /** One of [MacroLineNotes]. */
    val kind: String,
    /** What it counts as, for [MacroLineNotes.COUNTS]: "vitamin C". */
    val nutrient: String?,
    /** The same for [MacroLineNotes.CONVERTS], with how much: 25 µg of "vitamin D". */
    val amount: MacroNutrientAmount?,
)

/** The kinds of [MacroLineNote]. */
object MacroLineNotes {
    /** A nutrient, in the unit it's printed in. */
    const val COUNTS = "counts"
    const val CONVERTS = "converts"

    /** A part of omega-3. */
    const val OMEGA_3 = "omega3"

    /** The calories' protein, carbs, fat or sugar. */
    const val MACROS = "macros"

    /** Nothing that's tracked: it isn't kept. */
    const val UNTRACKED = "untracked"

    /** Its amount isn't a number, and the supplement can't be saved until it is. */
    const val UNREAD = "unread"
}

/** How much of a nutrient, by its name in a sentence: 25 µg, "vitamin D". */
@Serializable
data class MacroNutrientAmount(
    val amount: MacroQuantity,
    val name: String,
)

/** A dose of the draft, in words. */
@Serializable
data class MacroDoseRow(
    val id: String,
    /** "Morning". */
    val time: String,
    val serving: MacroServing,
    /** "Every day", "Mon, Thu". */
    val days: String,
    val canLess: Boolean,
    val canMore: Boolean,
)

@Serializable
data class MacroSupplementSave(
    /** As in [MacroAgainRequest]. */
    val action: String,
    val draft: MacroSupplementDraft,
)

/** Pauses one from the list, or takes it up again. */
@Serializable
data class MacroSupplementPause(
    /** As in [MacroAgainRequest]. */
    val action: String,
    val id: String,
    /** How it should be, and not "the other way": a tap sent twice is done once. */
    val paused: Boolean,
)

@Serializable
data class MacroSupplementRemove(
    /** As in [MacroAgainRequest]. */
    val action: String,
    val id: String,
)

/** The cut-back's sheet as it opens, with neither, or as it's been set up so far. Milligrams a day. */
@Serializable
data class MacroCaffeineRequest(
    val from: Int?,
    val goal: Int?,
)

/** The cut-back that runs, or one to start. */
@Serializable
data class MacroCaffeineScreen(
    val today: String,
    val revision: Long,
    val analysis: Long,
    val running: MacroCutBack?,
    /** What's had a day now, and the goal. Null while one runs. */
    val from: MacroStepped?,
    val goal: MacroStepped?,
    /** The last week's average, once three of its days are known. */
    val average: Int?,
    val canStart: Boolean,
    /** The plan these two make. Empty while one runs. */
    val weeks: List<MacroCutBackWeek>,
    /** After midnight. */
    val bedtimeMinutes: Int,
)

/** A number between − and +, with where each goes. Null at an end. */
@Serializable
data class MacroStepped(
    val value: Int,
    val less: Int?,
    val more: Int?,
)

@Serializable
data class MacroCutBack(
    val start: String,
    /** The most a day this week. */
    val thisWeek: Int,
    val goal: Int,
    /** The day the goal holds from. */
    val reaches: String,
)

@Serializable
data class MacroCutBackWeek(
    /** Its first day. */
    val day: String,
    val isThis: Boolean,
    val limit: Int,
)

/** Settings' Tracking: what's on, and what each is set to. */
@Serializable
data class MacroTracking(
    val today: String,
    val revision: Long,
    val analysis: Long,
    val supplements: Boolean,
    /** Everything that's kept, and whether all of it is paused. */
    val stackCount: Int,
    val allPaused: Boolean,
    val drinks: Boolean,
    /** Water a day. Null while drinks are off. */
    val water: MacroWaterTarget?,
    /** The most caffeine a day. Null while drinks are off, and while a cut-back says it. */
    val caffeineLimit: MacroStepped?,
    val mealTiming: Boolean,
    /** Whether a fast runs, which turning meal timing off ends. */
    val fasting: Boolean,
)

@Serializable
data class MacroWaterTarget(
    val volume: MacroQuantity,
    /** What − and + send back, in millilitres. Null at an end. */
    val less: Double?,
    val more: Double?,
)

/** One change of what's tracked, as it should be and never a turn of what it was. Only what goes with its kind is there. */
@Serializable
data class MacroTrackingChange(
    /** As in [MacroAgainRequest]. */
    val action: String,
    /** One of [MacroTrackingKinds]. */
    val kind: String,
    /** For the three that are on or off. */
    val on: Boolean?,
    /**
     * Millilitres for [MacroTrackingKinds.WATER], milligrams for [MacroTrackingKinds.CAFFEINE_LIMIT] and what a
     * [MacroTrackingKinds.CUT_BACK] starts from, minutes after midnight for [MacroTrackingKinds.BEDTIME].
     */
    val value: Double?,
    /** A [MacroTrackingKinds.CUT_BACK]'s. */
    val goal: Double?,
)

object MacroTrackingKinds {
    const val SUPPLEMENTS = "supplements"
    const val DRINKS = "drinks"
    const val MEAL_TIMING = "mealTiming"
    const val WATER = "water"
    const val CAFFEINE_LIMIT = "caffeineLimit"
    const val BEDTIME = "bedtime"
    const val CUT_BACK = "cutBack"
    const val STOP_CUT_BACK = "stopCutBack"
}
