package dev.svindland.stadig.lift.shared

/** What was done that Health Connect may have to hear of ([LiftAppModel.healthNews]). The rounds with it are the phone app's: a watch has none. */
enum class HealthNews {
    /** Something was saved, deleted or put back, and there can be something to save to Health Connect or to delete there. */
    WRITES,

    /** The records were restored or erased, and what had been read of Health Connect went with them. */
    READ_AGAIN,
}
