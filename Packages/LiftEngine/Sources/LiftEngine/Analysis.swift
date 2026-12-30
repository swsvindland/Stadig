import ExerciseLibrary
import Foundation
import SystemCore

/// Everything Stadig Lift knows, as plain values.
public struct LiftState: Sendable {
    public var profile: SharedProfile
    public var settings: LiftSettings
    public var gym: Gym
    public var catalog: ExerciseCatalog
    public var sessions: [SessionRecord]
    public var activities: [ActivityLog]
    public var measurements: [BodyMeasurements]
    public var mobility: [MobilityResult]
    public var benchmarks: [BenchmarkResult]
    public var mesocycles: [Mesocycle]
    public var lifeModes: [LifeModePeriod]
    public var recovery: [RecoveryDay]
    /// Daily steps from Health, today's so far included.
    public var steps: [StepDay]
    /// The latest body weight in Health.
    public var bodyweightKg: Double?
    /// When Health's weight was measured; nil when not known, and then it counts as current.
    public var bodyweightDate: Date?
    /// A body-fat sample from Health in the last two weeks.
    public var bodyFatPercent: Double?
    public var vo2Max: Double?
    public var restingHeartRate: Double?
    /// Stadig Macro's summary, when it's installed.
    public var nutrition: NutritionSummary?
    /// The answers to the week's questions, a record a week.
    public var weeks: [WeekAnswers]
    public var today: Day
    /// The moment the analysis is for, on `today`: how far into a fast it is.
    public var now: Date

    public init(
        profile: SharedProfile, settings: LiftSettings, gym: Gym, catalog: ExerciseCatalog, sessions: [SessionRecord] = [],
        activities: [ActivityLog] = [], measurements: [BodyMeasurements] = [], mobility: [MobilityResult] = [],
        benchmarks: [BenchmarkResult] = [], mesocycles: [Mesocycle] = [], lifeModes: [LifeModePeriod] = [],
        recovery: [RecoveryDay] = [], steps: [StepDay] = [], bodyweightKg: Double? = nil, bodyweightDate: Date? = nil,
        bodyFatPercent: Double? = nil, vo2Max: Double? = nil, restingHeartRate: Double? = nil, nutrition: NutritionSummary? = nil,
        weeks: [WeekAnswers] = [], today: Day = .today, now: Date = Date()
    ) {
        self.profile = profile
        self.settings = settings
        self.gym = gym
        self.catalog = catalog
        self.sessions = sessions
        self.activities = activities
        self.measurements = measurements
        self.mobility = mobility
        self.benchmarks = benchmarks
        self.mesocycles = mesocycles
        // Deleted periods travel as tombstones so the delete reaches every app; the engine never sees them.
        self.lifeModes = lifeModes.live
        self.recovery = recovery
        self.steps = steps
        self.bodyweightKg = bodyweightKg
        self.bodyweightDate = bodyweightDate
        self.bodyFatPercent = bodyFatPercent
        self.vo2Max = vo2Max
        self.restingHeartRate = restingHeartRate
        self.nutrition = nutrition
        self.weeks = weeks
        self.today = today
        self.now = now
    }

    /// Body weight as last measured: Health's, or the latest typed on the tape when that's from a
    /// later day (a Health weight from months ago doesn't beat one typed this morning). Health's on
    /// the same day, or when its date isn't known. Nil when there's neither.
    public var measuredBodyweight: Double? {
        let typed = measurements.sorted { $0.day < $1.day }.last { $0.weightKg != nil }
        guard let bodyweightKg else { return typed?.weightKg }
        if let typed, let bodyweightDate, typed.day > Day(bodyweightDate) { return typed.weightKg }
        return bodyweightKg
    }

    /// Body weight for standards and bodyweight exercises: as last measured, else a guess.
    public var effectiveBodyweight: Double { measuredBodyweight ?? (profile.sex == .female ? 65 : 80) }

    public var phase: NutritionPhase { PhaseResolver.current(published: nutrition?.phase, selfReported: settings.selfReportedPhase) }

    /// When the current phase began, for the step aim's usual count: Stadig Macro's phase start, else
    /// when the phase answer last changed, else when training here began.
    public var phaseStart: Day? {
        if let published = nutrition?.phase {
            if let start = published.start { return start }
        } else if settings.selfReportedPhase != nil, let since = settings.selfReportedPhaseSince {
            return since
        }
        return settings.assessmentStart ?? settings.onboardedAt.map { Day($0) }
    }

    /// The first day of steps the analysis needs: four weeks before the phase began (within a
    /// year), and at least the last eight weeks.
    public var stepsNeededSince: Day {
        let recent = today.adding(days: -56)
        guard let start = phaseStart else { return recent }
        return max(today.adding(days: -365), min(recent, start.adding(days: -28)))
    }

    /// Days of illness: their steps say nothing about habits.
    var illnessDays: Set<Day> {
        var days = Set<Day>()
        for period in lifeModes {
            if case .illness = period.kind { days.formUnion(period.range(openUntil: today).days) }
        }
        return days
    }
}

/// A prescriptive insight: every one ends in a concrete action, or it isn't shown.
public struct NextAction: Hashable, Sendable, Identifiable {
    public enum Kind: String, Sendable { case stall, deloadEarly, checkIn, measure, mobility, conditioning, smallerPlan, physio, generate, fasting }

    public var id: String
    public var kind: Kind
    public var stat: StatKind
    public var title: String
    /// What was seen, in neutral words.
    public var detail: String
    /// The thing to do.
    public var action: String
    public var priority: Double
}

/// Today's slot in the program.
public struct NextSession: Hashable, Sendable {
    public var mesocycle: Mesocycle
    public var day: PlannedDay
    public var dayIndex: Int
    /// Whether today is one of the person's training days with sessions still to do this week.
    public var scheduledToday: Bool
    public var doneThisWeek: Int
    public var plannedThisWeek: Int
    /// The next training day, when today isn't one: in the week to come, and not in a trip. Nil when a trip has them all.
    public var nextDay: Day?

    /// The day after this one in rotation: what's next once this one is done.
    public var followingDay: PlannedDay { mesocycle.days[(dayIndex + 1) % mesocycle.days.count] }
}

public struct LiftAnalysis: Sendable {
    public var trust: TrustState
    public var history: [String: [LoggedSet]]
    public var strength: StrengthProfile
    public var stalls: [StallReport]
    public var fatigue: FatigueAssessment
    public var discipline: DisciplineScore
    public var physique: PhysiqueAnalysis
    public var agility: AgilityAnalysis
    public var endurance: EnduranceAnalysis
    public var phase: NutritionPhase
    public var life: LifeModeEffects
    /// The current mesocycle as stored: the latest one started (a next block planned ahead waits for
    /// its start). What "Deload now" and the next block's planning edit and save.
    public var mesocycle: Mesocycle?
    /// The current block after vacations: what the calendar, the Plan screen and today's session follow.
    public var block: TrainingBlock?
    /// A block accepted to start after the current one, as stored: what's rebuilt, compared and saved. What's said of its days is
    /// `waiting`'s.
    public var upcoming: Mesocycle?
    /// The stored block with its deload moved to today, when the Fatigue Budget calls for one after two
    /// loading weeks: what "Deload now" saves as the mesocycle's block (or its deload start, end and
    /// reason). In the stored block's dates, so a block a vacation pushed back still deloads today once
    /// reshaped. Not the plan until it's taken.
    public var suggestedDeload: TrainingBlock?
    public var next: NextSession?
    public var assessment: AssessmentStatus?
    public var actions: [NextAction]
    public var quests: [Quest]
    public var calendar: SystemCalendar
    public var adherence: [AdherenceItem]
    /// Every sauna and steam session, oldest first.
    public var heat: [HeatLog] = []
    /// Each cardio piece's logs, oldest first.
    public var cardio: [String: [ConditioningLog]] = [:]
    /// The daily step aim, when Health has enough steps to know the usual count.
    public var steps: StepAim?
    /// The week's questions, while there's a week to ask about (`WeekReview.due`).
    public var week: WeekReview?
    /// Steps of sets today's sessions get from the week's questions (`VolumeSteps`): none outside a
    /// block's loading, while easing in, or while the Fatigue Budget says strained or worse.
    public var volumeSteps = 0
    /// The rest each lift has learned from how the person does on it (`RestHabits`).
    public var learnedRests: [String: LearnedRest] = [:]
    /// The day each mobility drill was last done, so a session's are the ones that have waited longest.
    public var drillsDone: [String: Day] = [:]
    /// The trips the blocks are reshaped around, an open one up to today.
    public var vacations: [DayRange] = []
    /// Each lift's best estimate in every session, oldest first, by its own load basis and `trust`
    /// (`StrengthEstimator.sessionBests`), so nothing that follows reads the whole history again.
    public var bests: [String: [(day: Day, e1rm: Double)]] = [:]

    /// A stored block as its trips leave it, by the rule the block running now goes by.
    public func reshaped(_ mesocycle: Mesocycle) -> Mesocycle { mesocycle.reshaped(around: vacations) }

    /// The block that waits for its start, as its trips leave it. Every date that's said of it is this one's: a trip over its first days
    /// has it start after them.
    public var waiting: Mesocycle? { upcoming.map(reshaped) }

    /// The day a replan's sheet says its block starts. For the waiting block, rebuilt for its start, that's `waiting`'s. Any other starts
    /// where the block running now stops, which the same sentence says, so it's the target's own.
    public func shownStart(of target: ReplanTarget) -> Day {
        target.effect == .waiting ? waiting?.block.start ?? target.start : target.start
    }

    /// Whether "Plan the next block" is offered on `today`: the assessment is done (or can finish early), or
    /// the block is over or in the last days of its deload, and no next block is waiting already.
    public func nextBlockOffered(today: Day) -> Bool {
        guard let block, upcoming == nil else { return false }
        let assessmentDone = assessment.map { $0.complete || $0.canFinishEarly } ?? false
        let ending = today > block.end || block.week(of: today) == .deload && today.days(until: block.end) <= 2
        return assessmentDone || ending
    }
}

extension Mesocycle {
    /// As the trips leave it (`BlockScheduler.reflow`): its dates, and why when they moved. All else of it stays.
    func reshaped(around vacations: [DayRange]) -> Mesocycle {
        var reshaped = self
        reshaped.block = BlockScheduler.reflow(block, vacations: vacations)
        return reshaped
    }
}

public enum Analyst {
    public static func analyse(_ state: LiftState) -> LiftAnalysis {
        let today = state.today
        let sessions = state.sessions.sorted { $0.start < $1.start }
        // By each set's own exercise: sessions saved before a mid-exercise swap was split into two logs
        // hold both exercises' sets under the replacement.
        var history: [String: [LoggedSet]] = [:]
        for session in sessions {
            for log in session.exercises {
                for set in log.sets { history[set.exerciseID, default: []].append(set) }
            }
        }

        // Trust is rebuilt from the evidence every time, so every device agrees.
        var trust = TrustState(experience: state.profile.experience)
        trust.record(newestFirst: sessions.reversed().lazy.flatMap { $0.exercises.reversed() }) { log in
            log.sets.groupedByExercise().flatMap { Calibration.observations(sets: $0.sets, exercise: state.catalog.resolve($0.exerciseID)) }
        }

        let bodyweight = state.effectiveBodyweight
        var traits: [String: any ExerciseTraits] = [:]
        for id in history.keys { traits[id] = state.catalog.resolve(id) }
        let strength = StrengthEstimator.profile(
            history: history, exercises: traits, trust: trust, bodyweightKg: bodyweight,
            sex: state.profile.sex, today: today)

        // Every lift's best of each session, worked out once: the trend, the stalls and the summary read it.
        let reading = trust.reading
        var bests: [String: [(day: Day, e1rm: Double)]] = [:]
        for (id, sets) in history {
            bests[id] = StrengthEstimator.sessionBests(sets, basis: state.catalog.resolve(id).loadBasis, reading: reading)
        }

        // Fatigue: lifting, conditioning and everything outside, with feedback and recovery. The budget
        // looks back four weeks, so older sessions aren't costed.
        let fatigueStart = FatigueBudget.start(today: today)
        let costed = sessions.filter { $0.start >= fatigueStart.beforeAnywhere && $0.day >= fatigueStart }
        var events: [FatigueEvent] = costed.map { session in
            var load = FatigueLoad.zero
            for set in session.sets { load = load + FatigueBudget.cost(of: set, exercise: state.catalog.resolve(set.exerciseID)) }
            for c in session.conditioning { load = load + FatigueBudget.conditioningCost(minutes: c.minutes, zone: c.zone) }
            return FatigueEvent(day: session.day, load: load, feedback: session.feedback)
        }
        events += state.activities.map { FatigueEvent(day: $0.day, load: $0.fatigue) }
        // Steps: an aim from the usual count and the phase; long unlogged days on foot spend the budget.
        let stepAim = state.phaseStart.flatMap { anchor in
            Steps.aim(
                days: state.steps, anchor: anchor, energy: state.phase.kind.energy, age: state.profile.age(on: today), today: today,
                exempt: state.illnessDays)
        }
        if let stepAim {
            let logged = Set(state.activities.map(\.day))
            let walking = ActivityType.walking.hourlyFatigue
            events += Steps.longDays(state.steps.filter { $0.day < today }, baseline: stepAim.baseline, skipping: logged).map { long in
                let hours = Double(long.minutes) / 60
                return FatigueEvent(
                    day: long.day,
                    load: FatigueLoad(
                        systemic: walking.systemic * hours,
                        local: walking.local.mapValues { $0 * hours }))
            }
        }
        let lifeStress = LifeModes.lifeStress(in: DayRange(today.adding(days: -27), today), periods: state.lifeModes)
        let trend = FatigueBudget.performanceTrend(history.keys.map { bests[$0] ?? [] }, today: today)
        let fatigue = FatigueBudget.assess(events: events, recovery: state.recovery, lifeStress: lifeStress, performanceTrend: trend, today: today)

        let phase = state.phase
        let life = LifeModes.effects(on: today, periods: state.lifeModes)

        let ordered = inOrder(state.mesocycles)
        let mesocycle = current(ordered, on: today)
        // The next start after that, by the same rule: an earlier plan for that start is superseded.
        let later = ordered.filter { $0.block.start > max(today, mesocycle?.block.start ?? today) }
        let upcoming = later.last { $0.block.start == later.first?.block.start }
        // Reshaped around vacations. The planner, the widget and the assessment read the block from
        // the mesocycle, so they get the reshaped one too and agree with the calendar.
        let vacations = PlanFacts.vacations(state.lifeModes, today: today)
        let reshaped = mesocycle?.reshaped(around: vacations)
        let block = reshaped?.block

        // Stalls, read by phase and fatigue.
        var stalls: [StallReport] = []
        if let mesocycle {
            for slot in mesocycle.days.flatMap(\.strengthSlots) where !stalls.contains(where: { $0.exerciseID == slot.exerciseID }) {
                let exercise = state.catalog.resolve(slot.exerciseID)
                let context = ProgressionContext(
                    exercise: exercise, increments: state.gym.increments(for: exercise), trust: trust,
                    phase: phase.effects, bodyweightKg: bodyweight, history: history[exercise.id] ?? [])
                if let stall = Stalls.detect(
                    context, bests: bests[exercise.id] ?? [], sets: slot.sets(week: 0), repRange: slot.repRange, today: today, phase: phase.effects,
                    beatUp: fatigue.action != .none)
                {
                    stalls.append(stall)
                }
            }
        }

        let physique = Physique.analyse(
            state.measurements, sex: state.profile.sex, heightCm: state.profile.heightCm,
            weightKg: state.measuredBodyweight, measuredBodyFat: state.bodyFatPercent,
            targets: state.settings.proportionTargets)
        let agility = Agility.analyse(state.mobilityResults, today: today)
        let conditioningMinutes =
            Double(sessions.filter { $0.day > today.adding(days: -28) }.flatMap(\.conditioning).map(\.minutes).reduce(0, +))
            + Double(
                state.activities.filter { $0.day > today.adding(days: -28) && ($0.type.statCredit[.endurance] ?? 0) > 0 }.map(\.minutes).reduce(0, +))
        let hrrPoints = sessions.flatMap { session in session.sets.compactMap { set in set.heartRateDrop60.map { (day: session.day, drop: $0) } } }
        let endurance = Endurance.analyse(
            vo2Max: state.vo2Max, restingHeartRate: state.restingHeartRate, benchmarks: state.benchmarks,
            hrrTrend: HeartRateRecovery.trend(hrrPoints), weeklyConditioningMinutes: conditioningMinutes / 4,
            sex: state.profile.sex, age: state.profile.age(on: today))

        // Discipline: the plan, not perfection.
        let adherence = adherenceItems(state, sessions: sessions, block: block, today: today)
        let window = Discipline.window(ending: today)
        let discipline = Discipline.score(adherence, exempt: LifeModes.exemptDays(in: window, periods: state.lifeModes), window: window)

        var next: NextSession?
        if let reshaped, !reshaped.days.isEmpty {
            // A trip with no end yet runs on past the days looked at.
            next = nextSession(
                reshaped, sessions: sessions, profile: state.profile,
                vacations: PlanFacts.vacations(state.lifeModes, today: today.adding(days: 7)), today: today)
        }
        var assessment: AssessmentStatus?
        if let reshaped, reshaped.block.kind == .assessment {
            assessment = Assessment.status(reshaped, sessions: sessions, trust: trust, strength: strength, catalog: state.catalog, today: today)
        }

        // An early deload, when the budget says so: offered, and only the plan once it's taken, so the
        // calendar the other apps read never shows a deload the sessions don't have. Judged on the
        // reshaped block, but saved on the stored one, which a vacation at its start still pushes back:
        // its dates go back by as much, so once reshaped again the deload starts today.
        var suggestedDeload: TrainingBlock?
        if let stored = mesocycle?.block, let block, let moved = BlockScheduler.deloadEarly(block, today: today, fatigue: fatigue) {
            let shift = stored.start.days(until: block.start)
            var taken = stored
            taken.deloadStart = moved.deloadStart?.adding(days: -shift)
            taken.endOverride = moved.endOverride?.adding(days: -shift)
            taken.deloadReason = moved.deloadReason
            if BlockScheduler.reflow(taken, vacations: vacations).week(of: today) == .deload { suggestedDeload = taken }
        }

        let calendar = BlockScheduler.calendar(blocks: [block, upcoming?.reshaped(around: vacations).block].compactMap { $0 }, today: today)
        var analysis = LiftAnalysis(
            trust: trust, history: history, strength: strength, stalls: stalls, fatigue: fatigue, discipline: discipline,
            physique: physique, agility: agility, endurance: endurance, phase: phase, life: life, mesocycle: mesocycle,
            block: block, upcoming: upcoming, suggestedDeload: suggestedDeload, next: next, assessment: assessment,
            actions: [], quests: [], calendar: calendar, adherence: adherence)
        analysis.vacations = vacations
        analysis.heat = sessions.flatMap { $0.heat ?? [] }.sorted { $0.date < $1.date }
        analysis.cardio = Dictionary(grouping: sessions.flatMap(\.conditioning), by: \.exerciseID)
        analysis.steps = stepAim
        analysis.week = WeekReview.due(
            today: today, sessions: sessions, activities: state.activities, recurring: state.profile.recurring, answers: state.weeks,
            since: state.settings.onboardedAt.map { Day($0) } ?? Day(state.profile.createdAt))
        analysis.volumeSteps = volumeSteps(state, block: block, phase: phase, life: life, fatigue: fatigue, sessions: sessions)
        analysis.learnedRests = RestHabits.learned(history: history, catalog: state.catalog)
        analysis.drillsDone = LiftAnalysis.drillsDone(in: sessions)
        analysis.bests = bests
        analysis.actions = actions(state, analysis)
        analysis.quests = quests(state, analysis)
        return analysis
    }

    // MARK: Sets from the week's questions

    /// The steps today's week has earned in the current block, or none while easing in (crunch mode,
    /// a head cold, the week back) or while the Fatigue Budget says strained, overreached or deload
    /// early. The deload and blocks that don't climb (the assessment, the minimum dose) are left to
    /// the planner, which knows the day's week of the block.
    static func volumeSteps(
        _ state: LiftState, block: TrainingBlock?, phase: NutritionPhase, life: LifeModeEffects, fatigue: FatigueAssessment,
        sessions: [SessionRecord]
    ) -> Int {
        guard let block, [BlockKind.standard, .neutral].contains(block.kind), !life.minimumEffectiveDose, !life.lightOnly, !life.reentry,
            fatigue.status < .strained, fatigue.action == .none
        else { return 0 }
        let deficit = phase.kind.energy == .deficit
        let answers = Dictionary(state.weeks.map { ($0.week, $0) }, uniquingKeysWith: { a, b in a.updatedAt >= b.updatedAt ? a : b })
        return VolumeSteps.steps(in: block, today: state.today, cap: VolumeSteps.cap(for: phase)) { monday in
            let held = sessions.filter { $0.day >= monday && $0.day <= monday.adding(days: 6) && !$0.workSets.isEmpty }
            return VolumeSteps.reading(answers[monday], sessions: held, deficit: deficit)
        }
    }

    // MARK: Schedule

    /// By their start, and those planned for one start by when they were.
    static func inOrder(_ mesocycles: [Mesocycle]) -> [Mesocycle] {
        mesocycles.sorted { ($0.block.start, $0.createdAt) < ($1.block.start, $1.createdAt) }
    }

    /// The mesocycle in force on `day`, of those in order: the latest one started, so a next block
    /// accepted during the deload waits for its start (and keeps the deload and check-in). Before any
    /// has started, the first one coming. Planned twice for one start, the later plan wins.
    static func current(_ ordered: [Mesocycle], on day: Day) -> Mesocycle? {
        ordered.last { $0.block.start <= day } ?? ordered.last { $0.block.start == ordered.first?.block.start }
    }

    /// The planned sessions done in the week of `day`, up to it. They're the person's, whichever block
    /// they were in: a block starting midweek (replanned, or after an assessment finished early)
    /// doesn't ask for the whole week again.
    static func doneThisWeek(_ sessions: [SessionRecord], on day: Day) -> Int {
        let weekStart = day.startOfWeek
        return sessions.filter { $0.planned && $0.day >= weekStart && $0.day <= day }.count
    }

    /// The next day of the program in rotation: missed days don't skip ahead, they wait. None is expected on the days of `vacations`.
    public static func nextSession(
        _ mesocycle: Mesocycle, sessions: [SessionRecord], profile: SharedProfile, vacations: [DayRange], today: Day
    ) -> NextSession {
        let done = sessions.filter { $0.mesocycleID == mesocycle.id && $0.planned }
        let index = done.count % mesocycle.days.count
        let planned = sessions.filter(\.planned)
        let doneThisWeek = Self.doneThisWeek(sessions, on: today)
        let trainingDays = profile.schedule.trainingDays
        let doneToday = planned.contains { $0.day == today }
        let scheduledToday = trainingDays.contains(today.weekday) && doneThisWeek < profile.schedule.daysPerWeek && !doneToday
        var nextDay: Day?
        if !scheduledToday {
            // Within a week: it's said by its weekday alone, and one further on would read as this week's.
            nextDay = trainingDay(from: today.adding(days: 1), on: trainingDays, vacations: vacations)
                .flatMap { $0 <= today.adding(days: 7) ? $0 : nil }
        }
        return NextSession(
            mesocycle: mesocycle, day: mesocycle.days[index], dayIndex: index, scheduledToday: scheduledToday,
            doneThisWeek: doneThisWeek, plannedThisWeek: profile.schedule.daysPerWeek, nextDay: nextDay)
    }

    /// The first training day from `day` on that isn't in a trip. It goes past a whole trip at once, however long.
    static func trainingDay(from day: Day, on trainingDays: [Weekday], vacations: [DayRange]) -> Day? {
        guard !trainingDays.isEmpty else { return nil }
        var day = day
        while true {
            if let trip = vacations.first(where: { $0.contains(day) }) {
                day = trip.end.adding(days: 1)
            } else if trainingDays.contains(day.weekday) {
                return day
            } else {
                day = day.adding(days: 1)
            }
        }
    }

    /// Planned sessions and declared classes, day by day. A missed session dents the average;
    /// extra sessions beyond the plan earn nothing.
    static func adherenceItems(_ state: LiftState, sessions: [SessionRecord], block: TrainingBlock?, today: Day) -> [AdherenceItem] {
        guard let start = state.settings.assessmentStart ?? state.mesocycles.map(\.block.start).min() else { return [] }
        let window = Discipline.window(ending: today)
        let first = max(start, window.start)
        guard first <= today else { return [] }
        var items: [AdherenceItem] = []
        let schedule = state.profile.schedule
        var week = first.startOfWeek
        while week <= today {
            let weekDays = (0..<7).map { week.adding(days: $0) }
            let trainingDays = weekDays.filter { day in
                day >= first && day <= today && schedule.trainingDays.contains(day.weekday)
                    && LifeModes.effects(on: day, periods: state.lifeModes).trainingExpected
            }
            // Sessions before the window (or the program) opened belong to days that aren't counted.
            let counted = max(week, first)
            let done = sessions.filter { $0.planned && $0.day >= counted && $0.day <= week.adding(days: 6) && $0.day <= today }.count
            // Under none only in a damaged backup, and `prefix` stops the app on it.
            for (i, day) in trainingDays.prefix(max(0, schedule.daysPerWeek)).enumerated() {
                // Today's session isn't missed yet.
                if day == today, done <= i { continue }
                items.append(AdherenceItem(day: day, kind: .session, label: "Planned session", done: done > i))
            }
            week = week.adding(days: 7)
        }
        // Classes count from the first full day: on the day the program starts there's none yet.
        let yesterday = today.adding(days: -1)
        guard first <= yesterday else { return items }
        for recurring in state.profile.recurring {
            for day in DayRange(first, yesterday).days where recurring.weekdays.contains(day.weekday) {
                guard LifeModes.effects(on: day, periods: state.lifeModes).trainingExpected else { continue }
                let attended = state.activities.contains { $0.type == recurring.activity && abs($0.day.days(until: day)) <= 1 }
                // Unlogged classes are unknown, not missed.
                items.append(AdherenceItem(day: day, kind: .declaredClass, label: recurring.activity.label, done: attended ? true : nil))
            }
        }
        return items
    }

    // MARK: Actions

    static func actions(_ state: LiftState, _ a: LiftAnalysis) -> [NextAction] {
        var list: [NextAction] = []
        let today = state.today
        let unit = state.profile.units.weight

        for stall in a.stalls where stall.reading != .expectedInDeficit {
            let exercise = state.catalog.resolve(stall.exerciseID)
            var detail = "\(exercise.name) hasn't set a new best in \(stall.weeks) weeks."
            if let nutrition = state.nutrition {
                let (hit, known) = nutrition.proteinHits(in: DayRange(today.adding(days: -6), today))
                if known >= 4, hit < known - 2 { detail += " Protein was under target \(known - hit) of the last \(known) logged days." }
            }
            let action: String
            if stall.reading == .recovery {
                detail += " You've also been feeling beat up."
                action = "Recovery first: the next block swaps the costliest lifts before cutting any work."
            } else if let s = stall.suggestion, let load = s.loadKg {
                let value = unit.fromKilograms(load)
                action =
                    "Next session, \(value.formatted(.number.precision(.fractionLength(0...1)))) \(unit.symbol) for \(stall.suggestedSets)×\(s.targetReps)."
            } else {
                action = "Next session, add the smallest step and drop to the bottom of the rep range."
            }
            list.append(
                NextAction(
                    id: "stall-\(stall.exerciseID)", kind: .stall, stat: .strength, title: "\(exercise.name) has stalled",
                    detail: detail, action: action, priority: 5 + Double(stall.weeks) * 0.2))
        }

        if a.suggestedDeload != nil {
            list.append(
                NextAction(
                    id: "deload-early", kind: .deloadEarly, stat: .vitality, title: "Deload now",
                    detail: a.fatigue.signals.prefix(3).joined(separator: " "),
                    action: "Take this week as the deload: lighter and shorter, then a fresh block.", priority: 9))
        }

        if let block = a.block, let checkIn = block.checkInDay, block.week(of: today) == .deload {
            let days = today.days(until: checkIn)
            list.append(
                NextAction(
                    id: "check-in-\(checkIn.iso)", kind: .checkIn, stat: .agility, title: "Check-in \(days <= 0 ? "today" : "this week")",
                    detail: "Plain check-ins land at the end of the deload, when you're fresh.",
                    action: "Mobility tests, a \(state.settings.benchmark.label) and measurements.", priority: 7))
        } else if a.mesocycle?.block.kind == .assessment, MobilityTest.current.count - a.agility.counted.count > 1,
            // A session's own test is one area, not the starting point. All but one taken is a check-in
            // from before the upper back had a test.
            let start = a.mesocycle?.block.start,
            start.days(until: today) >= 3
        {
            list.append(
                NextAction(
                    id: "baseline-tests", kind: .checkIn, stat: .agility, title: "Baseline tests",
                    detail: "Six quick mobility tests set the starting point and find your weakest area.",
                    action: "Take the mobility tests after your next session (about 10 minutes).", priority: 6))
        }

        let lastMeasured = state.measurements.map(\.day).max()
        if a.mesocycle != nil, lastMeasured.map({ $0.days(until: today) > 35 }) ?? true {
            list.append(
                NextAction(
                    id: "measure", kind: .measure, stat: .physique, title: "Measurements due",
                    detail: lastMeasured == nil ? "No tape measurements yet." : "It's been over five weeks.",
                    action: "Shoulders, waist, arms and thighs: two minutes with a tape.", priority: 3))
        }

        if !a.agility.seePhysio.isEmpty {
            list.append(
                NextAction(
                    id: "physio", kind: .physio, stat: .agility, title: "See a physio",
                    detail: "\(a.agility.seePhysio.map(\.label).joined(separator: ", ")) hurt or got worse.",
                    action: "Pain or worsening symptoms need a physio, not more stretching.", priority: 8))
        }

        if let band = a.discipline.band, band == .below, (a.discipline.rate ?? 1) < 0.7 {
            list.append(
                NextAction(
                    id: "smaller-plan", kind: .smallerPlan, stat: .discipline, title: "Make it easier to win",
                    detail: "You've done \(a.discipline.completed) of \(a.discipline.planned) planned sessions in four weeks.",
                    action: "Try \(max(2, state.profile.schedule.daysPerWeek - 1)) shorter sessions this week. Showing up is the target, not volume.",
                    priority: 6))
        }

        if let fasting = FastingTraining.note(
            fast: state.nutrition?.fast, next: a.next, deload: a.block?.week(of: today) == .deload,
            trainedToday: state.sessions.contains { $0.day == today },
            usualStart: FastingTraining.usualStart(on: today, sessions: state.sessions), now: state.now)
        {
            list.append(fasting)
        }

        if a.endurance.engineLagging, !state.settings.includeConditioning {
            list.append(
                NextAction(
                    id: "zone2", kind: .conditioning, stat: .endurance, title: "Build the engine",
                    detail: "\(a.endurance.laggingReason ?? "Your aerobic base is light").",
                    action: "Add 20 minutes of easy cardio on a free evening this week.", priority: 2))
        }
        return list.sorted { $0.priority > $1.priority }
    }

    static func quests(_ state: LiftState, _ a: LiftAnalysis) -> [Quest] {
        var list: [Quest] = []
        let today = state.today
        if let next = a.next, next.scheduledToday {
            for overflow in next.day.overflow {
                list.append(
                    Quest(
                        id: "lift-\(today.iso)-\(overflow.kind.rawValue)", title: "\(overflow.title) this evening",
                        detail: "It didn't fit in today's session.", stat: overflow.stat, source: .liftTrack, minutes: overflow.minutes,
                        day: today, timeOfDay: .evening, priority: overflow.stat == .agility ? 2 : 1))
            }
        }
        if let limiter = a.agility.limiter, !list.contains(where: { $0.stat == .agility }), a.next?.scheduledToday != true {
            list.append(
                Quest(
                    id: "lift-\(today.iso)-mobility", title: "10 min \(limiter.label.lowercased()) mobility",
                    detail: "Your weakest mobility test.", stat: .agility, source: .liftTrack, minutes: 10, day: today,
                    timeOfDay: .evening, priority: 1.5))
        }
        if let walk = walkQuest(state, a) { list.append(walk) }
        return Quests.forDay(today, from: list)
    }

    /// A walk on a rest day when the week's steps are behind the aim: the gap to the aim as minutes
    /// of brisk walking. Not on lift or class days, while ill, or with a hip, knee or ankle injury,
    /// and gone once today reaches the aim.
    static func walkQuest(_ state: LiftState, _ a: LiftAnalysis) -> Quest? {
        let today = state.today
        guard let steps = a.steps, steps.actionable, steps.onTrack == false, let recent = steps.recent, (steps.today ?? 0) < steps.aim,
            a.next?.scheduledToday != true, !state.sessions.contains(where: { $0.day == today }),
            !state.profile.recurring.contains(where: { $0.weekdays.contains(today.weekday) }),
            !state.illnessDays.contains(today),
            !a.life.injuries.contains(where: { $0.parts.contains { [.hip, .knee, .ankle].contains($0.joint) } })
        else { return nil }
        let minutes = clamp(Int((Double(steps.gap) / Double(Steps.perMinute) / 5).rounded()) * 5, 10, 40)
        return Quest(
            id: "lift-\(today.iso)-walk", title: "\(minutes)-minute walk",
            detail: "Steps have averaged \(Steps.round(recent, to: 100).formatted()) a day over the last week; the aim is \(steps.aim.formatted()).",
            stat: .vitality, source: .liftTrack, minutes: minutes, day: today, timeOfDay: .evening,
            priority: steps.energy == .deficit ? 1.8 : 1.2)
    }

    // MARK: Publishing

    /// The small summary published to the shared container for Stadig Macro and the stats.
    public static func summary(_ state: LiftState, _ a: LiftAnalysis) -> AppSummary {
        let today = state.today
        var stats: [StatReading] = []
        if let overall = a.strength.overall {
            stats.append(
                StatReading(
                    stat: .strength, score: overall, label: StrengthStandards.level(for: overall),
                    trend: strengthTrend(a)))
        }
        if let score = a.physique.score { stats.append(StatReading(stat: .physique, score: score, label: "Proportions", trend: .notEnoughData)) }
        if let score = a.endurance.score {
            let trend: Trajectory = a.endurance.benchmarkChange.map { $0 > 0.005 ? .onPace : ($0 < -0.01 ? .regressing : .stalled) } ?? .notEnoughData
            stats.append(StatReading(stat: .endurance, score: score, label: "Engine", trend: trend))
        }
        if let score = a.agility.score {
            stats.append(
                StatReading(stat: .agility, score: score, label: a.agility.limiter.map { "Limiter: \($0.label)" } ?? "Mobile", trend: .notEnoughData))
        }
        if let rate = a.discipline.rate {
            stats.append(
                StatReading(
                    stat: .discipline, score: (a.discipline.credit ?? 0) * 100, label: "Training \(Int((rate * 100).rounded()))%",
                    trend: .notEnoughData))
        }
        // Stamped with the day, not the moment, so an unchanged summary compares equal.
        stats = stats.map { reading in
            var reading = reading
            reading.updated = today.date()
            return reading
        }
        let since = today.adding(days: -42)
        let nutritionKnown = state.nutrition?.phase != nil
        var shared: [SessionSummary] = state.sessions.filter { $0.day >= since }.map { session in
            var load = FatigueLoad.zero
            for set in session.sets { load = load + FatigueBudget.cost(of: set, exercise: state.catalog.resolve(set.exerciseID)) }
            return SessionSummary(
                id: session.id, app: .liftTrack, kind: .strength, start: session.start, minutes: session.minutes,
                metrics: ["sets": Double(session.workSetCount), "volumeKg": session.liftedKg, "nutritionKnown": nutritionKnown ? 1 : 0],
                fatigue: load, statCredit: [.strength: 1], planned: session.planned)
        }
        shared += state.activities.filter { $0.day >= since }.map { log in
            SessionSummary(
                id: log.id, app: .liftTrack, kind: .activity, activity: log.type, start: log.start, minutes: log.minutes,
                metrics: ["intensity": Double(log.intensity)], fatigue: log.fatigue, statCredit: log.statCredit, planned: false)
        }
        // Complete days only, so today's climbing count doesn't republish all day.
        let stepDays = state.steps.filter { $0.day >= today.adding(days: -56) && $0.day < today }.sorted { $0.day < $1.day }
        let steps = stepDays.isEmpty ? nil : StepSummary(days: stepDays, aim: a.steps?.aim, baseline: a.steps?.baseline)
        return AppSummary(
            app: .liftTrack, stats: stats, sessions: shared.sorted { $0.start < $1.start }, quests: a.quests,
            strength: a.strength.categories.isEmpty ? nil : a.strength, fatigue: a.fatigue.status, discipline: a.discipline,
            measurements: a.physique.latest, physique: a.physique.latest == nil ? nil : a.physique.direction,
            mobility: a.agility.results, benchmarks: state.benchmarks.suffix(6),
            stalls: a.stalls, phaseUsed: a.phase, steps: steps)
    }

    /// Each exercise's e1RM over its last eight sessions, by its own load basis: assisted lifts get
    /// stronger as the assistance falls, and bodyweight work counts the body.
    static func strengthTrend(_ a: LiftAnalysis) -> Trajectory {
        // In the ids' order, which a sum of doubles can turn on.
        let slopes = a.history.keys.sorted().compactMap { id -> Double? in
            let bests = (a.bests[id] ?? []).suffix(8).map(\.e1rm)
            guard bests.count >= 4, let first = bests.first, first > 0 else { return nil }
            return (bests.map { $0 / first }).slope
        }
        guard let mean = slopes.mean else { return .notEnoughData }
        if mean > 0.002 { return .onPace }
        return mean < -0.004 ? .regressing : .stalled
    }
}
