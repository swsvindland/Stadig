import BridgeSupport
import Foundation
import LiftEngine
import SystemCore

extension LiftApp {
    /// What the next session's widget shows, as `BridgeJSON` of a `WidgetScreen`: today's session, or the next training day's, from the
    /// plan Today shows, and what it reads on the days around today. Its title is the day's own name, with nothing on it of a deload or a
    /// minimum dose, since it's read on other days too. Asking is as `todayJSON` says.
    public func widgetJSON(nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        try restoreLive(moment)
        return BridgeJSON.string(WidgetScreen(try current(moment), today: moment.today))
    }
}

extension WidgetScreen {
    fileprivate init(_ state: LiftApp.ReadState, today: Day) {
        guard let analysis = state.analysis, let snapshot = state.snapshot else {
            self.init(card: nil)
            return
        }
        guard let next = analysis.next,
            let card = NextSessionCard(
                analysis: analysis, plan: snapshot.plan(),
                minutesWithoutPlan: snapshot.shown(next.day, minutes: next.mesocycle.minutesPerSession).minutes, catalog: snapshot.catalog,
                today: today)
        else {
            let reading = WidgetReading(from: today.iso, day: "upNext", weekday: nil, badge: nil, minutes: nil, done: 0)
            self.init(card: WidgetCard(title: nil, exercises: [], planned: 0, readings: [reading]))
            return
        }
        let readings = card.readings(mesocycles: state.mesocycles, sessions: state.sessions, lifeModes: state.lifeModes, today: today)
        self.init(
            card: WidgetCard(title: card.name, exercises: card.exercises, planned: card.planned, readings: readings.map(WidgetReading.init)))
    }
}

extension WidgetBadge {
    fileprivate init(_ badge: NextSessionCard.Badge) {
        switch badge {
        case .deload: self.init(kind: "deload", week: nil, label: nil)
        case .assessment(let week): self.init(kind: "assessment", week: week, label: nil)
        case .life(let mode): self.init(kind: "life", week: nil, label: mode.label)
        }
    }
}

extension WidgetReading {
    fileprivate init(_ reading: NextSessionCard.Reading) {
        let (day, weekday): (String, Weekday?) =
            switch reading.day {
            case .today: ("today", nil)
            case .next(let session): ("next", session.weekday)
            case .upNext: ("upNext", nil)
            case .past: ("past", nil)
            }
        self.init(
            from: reading.from.iso, day: day, weekday: weekday?.rawValue, badge: reading.badge.map(WidgetBadge.init), minutes: reading.minutes,
            done: reading.done)
    }
}
