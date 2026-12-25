import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore

// The sheets Today opens, as Kotlin receives them: a life mode, an activity and the check-in. `BridgeJSON` of these values, decoded into
// `:lift:shared`'s `SheetsContract.kt`, which mirrors them field for field; `life-mode-*.json`, `activity-*.json` and `check-in-*.json`
// in `Android/bridge/Contract` hold the two sides to one shape (ContractTests says how to change it).
//
// Each sheet has one request and one screen. The first request has no draft, and opens the sheet. Every one after it carries the draft
// Swift last answered, as the person has changed it since, and what they did where a rule goes with it. The answer is the draft as the
// rules leave it, and what the sheet shows of it. The drafts and their rules are LiftEngine's (`LifeModeChoice` and `LifeModePeriod`,
// `ActivityDraft`, `CheckInDraft`), as iOS's sheets use them.

// MARK: A life mode

/// What the life mode sheet asks for.
struct LifeModeRequest: Codable, Equatable {
    /// show, save, end or delete.
    var action: String
    /// Opening the sheet: the period to open, by its id (a banner's), or else the kind of a new one ("vacation", "crunch", "injury" or
    /// "illness").
    var periodID: String?
    var choice: String?
    /// Nil to open the sheet, and only then.
    var draft: LifeModeDraftView?
    /// The date in the draft that was just moved, "start" or "end", for the other to give way.
    var moved: String?
    /// A tap in the injury's list: the exercise, and what the tap asked for, which is what its row didn't say. It's what should be true and
    /// not a turn of what is, so one that's sent again, or late, asks for the same whatever the store has by then. Only the draft changes,
    /// and Save keeps it. A tap goes by itself, with show.
    var change: InjuryChangeView?
    /// What's typed in the list's search, "" for nothing yet. The list is open while there is one: without it the answer has no
    /// `LifeModeScreen.exercises`.
    var query: String?
}

/// A period as the sheet has it.
struct LifeModeDraftView: Codable, Equatable {
    var id: String
    /// "vacation", "crunch", "injury" or "illness", with the kind's own part below: `crunch`, `injury` or `illness`.
    var kind: String
    var start: String
    /// The end the period has. Kept while it's open-ended, for the switch to bring back; the sheet's picker shows `LifeModeScreen.until`.
    var end: String?
    /// "Until it's better": false for a kind that can't be.
    var openEnded: Bool
    var crunch: CrunchView?
    var injury: InjuryDraftView?
    /// An `IllnessKind` raw value.
    var illness: String?
}

/// A crunch's dials.
struct CrunchView: Codable, Equatable {
    /// What's free for a session; 0 for nothing.
    var minutes: Int
    /// `EquipmentAccess` and `FoodControl` raw values.
    var equipment: String
    var food: String
    /// Whether Discipline leaves the time out.
    var exempt: Bool
}

struct InjuryDraftView: Codable, Equatable {
    /// One for each joint that hurts.
    var parts: [InjuredPartView]
    /// An `InjurySeverity` raw value.
    var severity: String
    var note: String
    /// What was tapped in the list of exercises since the sheet opened: Swift's to change (`LifeModeRequest.change`). A save makes these
    /// changes to the lists the store has by then, and leaves the rest of them alone.
    var changes: [InjuryChangeView]
}

/// An exercise set aside or allowed by hand, in a draft or by a tap.
struct InjuryChangeView: Codable, Equatable {
    var exerciseID: String
    /// Set aside; else allowed.
    var out: Bool
}

struct InjuredPartView: Codable, Equatable {
    /// `Joint` and `BodySide` raw values. A joint there's one of is "both".
    var joint: String
    var side: String
}

/// The life mode sheet.
struct LifeModeScreen: Codable, Equatable {
    var draft: LifeModeDraftView
    /// Not saved yet: nothing to end or delete.
    var isNew: Bool
    /// What the kind is called.
    var title: String
    /// Whether "Until it's better" is asked.
    var allowsOpenEnd: Bool
    /// The end the picker shows (`LifeModePeriod.editorEnd`), while it isn't open-ended.
    var until: String
    var canSave: Bool
    /// Whether "End it now" is offered: it's saved, has started and hasn't ended (`LiftApp.ending`).
    var canEnd: Bool
    /// How many exercises the injury sets aside; nil without a part that hurts.
    var setAside: Int?
    /// The injury's exercises, while their list is open (`LifeModeRequest.query`); nil otherwise, and for any other kind.
    var exercises: [InjuryExerciseView]?
    /// "Free per session"'s choices, 0 for none.
    var minutes: [Int]
    var equipment: [ChoiceOption]
    var food: [ChoiceOption]
    var joints: [JointOption]
    var sides: [ChoiceOption]
    var severities: [ChoiceOption]
    /// Each with what it's like, as its detail.
    var illnesses: [ChoiceOption]
    /// The status after a save, an end or a delete: the sheet closes. Nil while there is still something to do in it.
    var done: AppStatus?
}

/// A row of the injury's list: an exercise that loads a joint that hurts, or was set aside by hand.
struct InjuryExerciseView: Codable, Equatable {
    var exerciseID: String
    var name: String
    /// How hard it loads the joints that hurt: none for one set aside by hand that loads none of them.
    var loads: [JointLoadView]
    /// Set aside; else allowed.
    var out: Bool
}

struct JointOption: Codable, Equatable {
    var id: String
    var label: String
    /// Whether there's a left and a right to pick.
    var paired: Bool
}

// MARK: An activity

/// What the activity sheet asks for.
struct ActivityRequest: Codable, Equatable {
    var save: Bool
    /// Opening the sheet: the regular class it's for (`DeclaredView.recurringID`), if any.
    var declaredID: String?
    /// Opening the sheet: when it happened. Without one it's `week`'s, and without either it's now.
    var startMillis: Int64?
    /// Opening the sheet from the week's "Log something else": the Monday of the week it shows, whose last evening it starts on
    /// (`WeekReview.logOtherStart`).
    var week: String?
    /// Nil to open the sheet, and only then.
    var draft: ActivityDraftView?
}

/// An activity as the sheet has it.
struct ActivityDraftView: Codable, Equatable {
    var id: String
    /// An `ActivityType` raw value.
    var type: String
    var startMillis: Int64
    var minutes: Int
    /// 1 to 10.
    var intensity: Int
    /// A `MartialArtsClass` raw value.
    var classType: String
    var rounds: Int
    /// The round it happened in, one of `ActivityScreen.gassedAfter`; nil for never.
    var gassed: Int?
    var note: String
    /// The regular class it's logged for.
    var declaredID: String?
}

/// The activity sheet.
struct ActivityScreen: Codable, Equatable {
    var draft: ActivityDraftView
    var activities: [ChoiceOption]
    /// The stats it counts toward, by name; none for an activity that counts toward none.
    var credits: [String]
    /// "easy", "moderate", "hard" or "allOut" (`ActivityEffort`): the word beside the number.
    var effort: String
    /// Whether the class type and the rounds are asked.
    var martialArt: Bool
    var classTypes: [ChoiceOption]
    /// The rounds "Gassed after" offers beside never; empty without rounds, where it isn't asked.
    var gassedAfter: [Int]
    var minutes: Bounds
    var intensity: Bounds
    var rounds: Bounds
    /// Now: nothing is logged that hasn't happened.
    var latestStartMillis: Int64
    /// The status after a save: the sheet closes.
    var done: AppStatus?
}

// MARK: The check-in

/// What the check-in asks for. What Swift has to read or time is named in `changed`, with what it takes: a typed number and a hold. Anything
/// else (a rating, whether it hurt, the benchmark, "Record it", the time's minutes and seconds) is only changed in the draft.
struct CheckInRequest: Codable, Equatable {
    /// Save. A number that's still in its field goes ahead of it, in a request of its own, as the session's do: the first Save over one
    /// that was refused saves nothing (`LiftApp.Refusals`), and the next, once it has been said, saves what shows.
    var save: Bool
    /// value, holdStart or holdStop.
    var changed: String?
    /// holdStart and holdStop: which test. The hold runs from, or to, the call's now.
    var test: String?
    /// value: the metres or floors as typed, read whole by `TypedNumber.thousands`; nothing typed clears them.
    var text: String?
    /// value: the benchmark they were typed for, which isn't the draft's when another was picked before they got here. They're left alone
    /// then: 80 floors aren't 80 metres.
    var benchmark: String?
    /// Nil to open the check-in, and only then.
    var draft: CheckInDraftView?
}

/// The check-in as it's being taken.
struct CheckInDraftView: Codable, Equatable {
    /// One for each test offered (`MobilityTest.current`), in order.
    var tests: [MobilityEntryView]
    /// The id each test's result is saved under, by the test: always all of them, so that saving twice writes the same rows.
    var ids: [String: String]
    /// The one picked: an `EnduranceBenchmark` raw value.
    var benchmark: String
    /// The one `benchmarkValue` and `recordTime` were entered for: Swift's to set. When it isn't `benchmark`, another has been picked since,
    /// and they go (`CheckInDraft.choose`).
    var enteredFor: String
    /// Metres or floors, as last read.
    var benchmarkValue: Double?
    /// "Record it": whether Save keeps the benchmark. Answered on once there's a value, for one that isn't timed; switched off, the value
    /// goes (`CheckInDraft.record`).
    var recordTime: Bool
    /// A timed benchmark's time.
    var minutes: Int
    var seconds: Int
    var benchmarkID: String
}

/// What has been entered for one test.
struct MobilityEntryView: Codable, Equatable {
    /// `MobilityTest`'s raw value.
    var test: String
    /// The place in the test's ratings (`MobilityTestView.ratings`), from 0.
    var rating: Int?
    /// When a hold was last started, and the whole seconds held once it stopped: Swift's to set.
    var startedMillis: Int64?
    var held: Int?
    var painful: Bool
}

/// The check-in's sheet.
struct CheckInScreen: Codable, Equatable {
    var draft: CheckInDraftView
    /// The day of the last check-in with the tape, while that still counts for this week's. One with only a weight in it counts too, as on
    /// iOS. Nil: it's still to do.
    var measured: String?
    /// Each of the draft's tests as the page shows it, in the same order.
    var tests: [MobilityTestView]
    /// Each with how it's done, as its detail.
    var benchmarks: [ChoiceOption]
    /// "timeSeconds", "distanceMeters" or "floors": what the picked one is measured in.
    var benchmarkMeasure: String
    /// What was typed for its value was refused, until it's typed again. The draft's is the one it was.
    var benchmarkRefused: Bool
    /// Moves each time there is something to say of that: it was refused, or held a Save.
    var refusedNews: Int
    var minutes: Bounds
    var seconds: Bounds
    /// No hold is running, and no pain is without a result. While one is, `canSave` is off whatever is still being typed.
    var testsSettled: Bool
    var canSave: Bool
    /// The status after a save: the sheet closes.
    var done: AppStatus?
}

// MARK: From the drafts, and back

extension ChoiceOption {
    /// The choices of a list, each by its raw value and what it's called.
    fileprivate static func all<Value: CaseIterable & RawRepresentable>(
        _ label: (Value) -> String, detail: (Value) -> String? = { _ in nil }
    ) -> [ChoiceOption] where Value.RawValue == String {
        Value.allCases.map { ChoiceOption(id: $0.rawValue, label: label($0), detail: detail($0)) }
    }
}

extension Bounds {
    fileprivate init(_ range: ClosedRange<Int>, step: Int = 1) { self.init(lower: range.lowerBound, upper: range.upperBound, step: step) }
}

extension LifeModeDraftView {
    /// The draft of `period`, whose injury has been given `changes` that aren't saved.
    init(_ period: LifeModePeriod, openEnded: Bool, changes: [InjuryChangeView]) {
        self.init(
            id: period.id.uuidString, kind: LifeModeChoice(period.kind).rawValue, start: period.start.iso, end: period.end?.iso, openEnded: openEnded,
            crunch: nil, injury: nil, illness: nil)
        switch period.kind {
        case .vacation: break
        case .crunch(let dials):
            crunch = CrunchView(
                minutes: dials.minutesAvailable, equipment: dials.equipment.rawValue, food: dials.food.rawValue, exempt: dials.exemptFromDiscipline)
        case .injury(let injury):
            self.injury = InjuryDraftView(
                parts: injury.parts.map { InjuredPartView(joint: $0.joint.rawValue, side: $0.side.rawValue) }, severity: injury.severity.rawValue,
                note: injury.note, changes: changes)
        case .illness(let illness):
            self.illness = illness.rawValue
        }
    }

    /// The period the draft says, over the one that's `stored` when there is one: what the sheet has no part in (the app that made the
    /// period) stays as it is there.
    func period(over stored: LifeModePeriod?, id: UUID, now: Date) throws(LiftCoreError) -> LifeModePeriod {
        let start = try LiftApp.day(start, "life mode")
        var last: Day?
        if let end { last = try LiftApp.day(end, "life mode") }
        let kind = try editedKind(over: stored)
        guard var period = stored else { return LifeModePeriod(id: id, kind: kind, start: start, end: last, createdBy: .liftTrack, updatedAt: now) }
        period.kind = kind
        period.start = start
        period.end = last
        return period
    }

    /// A tap in the injury's list.
    mutating func tap(_ change: InjuryChangeView) throws(LiftCoreError) {
        guard kind == LifeModeChoice.injury.rawValue, let injury else { throw .invalidRequest("Only an injury has exercises") }
        self.injury?.changes = change.made.after(injury.made).map(InjuryChangeView.init)
    }

    private func editedKind(over stored: LifeModePeriod?) throws(LiftCoreError) -> LifeModeKind {
        let choice: LifeModeChoice = try LiftApp.named(kind, "life mode")
        switch choice {
        case .vacation: return .vacation
        case .crunch:
            guard let crunch else { throw .invalidRequest("A crunch has its dials") }
            return .crunch(
                CrunchDials(
                    minutesAvailable: crunch.minutes, equipment: try LiftApp.named(crunch.equipment, "equipment"),
                    food: try LiftApp.named(crunch.food, "food"), exemptFromDiscipline: crunch.exempt))
        case .injury:
            guard let injury else { throw .invalidRequest("An injury says where and how bad it is") }
            return .injury(try injury.unchanged(over: stored).applying(injury.made))
        case .illness: return .illness(try LiftApp.named(illness, "illness"))
        }
    }
}

extension InjuryDraftView {
    /// The injury the draft says, with the exercises that are allowed and set aside in the one that's `stored`, if it is, and none of the
    /// draft's own changes to them.
    fileprivate func unchanged(over stored: LifeModePeriod?) throws(LiftCoreError) -> Injury {
        var hurt: [InjuredPart] = []
        for part in parts { hurt.append(InjuredPart(try LiftApp.named(part.joint, "joint"), side: try LiftApp.named(part.side, "side"))) }
        var injury = Injury(parts: hurt, severity: try LiftApp.named(severity, "severity"), note: note)
        if case .injury(let kept) = stored?.kind { (injury.allowed, injury.removed) = (kept.allowed, kept.removed) }
        return injury
    }

    fileprivate var made: [Injury.Change] { changes.map(\.made) }
}

extension InjuryChangeView {
    fileprivate init(_ change: Injury.Change) { self.init(exerciseID: change.exerciseID, out: change.out) }

    fileprivate var made: Injury.Change { Injury.Change(exerciseID: exerciseID, out: out) }
}

extension LifeModeScreen {
    /// The sheet for `period`, whose "Until it's better" is `openEnded`, over the one that's `stored` when there is one. `changes` are
    /// those its injury has that aren't saved. The injury's exercises are found while there's a `query` for them.
    init(
        _ period: LifeModePeriod, openEnded: Bool, changes: [InjuryChangeView], stored: LifeModePeriod?, today: Day, catalog: ExerciseCatalog,
        query: String?, done: AppStatus?
    ) {
        // What Save would store, which is what decides whether it can, and whether it has an end at all.
        let edited = period.edited(openEnded: openEnded)
        var setAside: Int?
        var exercises: [InjuryExerciseView]?
        if case .injury(let injury) = period.kind {
            if !injury.parts.isEmpty { setAside = injury.setAside(from: catalog).count }
            exercises = query.map { injury.exercises(in: catalog, matching: $0).map(InjuryExerciseView.init) }
        }
        self.init(
            draft: LifeModeDraftView(period, openEnded: edited.end == nil, changes: changes), isNew: stored == nil, title: period.kind.label,
            allowsOpenEnd: period.kind.allowsOpenEnd, until: period.editorEnd.iso, canSave: edited.normalized().isValid,
            canEnd: LiftApp.ending(period, stored: stored, today: today) != nil, setAside: setAside, exercises: exercises,
            minutes: LifeModeChoice.crunchMinutes,
            equipment: ChoiceOption.all(\EquipmentAccess.label), food: ChoiceOption.all(\FoodControl.label),
            joints: Joint.allCases.map { JointOption(id: $0.rawValue, label: $0.label, paired: $0.isPaired) },
            sides: ChoiceOption.all(\BodySide.label), severities: ChoiceOption.all(\InjurySeverity.label),
            illnesses: ChoiceOption.all(\IllnessKind.label, detail: \.detail), done: done)
    }
}

extension InjuryExerciseView {
    fileprivate init(_ listed: Injury.Listed) {
        self.init(
            exerciseID: listed.exercise.id, name: listed.exercise.name, loads: listed.loads.map(JointLoadView.init), out: listed.out)
    }
}

extension ActivityDraftView {
    init(_ draft: ActivityDraft) {
        self.init(
            id: draft.id.uuidString, type: draft.type.rawValue, startMillis: LiveSessionBuilder.millis(draft.start), minutes: draft.minutes,
            intensity: draft.intensity, classType: draft.classType.rawValue, rounds: draft.rounds, gassed: draft.gassed, note: draft.note,
            declaredID: draft.declared?.id.uuidString)
    }

    /// The draft it is, with its regular class from `recurring`. A class taken out of the profile since leaves a plain activity.
    func draft(recurring: [RecurringActivity]) throws(LiftCoreError) -> ActivityDraft {
        var declared: RecurringActivity?
        if let declaredID {
            let id = try LiftApp.id(declaredID, "class")
            declared = recurring.first { $0.id == id }
        }
        var draft = ActivityDraft(
            id: try LiftApp.id(id, "activity"), declared: declared, start: Date(timeIntervalSince1970: TimeInterval(startMillis) / 1000))
        draft.type = try LiftApp.named(type, "activity")
        draft.minutes = minutes
        draft.intensity = intensity
        draft.classType = try LiftApp.named(classType, "class type")
        draft.rounds = rounds
        draft.gassed = gassed
        draft.note = note
        return draft
    }
}

extension ActivityScreen {
    /// The sheet for a draft that's in range (`ActivityDraft.normalized`).
    init(_ draft: ActivityDraft, now: Date, done: AppStatus?) {
        self.init(
            draft: ActivityDraftView(draft), activities: ChoiceOption.all(\ActivityType.label), credits: draft.credits.map(\.label),
            effort: draft.effort.rawValue, martialArt: draft.type.isMartialArt, classTypes: ChoiceOption.all(\MartialArtsClass.label),
            gassedAfter: draft.rounds > 0 ? Array(1...draft.rounds) : [],
            minutes: Bounds(ActivityDraft.minutesRange, step: ActivityDraft.minutesStep), intensity: Bounds(ActivityDraft.intensityRange),
            rounds: Bounds(ActivityDraft.roundsRange), latestStartMillis: LiveSessionBuilder.millis(now), done: done)
    }
}

extension CheckInDraftView {
    init(_ draft: CheckInDraft) {
        self.init(
            tests: draft.tests.map(MobilityEntryView.init),
            ids: Dictionary(uniqueKeysWithValues: draft.ids.map { ($0.key.rawValue, $0.value.uuidString) }), benchmark: draft.benchmark.rawValue,
            enteredFor: draft.benchmark.rawValue, benchmarkValue: draft.benchmarkValue, recordTime: draft.hasBenchmark, minutes: draft.minutes,
            seconds: draft.seconds,
            benchmarkID: draft.benchmarkID.uuidString)
    }

    /// The draft it is: every test offered, each with the id it's saved under. One that's missing is refused, as `CheckInDraft` would give
    /// it a new one, and the next save a second row.
    ///
    /// It's built on the benchmark its value was entered for, and "Record it" and the one picked are then done to it as iOS's switch and
    /// picker do them. So the value goes when it should however the draft came to say so.
    func draft() throws(LiftCoreError) -> CheckInDraft {
        var draft = CheckInDraft(benchmark: try LiftApp.named(enteredFor, "benchmark"))
        for index in draft.tests.indices {
            let test = draft.tests[index].test
            guard let entry = tests.first(where: { $0.test == test.rawValue }) else { throw .invalidRequest("No \(test.rawValue) in the check-in") }
            draft.tests[index] = try entry.draft(test)
            draft.ids[test] = try LiftApp.id(ids[test.rawValue], "\(test.rawValue) result")
        }
        draft.benchmarkValue = benchmarkValue
        draft.record(recordTime)
        draft.choose(try LiftApp.named(benchmark, "benchmark"))
        draft.minutes = clamp(minutes, CheckInDraft.minutesRange.lowerBound, CheckInDraft.minutesRange.upperBound)
        draft.seconds = clamp(seconds, CheckInDraft.secondsRange.lowerBound, CheckInDraft.secondsRange.upperBound)
        draft.benchmarkID = try LiftApp.id(benchmarkID, "benchmark result")
        return draft
    }
}

extension MobilityEntryView {
    init(_ draft: MobilityTestDraft) {
        self.init(
            test: draft.test.rawValue, rating: draft.rating, startedMillis: draft.clock.started.map(LiveSessionBuilder.millis),
            held: draft.clock.held, painful: draft.painful)
    }

    /// A hold has its clock and a rated test its rating, and neither the other's.
    fileprivate func draft(_ test: MobilityTest) throws(LiftCoreError) -> MobilityTestDraft {
        var draft = MobilityTestDraft(test)
        if test.measure == .seconds {
            draft.clock = HoldClock(started: startedMillis.map { Date(timeIntervalSince1970: TimeInterval($0) / 1000) }, held: held)
        } else {
            if let rating, !test.ratings.indices.contains(rating) { throw .invalidRequest("\(rating) isn't a place in the test's ratings") }
            draft.rating = rating
        }
        draft.painful = painful
        return draft
    }
}

extension CheckInScreen {
    init(_ draft: CheckInDraft, measured: Day?, refusals: LiftApp.Refusals, done: AppStatus?) {
        self.init(
            draft: CheckInDraftView(draft), measured: measured?.iso, tests: draft.tests.map(MobilityTestView.init),
            benchmarks: ChoiceOption.all(\EnduranceBenchmark.label, detail: \.instructions), benchmarkMeasure: draft.benchmark.measure.rawValue,
            benchmarkRefused: refusals.numbers.contains(.benchmark), refusedNews: refusals.news,
            minutes: Bounds(CheckInDraft.minutesRange), seconds: Bounds(CheckInDraft.secondsRange),
            testsSettled: draft.tests.allSatisfy(\.isSettled), canSave: draft.canSave, done: done)
    }
}
