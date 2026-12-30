import ExerciseLibrary
import Foundation
import SystemCore

/// What a session says outside the app's window, on the Lock Screen or in a notification: what's in front of the person, before any words.
/// The rest, its message and the progress are the session's own (`activeRest`, `nextSetMessage`, `progress`).
public struct SessionGlance: Equatable, Sendable {
    /// What's up, as it's named there.
    public enum Up: Equatable, Sendable {
        /// Which set it is, its style, and its target: its first set alone. It's set large, where a rest-pause or drop set's parts don't
        /// fit, and the style is said beside it.
        case set(SetPosition, SetStyle?, SetLineFacts)
        /// What a cardio piece asks for, which is read there on the machine.
        case words(String)
        case mobilityTest
    }

    /// The exercise in front of the person; nil, as its name and what's up are, with every set done or skipped.
    public var exerciseID: String?
    public var name: String?
    public var up: Up?
    /// A cardio piece in a word or two, where there's no room for more.
    public var short: String?
    /// When the session is left for good, if nothing more is done in it.
    public var openUntil: Date

    public init(_ session: LiveSession, catalog: ExerciseCatalog, unit: WeightUnit) {
        openUntil = session.updatedAt.addingTimeInterval(LiveSessionFile.restoreWindow)
        guard let current = session.current else { return }
        let item = session.items[current.item]
        let exercise = catalog.resolve(item.exerciseID)
        exerciseID = item.exerciseID
        name = exercise.name
        short = item.cardioPlan?.shortest
        if item.mobilityTest != nil {
            up = .mobilityTest
        } else if let words = item.upNow {
            up = .words(words)
        } else {
            let set = item.sets[current.set].prescription
            up = .set(SetPosition(current.set, in: item.sets), set.style, .firstSet(set, exercise: exercise, unit: unit))
        }
    }
}
