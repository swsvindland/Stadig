package dev.svindland.stadig.macro.shared

/** The finish line and the life modes as MacroCore's tests write them: the golden files' own. */
object LifeFixtures {
    private const val ID = "0C1F6A92-7B1E-4E0B-8E57-3D3B1C6E9A21"

    val DEFAULT = MacroFinishLine(waist = "83", unit = MacroLengths.CENTIMETRES, isDefault = true, standard = "83")
    val OWN = DEFAULT.copy(waist = "86", isDefault = false)

    /** `macro-finish-line.json`, `macro-finish-line-refused.json`, `macro-finish-line-request.json` and `macro-finish-line-save.json`. */
    val LINE = MacroFinishLineScreen(DEFAULT, canSave = true)
    val REFUSED = MacroFinishLineScreen(OWN, canSave = false)
    val TYPED = MacroFinishLineRequest("32,75")
    val SET = MacroFinishLineSave(ID, "32,75", MacroLengths.INCHES)

    /** `macro-life-new.json`: a vacation as it's started on Monday, December 14, 2026. */
    val VACATION =
        MacroLifeScreen(
            draft =
                MacroLifeDraft(
                    ID,
                    MacroLifeChoices.VACATION,
                    start = "2026-12-14",
                    end = "2026-12-20",
                    openEnded = false,
                ),
            kind = MacroLifeKinds.VACATION,
            label = "Vacation",
            isNew = true,
            allowsOpenEnd = false,
            until = "2026-12-20",
            canSave = true,
            canEndToday = false,
        )

    /** `macro-life-ill.json`: an illness since the Saturday before. */
    val ILL =
        MacroLifeScreen(
            draft = MacroLifeDraft(ID, choice = null, start = "2026-12-12", end = null, openEnded = true),
            kind = MacroLifeKinds.ILLNESS,
            label = "Illness",
            isNew = false,
            allowsOpenEnd = true,
            until = "2026-12-18",
            canSave = true,
            canEndToday = true,
        )

    /** `macro-life-request.json` and `macro-life-save.json`. */
    val MOVED = MacroLifeRequest(ID, MacroLifeChoices.VACATION, VACATION.draft, MacroLifeDates.START)
    val ENDED = MacroLifeSave(ID, MacroLifeSaves.END_TODAY, VACATION.draft)
}
