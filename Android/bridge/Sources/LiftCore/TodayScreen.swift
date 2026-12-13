import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore

// Stadig Lift's Today as Kotlin receives it: `BridgeJSON` of these values, decoded into `:lift:shared`'s
// `TodayContract.kt`, which mirrors them field for field. Internal, so jextract makes no Java for them;
// `today-screen.json` and `today-screen-empty.json` in `Android/bridge/Contract` hold the two sides to one shape
// (ContractTests says how to change it). The facts come from LiftEngine's `HeroFacts`, `ThisWeek.days` and `DayNote`;
// the sentences made of them are Kotlin's (`TodayText`), as iOS's `HeroLine` words the same facts. A fact with nothing to
// show is left out, so Kotlin repeats no test of its own.

/// What Today shows for one moment: the date, the week, today's session and the line under it.
struct TodayScreen: Codable, Equatable {
    /// Today in the zone the call named, as "2026-12-12".
    var today: String
    /// Monday to Sunday of today's week.
    var week: [WeekDayView]
    /// Nil without a block.
    var session: TodaySession?
    var note: TodayNote?
    /// Whether there's a block to plan a session from: false before onboarding.
    var hasBlock: Bool
    /// A session in progress: Today shows it and its Resume, not a plan (and no `session`, `note` or `shortOnTime`).
    var live: TodayLive?
    /// "Short on time?": the lengths shorter than the block's own (`SessionLength.shortOnTime`), and the one picked. Empty when
    /// there's no session to start.
    var shortOnTime: [Int]
    /// The length picked, echoed; nil for the block's own.
    var minutes: Int?
}

/// The session in progress as the hero says it.
struct TodayLive: Codable, Equatable {
    var title: String
    /// `LiveSession.percentDone`.
    var percentDone: Int
}

/// One day of the week strip.
struct WeekDayView: Codable, Equatable {
    /// "2026-10-19".
    var day: String
    var trained: Bool
    var planned: Bool
    var isToday: Bool
}

/// Today's session as the hero says it.
struct TodaySession: Codable, Equatable {
    var title: String
    /// `SessionPlan.estimatedMinutes`.
    var minutes: Int
    /// Nil when today isn't a training day for it ("Next session").
    var sessionIndex: Int?
    var sessionCount: Int
    /// "assessment", "deload" or "week" (with `blockWeek`); nil when the plan sits in no stage.
    var stage: String?
    /// 1-based, with the stage "week".
    var blockWeek: Int?
    var checkIn: Bool
    /// The first lifts by name, lowercased.
    var liftNames: [String]
    var moreLifts: Int
    var exerciseCount: Int
    var sets: Int
    /// Nil when the session offers none.
    var mobilityMinutes: Int?
    /// The room the session ends with, lowercased, and its minutes where it has them: both nil without one.
    var heatName: String?
    var heatMinutes: Int?
}

/// The one line under the hero, when the day needs it.
struct TodayNote: Codable, Equatable {
    /// "restDay" (with `nextDay`), "nothingExpected" or "plan" (with `text`).
    var kind: String
    var nextDay: String?
    var text: String?
}

extension TodayScreen {
    /// Today for `state` on `today`: the week from the sessions and the training days, and, with a block, the plan the
    /// snapshot makes for it, fitted to `minutes` when one is picked. With a session in progress (`live`) it is that, not a plan,
    /// as iOS's hero shows it.
    init(_ state: LiftApp.ReadState, today: Day, minutes: Int?, live: LiveSession?) {
        let trainingDays = state.profile?.schedule.trainingDays ?? []
        let week = ThisWeek.days(sessions: state.sessions, trainingDays: trainingDays, today: today).map(WeekDayView.init)
        // A session in progress is what Today shows, planned for or not: iOS plans nothing while one runs.
        if let live {
            self.init(
                today: today.iso, week: week, session: nil, note: nil, hasBlock: state.analysis?.next != nil, live: TodayLive(live),
                shortOnTime: [], minutes: minutes)
            return
        }
        guard let snapshot = state.snapshot, let analysis = state.analysis, let next = analysis.next, let plan = snapshot.plan(minutes: minutes)
        else {
            self.init(today: today.iso, week: week, session: nil, note: nil, hasBlock: false, live: nil, shortOnTime: [], minutes: minutes)
            return
        }
        self.init(
            today: today.iso, week: week, session: TodaySession(plan: plan, next: next, catalog: snapshot.catalog),
            note: DayNote.note(plan: plan, next: next, life: analysis.life).map(TodayNote.init), hasBlock: true, live: nil,
            shortOnTime: SessionLength.shortOnTime(budget: next.mesocycle.minutesPerSession, picked: minutes), minutes: minutes)
    }
}

extension TodayLive {
    init(_ live: LiveSession) {
        self.init(title: live.plan.title, percentDone: live.percentDone)
    }
}

extension WeekDayView {
    init(_ entry: WeekStripEntry) {
        self.init(day: entry.day.iso, trained: entry.trained, planned: entry.planned, isToday: entry.isToday)
    }
}

extension TodaySession {
    init(plan: SessionPlan, next: NextSession, catalog: ExerciseCatalog) {
        let eyebrow = HeroFacts.eyebrow(plan: plan, next: next)
        let contents = HeroFacts.contents(plan: plan, catalog: catalog)
        let extras = HeroFacts.extras(plan: plan, catalog: catalog)
        let stage: String?
        var blockWeek: Int?
        switch eyebrow.stage {
        case .assessment: stage = "assessment"
        case .deload: stage = "deload"
        case .week(let week):
            stage = "week"
            blockWeek = week
        case nil: stage = nil
        }
        self.init(
            title: plan.title, minutes: plan.estimatedMinutes, sessionIndex: eyebrow.sessionIndex, sessionCount: eyebrow.sessionCount,
            stage: stage, blockWeek: blockWeek, checkIn: eyebrow.checkIn, liftNames: contents.liftNames, moreLifts: contents.moreLifts,
            exerciseCount: contents.exerciseCount, sets: contents.sets, mobilityMinutes: extras.mobilityMinutes, heatName: extras.heat?.name,
            heatMinutes: extras.heat?.minutes)
    }
}

extension TodayNote {
    init(_ note: DayNote) {
        switch note {
        case .restDay(let next): self.init(kind: "restDay", nextDay: next.iso, text: nil)
        case .nothingExpected: self.init(kind: "nothingExpected", nextDay: nil, text: nil)
        case .plan(let text): self.init(kind: "plan", nextDay: nil, text: text)
        }
    }
}
