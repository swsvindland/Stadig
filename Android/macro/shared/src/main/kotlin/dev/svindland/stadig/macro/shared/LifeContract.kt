package dev.svindland.stadig.macro.shared

import kotlinx.serialization.Serializable

// The finish line and the life modes: the mirror of MacroCore's LifeContract.swift, held to it as MacroContract.kt is to
// MacroContract.swift. What a line can be set to and how a period's dates follow each other are Swift's; what each kind is for is said here.

/** The waist a managed cut runs to: Plan's row, and what the sheet opens on. */
@Serializable
data class MacroFinishLine(
    /** In [unit], to the half centimetre or the quarter inch: "82.5", with a point for its mark. */
    val waist: String,
    /** One of [MacroLengths]. */
    val unit: String,
    /** Whether that's the default, 0.46 of their height, rather than their own. */
    val isDefault: Boolean,
    /** The default, the same way. */
    val standard: String,
)

/** The units a waist is in, as they're written after it. */
object MacroLengths {
    const val CENTIMETRES = "cm"
    const val INCHES = "in"
}

/** The sheet as it opens, or after a key. */
@Serializable
data class MacroFinishLineRequest(
    /** What's in the field, as typed. Null as it opens. */
    val text: String?,
)

@Serializable
data class MacroFinishLineScreen(
    val line: MacroFinishLine,
    /** Whether what's typed is a waist a line can be set to. */
    val canSave: Boolean,
)

/** Sets the finish line to what's typed, or without [text], to the default again. */
@Serializable
data class MacroFinishLineSave(
    val action: String,
    val text: String?,
    /** The one it was typed in, one of [MacroLengths]: the person's can have changed from it since. */
    val unit: String,
)

/** A period that isn't over: a row on Plan. */
@Serializable
data class MacroLifeRow(
    val id: String,
    /** One of [MacroLifeKinds]. */
    val kind: String,
    /** What the kind is called. */
    val label: String,
    /** Its last day. Null for one that runs until it's better. */
    val end: String?,
)

/** What a period is of. */
object MacroLifeKinds {
    const val VACATION = "vacation"
    const val CRUNCH = "crunch"

    /** Stadig Lift's to start, and listed here like the rest. */
    const val INJURY = "injury"
    const val ILLNESS = "illness"
}

/** What can be started here. */
object MacroLifeChoices {
    const val VACATION = "vacation"
    const val ILL = "ill"
    const val CRUNCH = "crunch"
}

/** A period as its sheet has it. */
@Serializable
data class MacroLifeDraft(
    val id: String,
    /** The one of [MacroLifeChoices] it's started as. Null for one that was there when the sheet opened. */
    val choice: String?,
    val start: String,
    /** The end it has. Kept while it's open-ended, for the switch to bring back; the picker shows [MacroLifeScreen.until]. */
    val end: String?,
    /** "Until it's better": false for a kind that can't be. */
    val openEnded: Boolean,
)

/** The sheet as it opens, on a period that's there ([id]) or a new one ([choice], of [MacroLifeChoices]), or with a [draft] that was changed. */
@Serializable
data class MacroLifeRequest(
    val id: String?,
    val choice: String?,
    val draft: MacroLifeDraft?,
    /** The date in the draft that was just picked, one of [MacroLifeDates], for the other to give way. */
    val moved: String?,
)

/** The two dates of a period. */
object MacroLifeDates {
    const val START = "start"
    const val END = "end"
}

@Serializable
data class MacroLifeAnswer(
    /** Null when the period has gone: the sheet closes. */
    val screen: MacroLifeScreen?,
)

@Serializable
data class MacroLifeScreen(
    val draft: MacroLifeDraft,
    /** One of [MacroLifeKinds]. */
    val kind: String,
    val label: String,
    /** Not saved yet: nothing to end or delete. */
    val isNew: Boolean,
    /** Whether "Until it's better" is asked. */
    val allowsOpenEnd: Boolean,
    /** The end the picker shows while it isn't open-ended, never before the start. */
    val until: String,
    val canSave: Boolean,
    /** Whether it has begun, so that today can be its last day. */
    val canEndToday: Boolean,
)

/** Saves the period in the sheet, or ends or deletes it. */
@Serializable
data class MacroLifeSave(
    val action: String,
    /** One of [MacroLifeSaves]. */
    val kind: String,
    val draft: MacroLifeDraft,
)

/** What a [MacroLifeSave] does. */
object MacroLifeSaves {
    const val SAVE = "save"
    const val END_TODAY = "endToday"
    const val DELETE = "delete"
}
