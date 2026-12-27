import BridgeSupport
import Foundation
import LiftEngine
import SystemCore

extension LiftApp {
    /// What the next session's widget shows, as `BridgeJSON` of a `WidgetScreen`: today's session, or the next training day's, from the
    /// plan Today shows, and what it reads on the days to come. Asking is as `todayJSON` says.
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
            let reading = WidgetReading(NextSessionDay(nil, on: today), from: today, minutes: nil, done: 0)
            self.init(card: WidgetCard(title: nil, badge: nil, exercises: [], planned: 0, readings: [reading]))
            return
        }
        self.init(card: WidgetCard(card, today: today))
    }
}

extension WidgetCard {
    fileprivate init(_ card: NextSessionCard, today: Day) {
        self.init(
            title: card.title, badge: card.badge.map(WidgetBadge.init), exercises: card.exercises, planned: card.planned,
            readings: NextSessionDay.changes(day: card.day, weekStart: card.weekStart, from: today).map { from in
                WidgetReading(
                    NextSessionDay(card.day, on: from), from: from, minutes: card.minutes,
                    done: NextSessionDay.weekStands(card.weekStart, on: from) ? card.done : 0)
            })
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
    fileprivate init(_ day: NextSessionDay, from: Day, minutes: Int?, done: Int) {
        switch day {
        case .today: self.init(from: from.iso, day: "today", weekday: nil, minutes: minutes, done: done)
        case .next(let session):
            self.init(from: from.iso, day: "next", weekday: session.weekday.rawValue, minutes: minutes, done: done)
        case .upNext: self.init(from: from.iso, day: "upNext", weekday: nil, minutes: minutes, done: done)
        case .past: self.init(from: from.iso, day: "past", weekday: nil, minutes: nil, done: done)
        }
    }
}
