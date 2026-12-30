import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore
import UserNotifications
import WidgetKit

#if os(iOS)
import UIKit
#endif

/// Keeps the widgets' snapshot current.
enum WidgetBridge {
    @MainActor
    static func update(_ model: AppModel) {
        guard let snapshot = snapshot(for: model), let url = model.widgetURL else { return }
        if snapshot.save(to: url), url == WidgetSnapshot.appGroupURL { WidgetCenter.shared.reloadAllTimelines() }
    }

    /// What the widgets show for the model as it stands: nil before setup, when there's nothing to say.
    @MainActor
    static func snapshot(for model: AppModel) -> WidgetSnapshot? {
        guard let analysis = model.analysis else { return nil }
        guard let next = analysis.next,
            let card = NextSessionCard(
                analysis: analysis, plan: model.plan(),
                minutesWithoutPlan: model.inSessionOrder(next.day, minutes: next.mesocycle.minutesPerSession).minutes, catalog: model.catalog,
                today: model.today)
        else { return .empty }
        return WidgetSnapshot(
            title: card.title, detail: detail(card.day, today: model.today), exercises: card.exercises, doneThisWeek: card.done,
            plannedThisWeek: card.planned, minutes: card.minutes, badge: card.badge.map(words), day: card.day, isAway: card.isAway,
            weekStart: card.weekStart)
    }

    private static func detail(_ day: Day?, today: Day) -> String {
        switch NextSessionDay(day, on: today) {
        case .today: "Today"
        case .next(let day): "Next: \(Format.day(day, style: .dateTime.weekday(.wide)))"
        // The next session's day is never behind the day it's worked out on.
        case .upNext, .past: "Up next"
        }
    }

    private static func words(_ badge: NextSessionCard.Badge) -> String {
        switch badge {
        case .deload: "Deload"
        case .assessment(let week): "Assessment week \(week)"
        case .life(let mode): mode.label
        }
    }
}

/// A local notification when rest ends with the phone in a pocket.
@MainActor
final class RestAlerts {
    static let shared = RestAlerts()
    private let id = "rest-over"
    private var asked = false

    func requestPermission() {
        // Tests and UI tests: no permission prompts.
        guard !asked, !LaunchOptions.current.isQuiet else { return }
        asked = true
        Task { _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) }
    }

    /// The notification centre's calls, in order and off the main thread. Removing a request waits on
    /// the centre's one connection, behind a permission prompt still being asked: on the main thread
    /// that froze the app, and before its first frame the prompt never showed to be answered.
    private let queue = DispatchQueue(label: "dev.svindland.stadig.lift.rest-alerts")

    func schedule(for rest: RestState?, catalog: ExerciseCatalog, session: LiveSession) {
        // Never asked under tests, so nothing to show.
        guard !LaunchOptions.current.isQuiet else { return }
        let id = id
        let endsAt = rest.map(\.endsAt)
        let next = session.current.map { catalog.resolve(session.items[$0.item].exerciseID).name }
        queue.async {
            let center = UNUserNotificationCenter.current()
            center.removePendingNotificationRequests(withIdentifiers: [id])
            guard let endsAt, endsAt > Date() else { return }
            let content = UNMutableNotificationContent()
            content.title = "Rest's up"
            if let next { content.body = "Next: \(next)" }
            content.sound = .default
            content.interruptionLevel = .timeSensitive
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, endsAt.timeIntervalSinceNow), repeats: false)
            center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
        }
    }

    func cancel() {
        guard !LaunchOptions.current.isQuiet else { return }
        let id = id
        queue.async { UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id]) }
    }

    /// Heart rate came back down before the timer: rest's over now, with a tap to say so.
    func heartRateRecovered() {
        guard !LaunchOptions.current.isQuiet else { return }
        #if os(iOS)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        #endif
        let id = id
        queue.async {
            let content = UNMutableNotificationContent()
            content.title = "Heart rate's back down"
            content.body = "Ready for the next set."
            content.sound = .default
            content.interruptionLevel = .timeSensitive
            UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
        }
    }
}
