package dev.svindland.stadig.macro.shared

/** The targets sheet as MacroCore's tests write it: the golden files' own, and a sheet to start a test from. */
object TargetsFixtures {
    val COACH = MacroTargetNumbers(kcal = 2_100.0, protein = 180.0, carbs = 210.0, fat = 60.0)

    /** `macro-targets-request.json`: a step from what's typed, in setup. */
    val TYPING =
        MacroTargetsRequest(
            setup = OnboardingFixtures.ANSWERS,
            draft =
                MacroTargetsDraft(
                    MacroTargetNumbers(kcal = 2_460.0, protein = 180.0, carbs = 285.0, fat = 67.0),
                    base = COACH,
                    field = MacroTargetFields.KCAL,
                    text = "2460",
                ),
            edit = MacroTargetsEdit(MacroTargetsEdits.NUDGE, MacroTargetFields.PROTEIN, text = "178", direction = -1),
        )

    /** `macro-targets-save.json`. */
    val SAVE = MacroTargetsSave("0C1F6A92-7B1E-4E0B-8E57-3D3B1C6E9A21", COACH)

    /** Over a plan's 2,150 kcal, with the person's own not on. */
    val OPENED =
        MacroTargetsScreen(
            draft =
                MacroTargetsDraft(
                    MacroTargetNumbers(kcal = 2_150.0, protein = 165.0, carbs = 220.0, fat = 68.0),
                    base = null,
                    field = null,
                    text = null,
                ),
            fields =
                listOf(
                    MacroTargetsField(MacroTargetFields.KCAL, amount = 2_150, share = null, percent = null),
                    MacroTargetsField(MacroTargetFields.PROTEIN, amount = 165, share = 0.307, percent = 31),
                    MacroTargetsField(MacroTargetFields.CARBS, amount = 220, share = 0.409, percent = 41),
                    MacroTargetsField(MacroTargetFields.FAT, amount = 68, share = 0.284, percent = 28),
                ),
            problem = null,
            reference = MacroWholeTargets(kcal = 2_150, protein = 165, carbs = 220, fat = 68),
            source = MacroTargetSources.PLAN,
            gap = 0,
            canStartFrom = false,
            canSave = true,
            canGoBack = false,
        )

    /** `macro-targets.json`: the person's own, with other calories typed over the plan's. */
    val TYPED =
        MacroTargetsScreen(
            draft =
                MacroTargetsDraft(
                    MacroTargetNumbers(kcal = 2_400.0, protein = 180.0, carbs = 256.0, fat = 73.0),
                    base = COACH,
                    field = MacroTargetFields.KCAL,
                    text = "2400",
                ),
            fields =
                listOf(
                    MacroTargetsField(MacroTargetFields.KCAL, amount = 2_400, share = null, percent = null),
                    MacroTargetsField(MacroTargetFields.PROTEIN, amount = 180, share = 0.299875052061641, percent = 30),
                    MacroTargetsField(MacroTargetFields.CARBS, amount = 256, share = 0.42648896293211164, percent = 43),
                    MacroTargetsField(MacroTargetFields.FAT, amount = 73, share = 0.2736359850062474, percent = 27),
                ),
            problem = null,
            reference = MacroWholeTargets(kcal = 2_160, protein = 160, carbs = 235, fat = 65),
            source = MacroTargetSources.PLAN,
            gap = 240,
            canStartFrom = true,
            canSave = true,
            canGoBack = true,
        )

    /** `macro-targets-refused.json`: too few to save. */
    val REFUSED =
        MacroTargetsScreen(
            draft =
                MacroTargetsDraft(
                    MacroTargetNumbers(kcal = 900.0, protein = 180.0, carbs = 27.0, fat = 8.0),
                    base = COACH,
                    field = MacroTargetFields.KCAL,
                    text = "900",
                ),
            fields =
                listOf(
                    MacroTargetsField(MacroTargetFields.KCAL, amount = 900, share = null, percent = null),
                    MacroTargetsField(MacroTargetFields.PROTEIN, amount = 180, share = 0.8, percent = 80),
                    MacroTargetsField(MacroTargetFields.CARBS, amount = 27, share = 0.12, percent = 12),
                    MacroTargetsField(MacroTargetFields.FAT, amount = 8, share = 0.08, percent = 8),
                ),
            problem = "At least 1,000 kcal a day.",
            reference = MacroWholeTargets(kcal = 2_160, protein = 160, carbs = 235, fat = 65),
            source = MacroTargetSources.PLAN,
            gap = -1_260,
            canStartFrom = true,
            canSave = false,
            canGoBack = true,
        )

    /** `macro-targets-setup.json`: as setup opens it, on the formula's. */
    val SETUP =
        MacroTargetsScreen(
            draft =
                MacroTargetsDraft(
                    MacroTargetNumbers(kcal = 2_670.0, protein = 150.0, carbs = 340.0, fat = 80.0),
                    base = null,
                    field = null,
                    text = null,
                ),
            fields =
                listOf(
                    MacroTargetsField(MacroTargetFields.KCAL, amount = 2_670, share = null, percent = null),
                    MacroTargetsField(
                        MacroTargetFields.PROTEIN,
                        amount = 150,
                        share = 0.22388059701492538,
                        percent = 22,
                    ),
                    MacroTargetsField(MacroTargetFields.CARBS, amount = 340, share = 0.5074626865671642, percent = 51),
                    MacroTargetsField(MacroTargetFields.FAT, amount = 80, share = 0.26865671641791045, percent = 27),
                ),
            problem = null,
            reference = MacroWholeTargets(kcal = 2_670, protein = 150, carbs = 340, fat = 80),
            source = MacroTargetSources.STARTING_POINT,
            gap = 0,
            canStartFrom = false,
            canSave = true,
            canGoBack = false,
        )
}
