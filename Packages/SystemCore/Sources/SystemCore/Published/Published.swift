import Foundation

// What the apps publish for each other in the shared container: sessions, summaries, the training
// calendar and nutrition. Each app still works on its own without any of it.

public enum QuestStatus: String, Codable, Sendable, CaseIterable { case open, done, skipped }

/// One concrete action. Every insight ends in one, or it isn't shown.
public struct Quest: Hashable, Codable, Sendable, Identifiable {
    public var id: String
    public var title: String
    public var detail: String
    public var stat: StatKind
    public var source: AppID
    public var minutes: Int?
    public var day: Day
    public var timeOfDay: TimeOfDay?
    public var status: QuestStatus
    /// Higher comes first when the day's quests are capped.
    public var priority: Double

    public init(
        id: String, title: String, detail: String = "", stat: StatKind, source: AppID, minutes: Int? = nil, day: Day,
        timeOfDay: TimeOfDay? = nil, status: QuestStatus = .open, priority: Double = 0
    ) {
        self.id = id
        self.title = title
        self.detail = detail
        self.stat = stat
        self.source = source
        self.minutes = minutes
        self.day = day
        self.timeOfDay = timeOfDay
        self.status = status
        self.priority = priority
    }
}

public enum Quests {
    /// About three a day, never more.
    public static let dailyCap = 3

    /// The day's quests: open ones, highest priority first, one per stat where possible, capped.
    public static func forDay(_ day: Day, from quests: [Quest], cap: Int = dailyCap) -> [Quest] {
        let open = quests.filter { $0.day == day && $0.status == .open }.sorted { $0.priority > $1.priority }
        var picked: [Quest] = []
        var stats: Set<StatKind> = []
        for quest in open where !stats.contains(quest.stat) && picked.count < cap {
            picked.append(quest)
            stats.insert(quest.stat)
        }
        for quest in open where !picked.contains(quest) && picked.count < cap { picked.append(quest) }
        return picked
    }
}

public enum Trajectory: String, Codable, Sendable, CaseIterable {
    case ahead, onPace, stalled, regressing, notEnoughData

    public var label: String {
        switch self {
        case .ahead: "Ahead"
        case .onPace: "On pace"
        case .stalled: "Stalled"
        case .regressing: "Regressing"
        case .notEnoughData: "Not enough data yet"
        }
    }
}

/// The shared format every app writes: a session happened, here are the metrics.
public enum SessionKind: String, Codable, Sendable, CaseIterable {
    case strength, conditioning, mobility, benchmark, activity, nutrition
}

public struct SessionSummary: Hashable, Codable, Sendable, Identifiable {
    public var id: UUID
    public var app: AppID
    public var kind: SessionKind
    public var activity: ActivityType?
    public var start: Date
    public var minutes: Int
    public var metrics: [String: Double]
    public var fatigue: FatigueLoad
    public var statCredit: [StatKind: Double]
    /// Part of the plan (for Discipline), as opposed to extra.
    public var planned: Bool

    public init(
        id: UUID, app: AppID, kind: SessionKind, activity: ActivityType? = nil, start: Date, minutes: Int,
        metrics: [String: Double] = [:], fatigue: FatigueLoad = .zero, statCredit: [StatKind: Double] = [:], planned: Bool
    ) {
        self.id = id
        self.app = app
        self.kind = kind
        self.activity = activity
        self.start = start
        self.minutes = minutes
        self.metrics = metrics
        self.fatigue = fatigue
        self.statCredit = statCredit
        self.planned = planned
    }

    public var day: Day { Day(start) }
}

extension SessionSummary {
    /// As the app that published it wrote it, with a million minutes at most, as its sessions have: they're added up here, and more
    /// is from a damaged backup restored there.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        app = try c.decode(AppID.self, forKey: .app)
        kind = try c.decode(SessionKind.self, forKey: .kind)
        activity = try c.decodeIfPresent(ActivityType.self, forKey: .activity)
        start = try c.decode(Date.self, forKey: .start)
        minutes = clamp(try c.decode(Int.self, forKey: .minutes), 0, 1_000_000)
        metrics = try c.decode([String: Double].self, forKey: .metrics)
        fatigue = try c.decode(FatigueLoad.self, forKey: .fatigue)
        statCredit = try c.decode([StatKind: Double].self, forKey: .statCredit)
        planned = try c.decode(Bool.self, forKey: .planned)
    }
}

/// A stat as one app sees it. `StatsBoard` combines them; there's no overall level.
public struct StatReading: Hashable, Codable, Sendable {
    public var stat: StatKind
    /// 0–100 where available.
    public var score: Double?
    public var label: String
    public var trend: Trajectory
    public var updated: Date

    public init(stat: StatKind, score: Double?, label: String, trend: Trajectory, updated: Date = Date()) {
        self.stat = stat
        self.score = score
        self.label = label
        self.trend = trend
        self.updated = updated
    }
}

extension StatReading {
    /// As the app that published it wrote it, within a thousand: a score is out of a hundred, a lift past every standard a little
    /// over, and it's said as a whole number, which one from a damaged backup needn't be.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        stat = try c.decode(StatKind.self, forKey: .stat)
        score = try c.decodeIfPresent(Double.self, forKey: .score).map { clamp($0, 0, 1_000) }
        label = try c.decode(String.self, forKey: .label)
        trend = try c.decode(Trajectory.self, forKey: .trend)
        updated = try c.decode(Date.self, forKey: .updated)
    }
}

/// System-wide deloads: one coordinated week across all apps, set by the training calendar.
public struct SystemCalendar: Hashable, Codable, Sendable {
    public var currentBlock: DayRange?
    public var deloads: [DayRange]
    public var checkIns: [Day]
    public var updated: Date
    public var publishedBy: AppID

    public init(currentBlock: DayRange?, deloads: [DayRange], checkIns: [Day], updated: Date = Date(), publishedBy: AppID) {
        self.currentBlock = currentBlock
        self.deloads = deloads
        self.checkIns = checkIns
        self.updated = updated
        self.publishedBy = publishedBy
    }

    public func isDeload(_ day: Day) -> Bool { deloads.contains { $0.contains(day) } }
}

/// What Stadig Macro publishes, read by Stadig Lift when present.
public struct NutritionDay: Hashable, Codable, Sendable {
    public var day: Day
    public var logged: Bool
    public var proteinHit: Bool?
    public var caloriesHit: Bool?

    public init(day: Day, logged: Bool, proteinHit: Bool?, caloriesHit: Bool?) {
        self.day = day
        self.logged = logged
        self.proteinHit = proteinHit
        self.caloriesHit = caloriesHit
    }
}

public struct NutritionSummary: Hashable, Codable, Sendable {
    /// Still 1 with `fast` and `upcoming` added: they're optional, so a reader that doesn't know them
    /// skips them and one that does reads older files as neither. A bump would stop older apps
    /// reading the file at all.
    public static let schemaVersion = 1

    public var phase: NutritionPhase?
    /// The plan's phases after this one, in order: Stadig Lift fits its blocks to them. Nil in files
    /// written before it, and empty once the plan's last phase is under way.
    public var upcoming: [NutritionPhase]?
    public var maintenanceKcal: Double?
    public var days: [NutritionDay]
    /// The fast running in Stadig Macro, while meal timing is on; nil otherwise, and in files written
    /// before fasts.
    public var fast: PublishedFast?
    public var updated: Date

    public init(
        phase: NutritionPhase?, upcoming: [NutritionPhase]? = nil, maintenanceKcal: Double?, days: [NutritionDay], fast: PublishedFast? = nil,
        updated: Date = Date()
    ) {
        self.phase = phase
        self.upcoming = upcoming
        self.maintenanceKcal = maintenanceKcal
        self.days = days
        self.fast = fast
        self.updated = updated
    }

    /// Stadig Macro's plan from the phase now on.
    public var plan: [NutritionPhase] { (phase.map { [$0] } ?? []) + (upcoming ?? []) }

    /// Protein-target days among logged days in a window. Days not logged are unknown, not misses.
    public func proteinHits(in range: DayRange) -> (hit: Int, known: Int) {
        let known = days.filter { range.contains($0.day) && $0.logged && $0.proteinHit != nil }
        return (known.filter { $0.proteinHit == true }.count, known.count)
    }
}

/// A fast someone is running, as Stadig Macro publishes it: when it began and its goal.
public struct PublishedFast: Hashable, Codable, Sendable {
    public var start: Date
    public var goalHours: Double

    public init(start: Date, goalHours: Double) {
        self.start = start
        self.goalHours = goalHours
    }

    public var goalEnd: Date { start.addingTimeInterval(goalHours * 3600) }

    public func hours(at date: Date) -> Double { max(0, date.timeIntervalSince(start) / 3600) }
}

/// What each app publishes to the shared container for the other: small, recent and
/// self-describing. The app's own database stays private.
public struct AppSummary: Hashable, Codable, Sendable {
    /// Version 2 is Stadig Lift's alone: the mobility tests with no tape measure, which copies of
    /// either app from before them can't decode. Version 1 files decode as they are. Stadig Macro's
    /// summary carries no mobility, so it stays at 1 and an older Stadig Lift still reads it.
    public static func schemaVersion(of app: AppID) -> Int { app == .liftTrack ? 2 : 1 }

    public var app: AppID
    public var updated: Date
    public var stats: [StatReading]
    /// The last few weeks of sessions, in the shared format.
    public var sessions: [SessionSummary]
    /// The day's quests. Nothing reads them from the file now; they stay so the payload keeps the
    /// shape every copy of either app reads.
    public var quests: [Quest]
    public var strength: StrengthProfile?
    public var fatigue: FatigueStatus?
    public var discipline: DisciplineScore?
    public var measurements: BodyMeasurements?
    /// Whether fat loss or building would do more for proportions (Stadig Lift), for the phase planner.
    public var physique: PhysiqueDirection?
    /// What each mobility test counts as today (Stadig Lift), in the tests' order.
    public var mobility: [MobilityResult]
    public var benchmarks: [BenchmarkResult]
    public var stalls: [StallReport]
    /// The nutrition phase the app planned around, and where it came from.
    public var phaseUsed: NutritionPhase?
    /// Daily steps and the step aim (Stadig Lift).
    public var steps: StepSummary?

    public init(
        app: AppID, updated: Date = Date(), stats: [StatReading] = [], sessions: [SessionSummary] = [], quests: [Quest] = [],
        strength: StrengthProfile? = nil, fatigue: FatigueStatus? = nil, discipline: DisciplineScore? = nil,
        measurements: BodyMeasurements? = nil, physique: PhysiqueDirection? = nil, mobility: [MobilityResult] = [],
        benchmarks: [BenchmarkResult] = [], stalls: [StallReport] = [], phaseUsed: NutritionPhase? = nil, steps: StepSummary? = nil
    ) {
        self.app = app
        self.updated = updated
        self.stats = stats
        self.sessions = sessions
        self.quests = quests
        self.strength = strength
        self.fatigue = fatigue
        self.discipline = discipline
        self.measurements = measurements
        self.physique = physique
        self.mobility = mobility
        self.benchmarks = benchmarks
        self.stalls = stalls
        self.phaseUsed = phaseUsed
        self.steps = steps
    }
}

extension NutritionSummary {
    /// Past this a published fast was forgotten, not kept: Stadig Macro's longest goal is a week, and this is a day over it.
    static let longestFastHours = 192.0

    /// The plan as far as it still says something about now: nil once Stadig Macro last changed it more than `StatsBoard.staleDays` ago, when the
    /// app may be gone, and without its fast when that began over eight days ago or at no real date. Its phase is the last that has begun:
    /// Stadig Macro publishes the next one when it's opened, and until then `phase` is the one before, whose end has passed.
    ///
    /// For Android, which will ask it. The iPhone goes by a plan, and warns of a fast, for as long as the file is there.
    public func inForce(today: Day, now: Date, timeZone: TimeZone) -> NutritionSummary? {
        guard Day(updated, timeZone: timeZone).days(until: today) <= StatsBoard.staleDays else { return nil }
        var summary = self
        if let fast, fast.start.storedMilliseconds == nil || now.timeIntervalSince(fast.start) > Self.longestFastHours * 3600 { summary.fast = nil }
        // By their days, as `BlockScheduler` takes a plan: they're in order in a file Stadig Macro wrote, and needn't be in a damaged one.
        func hasBegun(_ phase: NutritionPhase) -> Bool { phase.start.map { $0 <= today } ?? false }
        if let last = plan.filter(hasBegun).max(by: { ($0.start ?? today) < ($1.start ?? today) }) {
            (summary.phase, summary.upcoming) = (last, upcoming?.filter { !hasBegun($0) })
        }
        return summary
    }
}

extension AppSummary {
    /// Whether it still says something about now: one older than `StatsBoard.staleDays` may be from an app that's gone.
    public func isFresh(today: Day, timeZone: TimeZone) -> Bool { Day(updated, timeZone: timeZone).days(until: today) <= StatsBoard.staleDays }
}
