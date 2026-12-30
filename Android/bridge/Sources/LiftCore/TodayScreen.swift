import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore

// Stadig Lift's Today as Kotlin receives it: `BridgeJSON` of these values, decoded into `:lift:shared`'s
// `TodayContract.kt`, which mirrors them field for field. Internal, so jextract makes no Java for them;
// `today-screen.json`, `today-screen-empty.json` and `today-request.json` in `Android/bridge/Contract` hold the two sides to one
// shape (ContractTests says how to change it). The facts come from LiftEngine's `HeroFacts`, `ThisWeek.days`, `DayNote` and
// `TodayRows`, its analysis and SystemCore's `StatsBoard`; the sentences made of them are Kotlin's (`TodayText`), as iOS's
// `HeroLine` words the same facts, and a sentence the engine writes (a next step, a quest, what the assessment has learned)
// crosses as it is. A fact with nothing to show is left out, so Kotlin repeats no test of its own.

/// What Today shows for one moment: the date, the week, today's session and the line under it, and the rows below.
struct TodayScreen: Codable, Equatable {
    /// Today in the zone the call named, as "2026-12-12".
    var today: String
    /// Monday to Sunday of today's week.
    var week: [WeekDayView]
    /// The life modes in force today, in order: a banner each.
    var banners: [LifeModeBannerView]
    /// The first week back after a vacation or an illness: a banner of its own, after the others.
    var reentry: Bool
    /// Nil without a block.
    var session: TodaySession?
    var note: TodayNote?
    /// Whether there's a block to plan a session from: false before onboarding.
    var hasBlock: Bool
    /// A session in progress: Today shows it and its Resume, not a plan (and no `session`, `note` or `shortOnTime`). The rows
    /// below stay as they are, except what a plan says: the assessment's note and what moved out of the session.
    var live: TodayLive?
    /// "Short on time?": the lengths shorter than the block's own (`SessionLength.shortOnTime`), and the one picked. Empty when
    /// there's no session to start.
    var shortOnTime: [Int]
    /// The length picked, echoed; nil for the block's own.
    var minutes: Int?
    /// The four stats of Today's card (`TodayRows.scores`), in order, from this app alone. Empty before onboarding.
    var scores: [ScoreView]
    /// While the block is the assessment.
    var assessment: AssessmentView?
    /// "Do this next": the first three (`TodayRows.actions`).
    var actions: [ActionView]
    /// A row after them: the plan is out of step, and a tap replans. Nil when it isn't, and while a session runs.
    var replan: TodayReplanView?
    /// The gym's sauna question, until it's answered. Nil too for a gym that isn't saved: an answer would save a stand-in over it.
    var recovery: RecoveryQuestionView?
    /// Later today: the day's own, then what moved out of today's session (`moved`).
    var quests: [QuestView]
    /// The steps against their aim; nil without one.
    var steps: StepsView?
    /// Why there's none, where there's something to say of it: a `StepsWaiting`.
    var stepsWaiting: String?
    /// Whether they may still come: Health Connect hasn't been looked at since the app was opened, or what was asked for isn't in. With
    /// neither them nor a reason, and nothing to come, there's nothing for a page of theirs to show.
    var stepsPending: Bool
    /// Outside the gym: the classes declared for today, then what else is logged today.
    var declared: [DeclaredView]
    var logged: [LoggedView]
    /// The questions about the week gone by, while there are any.
    var weekQuestions: WeekQuestionsView?
}

/// A life mode in force, for its banner. What only one kind has is nil (or empty) for the others.
struct LifeModeBannerView: Codable, Equatable {
    var id: String
    /// "vacation", "crunch", "injury" or "illness".
    var kind: String
    /// The last day, "2026-12-20"; nil while open-ended.
    var until: String?
    /// An injury's parts ("Left knee"), and how bad it is.
    var parts: [String]
    var severity: String?
    /// A crunch's dials: the minutes there are, the equipment, and whether Discipline leaves the time out.
    var crunchMinutes: Int?
    var equipment: String?
    var exempt: Bool?
    /// An illness: "aboveNeck" or "systemic", and what it's called.
    var illness: String?
    var illnessLabel: String?
}

/// Where the assessment has got to (`AssessmentStatus`), for its row and its page.
struct AssessmentView: Codable, Equatable {
    /// 1-based.
    var week: Int
    var totalWeeks: Int
    var complete: Bool
    var canFinishEarly: Bool
    /// 0 to 1.
    var progress: Double
    var learned: [String]
    /// What this week is for (`TodayRows.assessmentNote`): the plan's, so nil while a session runs.
    var note: String?
}

/// One of "Do this next".
struct ActionView: Codable, Equatable {
    var id: String
    /// `NextAction.Kind`: "deloadEarly", "checkIn", "stall" and the rest.
    var kind: String
    var title: String
    var detail: String
    /// The thing to do, in words.
    var action: String
    /// Whether Today does it itself when it's tapped.
    var actionable: Bool
}

/// The plan is out of step (`ReplanTarget.outOfStep`). Plan's card says all of it; here, the first thing that moved.
struct TodayReplanView: Codable, Equatable {
    /// It's the next block that is, not the one running now.
    var waiting: Bool
    /// In the engine's words.
    var reason: String
}

/// The sauna question.
struct RecoveryQuestionView: Codable, Equatable {
    /// The rooms asked about, by their `Apparatus` raw value.
    var rooms: [ChoiceOption]
    /// Whether it opens by itself too, as well as being a row: not while a session runs.
    var popUp: Bool
}

struct QuestView: Codable, Equatable {
    var id: String
    var title: String
    var detail: String
    var minutes: Int?
    /// "Moved out of today's session", where the others are "Later today".
    var moved: Bool
}

/// A regular class declared for today.
struct DeclaredView: Codable, Equatable {
    var recurringID: String
    var activity: String
    var timeOfDay: String
    /// Whether one of its kind is logged today.
    var logged: Bool
}

/// Something logged today that no class was declared for.
struct LoggedView: Codable, Equatable {
    var id: String
    var activity: String
    var minutes: Int
    /// 1 to 10.
    var intensity: Int
}

/// The questions about one Monday-to-Sunday week (`WeekReview`), with the answers so far.
struct WeekQuestionsView: Codable, Equatable {
    /// The Monday, which an answer names the week by, and the Sunday.
    var week: String
    var end: String
    var sessions: [WeekSessionView]
    /// What each session is asked, "easy" to "tooMuch".
    var efforts: [ChoiceOption]
    /// Nil without sessions to recover between.
    var recoveredQuestion: String?
    /// The answer to it, one of `recoveredChoices`.
    var recovered: String?
    var recoveredChoices: [ChoiceOption]
    var classes: [WeekClassView]
}

struct WeekSessionView: Codable, Equatable {
    var id: String
    var day: String
    var title: String
    /// The answer, one of `efforts`.
    var effort: String?
}

/// A regular class on a day with nothing of its kind logged near it: Went or Didn't.
struct WeekClassView: Codable, Equatable {
    var recurringID: String
    var day: String
    var activity: String
    var timeOfDay: String
}

/// One stat of the scores card.
struct ScoreView: Codable, Equatable {
    /// `StatKind`'s raw value, "strength", and what it's called.
    var stat: String
    var label: String
    /// 0 to 100; nil with nothing to go on.
    var score: Int?
    /// `Trajectory`'s raw value: "onPace", "notEnoughData" and the rest. Said only while there's no `change`.
    var trend: String
    /// How far it has moved this month; nil with nothing to measure from yet.
    var change: ScoreChangeView?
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
    /// The same with fewer names, longest first: for a line too narrow for `liftNames`.
    var shorterLifts: [LiftNamesView]
    var exerciseCount: Int
    var sets: Int
    /// Nil when the session offers none.
    var mobilityMinutes: Int?
    /// The room the session ends with, lowercased, and its minutes where it has them: both nil without one.
    var heatName: String?
    var heatMinutes: Int?
}

/// The first lifts by name, and how many more there are.
struct LiftNamesView: Codable, Equatable {
    var liftNames: [String]
    var moreLifts: Int
}

/// The one line under the hero, when the day needs it.
struct TodayNote: Codable, Equatable {
    /// "restDay" (with `nextDay`, but for one before a trip), "nothingExpected" or "plan" (with `text`).
    var kind: String
    var nextDay: String?
    var text: String?
}

/// A tap on Today that writes. Each action takes the fields it names, and the rest are nil.
struct TodayRequest: Codable, Equatable {
    /// recovery, effort, recovered, class, putAway or deloadNow.
    var action: String
    /// recovery: `Apparatus` raw values, none of them for neither.
    var rooms: [String]?
    /// effort, recovered, class and putAway: the Monday of the week the screen showed, which midnight on a Sunday moves on from.
    var week: String?
    /// effort: which session, and a `SessionEffort` raw value. The one given already takes it back.
    var sessionID: String?
    var effort: String?
    /// recovered: a `Recovered` raw value. The one given already takes it back.
    var recovered: String?
    /// class: which one, on which day, and Went or Didn't.
    var recurringID: String?
    var day: String?
    var went: Bool?
    /// deloadNow: the `ActionView`'s id.
    var actionID: String?
}

extension TodayScreen {
    /// Today for `state` at `moment`: the week from the sessions and the training days, the rows from the analysis, and, with a
    /// block, the plan the snapshot makes for it, fitted to `minutes` when one is picked. With a session in progress (`live`) it
    /// is that, not a plan, as iOS's hero shows it.
    init(_ state: LiftApp.ReadState, moment: LiftApp.Moment, minutes: Int?, live: LiveSession?, stepsWaiting: StepsWaiting?, stepsPending: Bool) {
        let analysis = state.analysis
        let next = analysis?.next
        // A session in progress is what Today shows, planned for or not: iOS plans nothing while one runs.
        let plan = live == nil && next != nil ? state.snapshot?.plan(minutes: minutes) : nil
        let quests = analysis?.quests ?? []
        let outside = TodayRows.outside(profile: state.profile, activities: state.activities, today: moment.today, timeZone: moment.zone)
        self.init(
            today: moment.today.iso,
            week: ThisWeek.days(sessions: state.sessions, trainingDays: state.profile?.schedule.trainingDays ?? [], today: moment.today)
                .map(WeekDayView.init),
            banners: analysis?.life.active.map(LifeModeBannerView.init) ?? [], reentry: analysis?.life.reentry ?? false, session: nil,
            note: nil, hasBlock: plan != nil || (live != nil && next != nil), live: live.map(TodayLive.init), shortOnTime: [],
            minutes: minutes, scores: state.standings.map(ScoreView.today) ?? [],
            assessment: analysis?.assessment.map { AssessmentView($0, note: TodayRows.assessmentNote(plan: plan)) },
            actions: TodayRows.actions(analysis?.actions ?? []).map(ActionView.init),
            replan: Replan.offered(state.replanFound, sessionRunning: live != nil).flatMap(TodayReplanView.init),
            recovery: state.gym.asksAboutRecovery(saved: state.gymIsSaved)
                ? RecoveryQuestionView(popUp: analysis != nil && live == nil) : nil,
            quests: quests.map { QuestView($0, moved: false) }
                + TodayRows.moved(plan: plan, dayQuests: quests).map { QuestView($0, moved: true) },
            steps: analysis?.steps.map(StepsView.init), stepsWaiting: stepsWaiting?.rawValue, stepsPending: stepsPending,
            declared: outside.declared.map(DeclaredView.init), logged: outside.others.map(LoggedView.init),
            weekQuestions: analysis?.week.map(WeekQuestionsView.init))
        if let plan, let next, let analysis, let catalog = state.snapshot?.catalog {
            session = TodaySession(plan: plan, next: next, catalog: catalog)
            note = DayNote.note(plan: plan, next: next, life: analysis.life).map(TodayNote.init)
            shortOnTime = SessionLength.shortOnTime(budget: next.mesocycle.minutesPerSession, picked: minutes)
        }
    }
}

extension TodayReplanView {
    /// Nil for a replan that's only there to be asked for.
    fileprivate init?(_ target: ReplanTarget) {
        guard target.outOfStep, let first = target.drift.first else { return nil }
        self.init(waiting: target.waiting, reason: first.text)
    }
}

extension LifeModeBannerView {
    init(_ period: LifeModePeriod) {
        self.init(
            id: period.id.uuidString, kind: LifeModeChoice(period.kind).rawValue, until: period.end?.iso, parts: [], severity: nil,
            crunchMinutes: nil, equipment: nil,
            exempt: nil, illness: nil, illnessLabel: nil)
        switch period.kind {
        case .vacation: break
        case .crunch(let dials):
            crunchMinutes = dials.minutesAvailable
            equipment = dials.equipment.label
            exempt = dials.exemptFromDiscipline
        case .injury(let injury):
            parts = injury.parts.map(\.label)
            severity = injury.severity.label
        case .illness(let illness):
            self.illness = illness.rawValue
            illnessLabel = illness.label
        }
    }
}

extension AssessmentView {
    init(_ status: AssessmentStatus, note: String?) {
        self.init(
            week: status.week, totalWeeks: status.totalWeeks, complete: status.complete, canFinishEarly: status.canFinishEarly,
            progress: status.progress, learned: status.learned, note: note)
    }
}

extension ActionView {
    init(_ action: NextAction) {
        self.init(
            id: action.id, kind: action.kind.rawValue, title: action.title, detail: action.detail, action: action.action,
            actionable: TodayRows.actionable(action.kind))
    }
}

extension RecoveryQuestionView {
    init(popUp: Bool) {
        self.init(
            rooms: Apparatus.allCases.filter(\.isRecovery).map { ChoiceOption(id: $0.rawValue, label: $0.label, detail: nil) }, popUp: popUp)
    }
}

extension QuestView {
    init(_ quest: Quest, moved: Bool) {
        self.init(id: quest.id, title: quest.title, detail: quest.detail, minutes: quest.minutes, moved: moved)
    }
}

extension DeclaredView {
    init(_ declared: OutsideToday.Declared) {
        let item = declared.activity
        self.init(recurringID: item.id.uuidString, activity: item.activity.label, timeOfDay: item.timeOfDay.label, logged: declared.logged)
    }
}

extension LoggedView {
    init(_ log: ActivityLog) {
        self.init(id: log.id.uuidString, activity: log.type.label, minutes: log.minutes, intensity: log.intensity)
    }
}

extension WeekQuestionsView {
    init(_ review: WeekReview) {
        self.init(
            week: review.range.start.iso, end: review.range.end.iso,
            sessions: review.sessions.map {
                WeekSessionView(id: $0.id.uuidString, day: $0.day.iso, title: $0.title, effort: review.answers.effort(for: $0.id)?.rawValue)
            },
            efforts: SessionEffort.allCases.map { ChoiceOption(id: $0.rawValue, label: $0.label, detail: nil) },
            recoveredQuestion: review.asksRecovered ? WeekAnswers.recoveredQuestion : nil, recovered: review.answers.recovered?.rawValue,
            recoveredChoices: Recovered.allCases.map { ChoiceOption(id: $0.rawValue, label: $0.label, detail: nil) },
            classes: review.classes.map {
                WeekClassView(
                    recurringID: $0.activity.id.uuidString, day: $0.day.iso, activity: $0.activity.activity.label,
                    timeOfDay: $0.activity.timeOfDay.label)
            })
    }
}

extension ScoreView {
    /// Today's four, of the same standings as Progress shows, with the month's changes.
    static func today(_ standings: ScoreStandings) -> [ScoreView] {
        TodayRows.scores.compactMap { stat in
            standings.lines.first { $0.stat == stat }.map {
                ScoreView(
                    stat: stat.rawValue, label: stat.label, score: $0.score, trend: $0.trend.rawValue, change: $0.change.map(ScoreChangeView.init))
            }
        }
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
        // iOS's hero offers the same two shorter lines, and shows the longest that fits.
        let shorter = [2, 1].map { HeroFacts.contents(plan: plan, catalog: catalog, names: $0) }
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
            shorterLifts: shorter.map { LiftNamesView(liftNames: $0.liftNames, moreLifts: $0.moreLifts) }, exerciseCount: contents.exerciseCount,
            sets: contents.sets, mobilityMinutes: extras.mobilityMinutes, heatName: extras.heat?.name,
            heatMinutes: extras.heat?.minutes)
    }
}

extension TodayNote {
    init(_ note: DayNote) {
        switch note {
        case .restDay(let next): self.init(kind: "restDay", nextDay: next?.iso, text: nil)
        case .nothingExpected: self.init(kind: "nothingExpected", nextDay: nil, text: nil)
        case .plan(let text): self.init(kind: "plan", nextDay: nil, text: text)
        }
    }
}
