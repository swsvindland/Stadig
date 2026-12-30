package dev.svindland.stadig.macro.shared

/** A backup made and restored, and the CSV files, as the contract's files have them. */
object DataFixtures {
    val MADE =
        MacroBackupMade(
            path = "/cache/share/backup/Stadig Macro 2026-12-14.macrobackup",
            name = "Stadig Macro 2026-12-14.macrobackup",
            bytes = 1_048_576,
            records = 412,
        )

    val RESTORED =
        MacroRestoreAnswer(
            refused = null,
            records = 412,
            status =
                MacroAppStatus(
                    onboarded = true,
                    revision = 8,
                    analysis = 3,
                    today = "2026-12-14",
                    supplements = false,
                ),
        )

    val REFUSED =
        MacroRestoreAnswer(
            refused = "This backup is from Stadig Lift. Restore it there.",
            records = 0,
            status =
                MacroAppStatus(
                    onboarded = false,
                    revision = 0,
                    analysis = 1,
                    today = "2026-12-14",
                    supplements = false,
                ),
        )

    val UNREAD = MacroRestoreAnswer(refused = null, records = 412, status = null)

    val CSV =
        MacroCSVMade(
            listOf(
                MacroCSVFile("diary.csv", "/cache/share/Stadig Macro Export 2026-12-14/diary.csv"),
                MacroCSVFile("weight.csv", "/cache/share/Stadig Macro Export 2026-12-14/weight.csv"),
            ),
        )
}
