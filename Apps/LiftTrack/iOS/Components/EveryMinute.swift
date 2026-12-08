import SwiftUI

/// What changes by the minute on a page that scrolls or beside one (a fast's time, the time since a
/// meal, the week desk's now line, the session tape's start times, the clock in the mobility
/// question), drawn again each minute from a clock kept in state: on the clock's minute, or every
/// minute from `start` where the time counts from one. The same file in both apps: change both.
///
/// Not `TimelineView`: on a page that scrolls, one has SwiftUI update the page on every frame of a
/// scroll, since each frame's time reaches it, though what it shows changes once a minute. Stadig
/// Macro's last-meal tile was half Today's main-thread work while it scrolled (the phone dropped
/// frames and Vision Pro's window stuttered), and Stadig Lift's session tape a third of the iPad
/// scoreboard's. A clock in state changes the page once.
struct EveryMinute<Content: View>: View {
    let start: Date?
    let content: (Date) -> Content
    @Environment(\.scenePhase) private var scenePhase
    @State private var now: Date

    init(from start: Date? = nil, @ViewBuilder content: @escaping (Date) -> Content) {
        self.start = start
        self.content = content
        _now = State(initialValue: Self.minute(at: Date(), from: start))
    }

    var body: some View {
        content(now)
            .task(id: start) {
                while true {
                    now = Self.minute(at: Date(), from: start)
                    do {
                        try await Task.sleep(for: .seconds(now.addingTimeInterval(60).timeIntervalSinceNow))
                    } catch {
                        return  // Gone from the page, or a new start: that clock carries on.
                    }
                }
            }
            // Back from the background the time is now's at once, not up to a minute on.
            .onChange(of: scenePhase) { _, phase in if phase == .active { now = Self.minute(at: Date(), from: start) } }
    }

    /// The minute `date` is in, which is what the page is handed, as `TimelineView`'s schedules
    /// hand theirs: the clock's (whole minutes since the reference date fall on the clock's in every
    /// time zone), or the last whole number of minutes from `start`. The minute, not the moment the
    /// clock woke a little after it, so a fast's 12 h 34 m and its 11 h 26 m to go make its 24 h.
    static func minute(at date: Date, from start: Date?) -> Date {
        let origin = start ?? Date(timeIntervalSinceReferenceDate: 0)
        return origin.addingTimeInterval((date.timeIntervalSince(origin) / 60).rounded(.down) * 60)
    }
}
