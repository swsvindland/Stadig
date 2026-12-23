import Foundation

/// What the person has done at the sauna's thermometer so far, for the exercise in front: the reading they set, when they started the
/// timer and when they tapped Done. Glue state only, in memory like the dock's draft: every step, every minute and every sentence is
/// `HeatEntry`'s (P79), and the log is `LiveSession.logHeat`'s. A new exercise in front starts it again.
struct HeatDraft: Equatable {
    var itemID: UUID
    /// Nil until the thermometer is read: the plan's reading stands in.
    var temperatureC: Double?
    var started: Date?
    /// When Done was first tapped, which a refused reading holds (`LiftApp.Refusals`).
    var doneAt: Date?
    var finished: Date?

    init(itemID: UUID) {
        self.itemID = itemID
    }
}
