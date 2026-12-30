import BridgeSupport
import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore

// History, a finished session in full, and a record deleted or put back, as Kotlin receives them: `BridgeJSON` of these values, decoded into
// `:lift:shared`'s `HistoryContract.kt`, which mirrors them field for field. Internal, so jextract makes no Java for them;
// `history-screen.json`, `session-detail.json`, `record-request.json` and the rest in `Android/bridge/Contract` hold the two sides to one shape
// (ContractTests says how to change it).
//
// The facts are LiftEngine's (`HistoryFacts`, `SessionDetailFacts`, `SetLineFacts`). Names, and the sentences the engine writes, cross as text;
// the words made of the rest are Kotlin's, as they are iOS's views'.

/// History: the newest of every session and activity, month by month.
struct HistoryScreen: Codable, Equatable {
    /// How many there are, sent or not.
    var sessions: Int
    var activities: Int
    /// Newest first, as their rows are. None before the first session.
    var months: [HistoryMonthView]
    /// Whether there are older ones than those sent.
    var more: Bool
}

struct HistoryMonthView: Codable, Equatable {
    /// Its first day, "2026-12-01".
    var month: String
    /// All of the month's, not only those sent.
    var count: Int
    var rows: [HistoryRowView]
}

struct HistoryRowView: Codable, Equatable {
    var id: String
    /// "session", which opens its detail, or "activity", which has none.
    var kind: String
    /// The day where the phone is now, wherever it was done.
    var day: String
    /// When it began: its time of day is said in the call's zone, by the person's own clock.
    var startMillis: Int64
    /// The session's title, or what the activity is called.
    var title: String
    var minutes: Int
    /// A session's work sets.
    var sets: Int?
    /// What a session was done on, when it wasn't an Android phone: "Apple Watch".
    var device: String?
    /// An activity's effort, 1 to 10.
    var effort: Int?
    /// The app an activity came from by way of a health store, empty for one without a name there. Nil for one logged here.
    var source: String?
    /// `ActivityType`'s raw value, for its mark.
    var activity: String?
}

/// A finished session: what was done, set by set, and how it felt.
struct SessionDetailScreen: Codable, Equatable {
    /// False when there's no such session any more. The rest then says nothing: no title, today's date, and nothing in the lists.
    var found: Bool
    var id: String
    var title: String
    /// As a history row's.
    var day: String
    var minutes: Int
    var workSets: Int
    /// As a history row's.
    var device: String?
    /// Nil when it wasn't asked: a session that ended by itself.
    var feeling: FeelingView?
    var exercises: [DetailExerciseView]
    var cardio: [DetailCardioView]
    var tests: [DetailTestView]
    var heat: [DetailHeatView]
}

/// How a session felt.
struct FeelingView: Codable, Equatable {
    /// 0 drained to 4 great.
    var energy: Int
    /// Coming in: 0 not sore to 3 very.
    var soreness: Int
    /// The joints that hurt, by name.
    var jointPain: [String]
}

struct DetailExerciseView: Codable, Equatable {
    var name: String
    var sets: [DetailSetView]
}

/// A set as it was done.
struct DetailSetView: Codable, Equatable {
    /// "warmup", "fast" or "number" (with `number`).
    var badge: String
    /// Counted from 1 over the sets that count as work.
    var number: Int?
    var line: SetLineView
    /// Set lighter than the others: it doesn't count as work.
    var quiet: Bool
    /// `SetRating`'s raw value, and what it's called.
    var rating: String?
    var ratingLabel: String?
    /// The kind of set it was, said in the rating's place where there's none. Nil for a warm-up, which its badge says.
    var kindLabel: String?
}

struct DetailCardioView: Codable, Equatable {
    var name: String
    /// "Level 8 · 120 floors · 15 min", or the minutes alone without numbers.
    var summary: String
    /// Whole beats a minute, when something measured them.
    var averageBpm: Int?
    /// "Just right", when it was asked. In cardio's words, which aren't a set's: one that wasn't finished wasn't missed.
    var howItWent: String?
}

/// A mobility test taken in the session.
struct DetailTestView: Codable, Equatable {
    var name: String
    /// The result, "35 s · it hurt".
    var words: String
}

/// The sauna or the steam room after it.
struct DetailHeatView: Codable, Equatable {
    var name: String
    var minutes: Double
    /// The room's thermometer in whole degrees, when it was read.
    var temperature: Int?
    /// Whether `temperature` is in Fahrenheit.
    var fahrenheit: Bool
    /// `SetRating`'s raw value, for its mark. Nil when it wasn't asked.
    var rating: String?
}

/// Deletes a record, or puts one of the last eight deleted back.
struct RecordRequest: Codable, Equatable {
    /// "delete" or "undo".
    var action: String
    /// "session", "activity", "measurement" or "photo".
    var kind: String
    var id: String
}

struct RecordAnswer: Codable, Equatable {
    var status: AppStatus
    /// Whether it's so now: a record that's deleted and can be put back, or one that's there again. False when there was nothing to delete,
    /// or it's deleted and no longer held for an Undo; nothing was written then.
    var done: Bool
}

// MARK: - From the records

extension HistoryScreen {
    /// The newest `limit` of them. A month is the calendar's that every date here is in, wherever the phone is, and an iPhone's is its own.
    init(_ state: LiftApp.ReadState, limit: Int, zone: TimeZone) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        var left = limit
        var months: [HistoryMonthView] = []
        for month in HistoryFacts.months(sessions: state.sessions, activities: state.activities, calendar: calendar) {
            guard left > 0 else { break }
            let rows = month.entries.prefix(left).map { HistoryRowView($0, zone: zone) }
            left -= rows.count
            months.append(HistoryMonthView(month: Day(month.start, timeZone: zone).iso, count: month.entries.count, rows: rows))
        }
        let (sessions, activities) = (state.sessions.count, state.activities.count)
        self.init(sessions: sessions, activities: activities, months: months, more: sessions + activities > limit)
    }
}

extension HistoryRowView {
    init(_ entry: HistoryFacts.Entry, zone: TimeZone) {
        let (day, start) = (Day(entry.date, timeZone: zone).iso, entry.date.wholeMilliseconds)
        switch entry {
        case .session(let session):
            self.init(
                id: session.id.uuidString, kind: "session", day: day, startMillis: start, title: session.title, minutes: session.minutes,
                sets: session.workSetCount, device: session.elsewhere, effort: nil, source: nil, activity: nil)
        case .activity(let log):
            var source: String?
            if case .health(_, let name) = log.source { source = name }
            self.init(
                id: log.id.uuidString, kind: "activity", day: day, startMillis: start, title: log.type.label, minutes: log.minutes, sets: nil,
                device: nil, effort: log.intensity, source: source, activity: log.type.rawValue)
        }
    }
}

extension SessionRecord {
    /// The device it was done on, unless that's an Android phone, as this is.
    fileprivate var elsewhere: String? { isFromAPhoneLikeThis ? nil : device }

    var isFromAPhoneLikeThis: Bool { device == LiftApp.deviceName }
}

extension SessionDetailScreen {
    /// The answer for a session that isn't there.
    static func gone(_ id: UUID, today: Day) -> SessionDetailScreen {
        SessionDetailScreen(
            found: false, id: id.uuidString, title: "", day: today.iso, minutes: 0, workSets: 0, device: nil, feeling: nil, exercises: [],
            cardio: [], tests: [], heat: [])
    }

    /// Weights are in the gym's unit, as iOS has them; distances and the thermometer are in the person's.
    init(_ record: SessionRecord, _ state: LiftApp.ReadState, catalog: ExerciseCatalog, zone: TimeZone) throws(LiftCoreError) {
        let unit = state.gym.unit
        var exercises: [DetailExerciseView] = []
        for log in record.exercises {
            let exercise = catalog.resolve(log.exerciseID)
            var sets: [DetailSetView] = []
            for index in log.sets.indices { sets.append(try DetailSetView(index, in: log.sets, exercise: exercise, unit: unit)) }
            exercises.append(DetailExerciseView(name: exercise.name, sets: sets))
        }
        let distance = (state.profile?.units ?? UnitPreference()).distance
        var cardio: [DetailCardioView] = []
        for log in record.conditioning {
            let exercise = catalog.resolve(log.exerciseID)
            cardio.append(
                DetailCardioView(
                    name: exercise.name, summary: log.summary(exercise.conditioning?.progression, distance: distance),
                    averageBpm: try LiveSessionBuilder.finite(log.averageHeartRate).map { Int($0) }, howItWent: log.rating.map(CardioText.rating)))
        }
        let fahrenheit = (state.profile?.units.weight ?? unit) == .lb
        var heat: [DetailHeatView] = []
        for log in record.heat ?? [] {
            guard let minutes = try LiveSessionBuilder.finite(log.minutes) else { continue }
            heat.append(
                DetailHeatView(
                    name: catalog.resolve(log.exerciseID).name, minutes: minutes,
                    temperature: try LiveSessionBuilder.finite(log.temperatureC).map { HeatEntry.shown($0, fahrenheit: fahrenheit) },
                    fahrenheit: fahrenheit, rating: log.rating?.rawValue))
        }
        self.init(
            found: true, id: record.id.uuidString, title: record.title, day: Day(record.start, timeZone: zone).iso, minutes: record.minutes,
            workSets: record.workSetCount, device: record.elsewhere, feeling: record.feedback.map(FeelingView.init), exercises: exercises,
            cardio: cardio, tests: record.tests.map { DetailTestView(name: $0.test.label, words: $0.words) }, heat: heat)
    }
}

extension FeelingView {
    init(_ feedback: SessionFeedback) {
        self.init(
            energy: SessionDetailFacts.energyIndex(feedback.energy), soreness: SessionDetailFacts.sorenessIndex(feedback.soreness),
            jointPain: feedback.jointPain.map(\.label))
    }
}

extension DetailSetView {
    init(_ index: Int, in sets: [LoggedSet], exercise: Exercise, unit: WeightUnit) throws(LiftCoreError) {
        let set = sets[index]
        let (badge, number): (String, Int?) =
            switch SessionDetailFacts.badge(index, in: sets) {
            case .warmup: ("warmup", nil)
            case .fast: ("fast", nil)
            case .number(let number): ("number", number)
            }
        // As its row draws it, as an exercise's best sets are.
        let facts = SetLineFacts.value(
            loadKg: set.loadKg, reps: set.reps, seconds: set.seconds, parts: set.parts, style: set.style, exercise: exercise, unit: unit)
        self.init(
            badge: badge, number: number, line: try SetLineView(facts, plus: false, unit: unit),
            quiet: !set.kind.countsAsWork, rating: set.rating?.rawValue, ratingLabel: set.rating?.label,
            kindLabel: set.rating == nil && set.kind != .warmup ? set.kind.label : nil)
    }
}
