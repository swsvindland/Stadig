import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore

#if os(iOS)
import ActivityKit

/// Keeps the session's Live Activity in step with the live session.
@MainActor
enum LiveActivityBridge {
    private static var started = false
    private static var lastState: SessionActivityAttributes.ContentState?

    /// Tests and UI tests start no Live Activity: it would outlive the test on the Lock Screen.
    private static var enabled: Bool { !LaunchOptions.current.isQuiet }

    static func update(_ session: LiveSession?, catalog: ExerciseCatalog, unit: WeightUnit) {
        guard enabled, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        guard let session, !session.isComplete else {
            end()
            return
        }
        let state = content(session, catalog: catalog, unit: unit)
        guard state != lastState else { return }
        lastState = state
        let content = ActivityContent(state: state, staleDate: state.restEndsAt?.addingTimeInterval(600))
        if started {
            // Activities aren't Sendable; update them from outside the main actor.
            Task.detached {
                for activity in Activity<SessionActivityAttributes>.activities { await activity.update(content) }
            }
        } else {
            started = (try? Activity.request(attributes: SessionActivityAttributes(title: session.plan.title), content: content)) != nil
        }
    }

    /// After a relaunch: adopt an activity left running, or end it when the session is gone.
    static func resume(_ session: LiveSession?, catalog: ExerciseCatalog, unit: WeightUnit) {
        guard enabled else { return }
        started = !Activity<SessionActivityAttributes>.activities.isEmpty
        if session == nil { end() } else { update(session, catalog: catalog, unit: unit) }
    }

    static func end() {
        guard started else { return }
        started = false
        lastState = nil
        Task.detached {
            for activity in Activity<SessionActivityAttributes>.activities { await activity.end(nil, dismissalPolicy: .immediate) }
        }
    }

    /// What the Lock Screen shows for the session: the exercise, the set ("Warm-up", "Set 2 of 3", "Fast 1 of 2",
    /// "Drop set · set 2 of 2") with its target, or what a cardio piece asks for, and the rest while it runs. A
    /// rest-pause or drop set's target is its first set: the widget sets it large, where the parts don't fit, and the
    /// style is in the label, first, so a narrow line cuts the count rather than the style.
    static func content(_ session: LiveSession, catalog: ExerciseCatalog, unit: WeightUnit, now: Date = Date())
        -> SessionActivityAttributes.ContentState
    {
        var exercise = "Finish session"
        var detail = ""
        var short: String?
        if let current = session.current {
            let item = session.items[current.item]
            let e = catalog.resolve(item.exerciseID)
            exercise = e.name
            let set = item.sets[current.set]
            let place = SetPosition(current.set, in: item.sets)
            let label =
                place.isWarmup
                ? "Warm-up" : set.prescription.style.map { "\($0.label) · set \(place.number) of \(place.count)" } ?? place.title
            detail = item.upNow ?? "\(label) · \(Format.firstSet(set.prescription, exercise: e, unit: unit))"
            short = item.cardioPlan?.shortest
        }
        let rest = session.rest.flatMap { $0.endsAt > now ? $0 : nil }
        return SessionActivityAttributes.ContentState(
            exercise: exercise, detail: detail, short: short, restEndsAt: rest?.endsAt, restStartedAt: rest?.started,
            message: rest == nil ? nil : session.nextSetMessage, progress: session.progress)
    }
}
#else
/// Live Activities are the iPhone's (and the iPad's) Lock Screen: the Mac shows the session in a
/// window of its own and Vision Pro in the app's window, so there's nothing to keep in step.
@MainActor
enum LiveActivityBridge {
    static func update(_ session: LiveSession?, catalog: ExerciseCatalog, unit: WeightUnit) {}
    static func resume(_ session: LiveSession?, catalog: ExerciseCatalog, unit: WeightUnit) {}
    static func end() {}
}
#endif
