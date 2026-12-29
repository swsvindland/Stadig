import Foundation
import SystemCore

/// Everything Stadig Macro knows, as plain values.
public struct MacroState: Sendable {
    public var profile: SharedProfile
    public var settings: MacroSettings
    /// What's been eaten by `now`.
    public var entries: [FoodEntry]
    /// Food logged for after `now`, for what runs with the app closed and has to know it's coming.
    public var upcoming: [FoodEntry]
    public var weighIns: [WeighIn]
    public var dayStatus: [DayStatus]
    public var plan: PhasePlan?
    public var lifeModes: [LifeModePeriod]
    /// The training calendar Stadig Lift publishes, for system-wide deloads.
    public var calendar: SystemCalendar?
    /// Stadig Lift's summary, when it's installed: strength, measurements, training days.
    public var lift: AppSummary?
    /// Whether this app can have Stadig Lift's summary and calendar at all, installed or not. Where it
    /// can't, what's said of the plan doesn't ask for a tape there, which would change nothing.
    public var readsLift: Bool
    /// Weekly check-ins, oldest first: the targets in force from each day on.
    public var checkIns: [CheckIn]
    /// The supplement stack, and doses taken or skipped.
    public var supplements: [Supplement]
    public var supplementLogs: [SupplementLog]
    public var water: [WaterLog]
    /// Fasts started on purpose, with a goal.
    public var fasts: [Fast]
    public var today: Day
    /// The moment the analysis is for, on `today`: what "late in the day" is judged by.
    public var now: Date

    public init(
        profile: SharedProfile, settings: MacroSettings, entries: [FoodEntry] = [], weighIns: [WeighIn] = [],
        dayStatus: [DayStatus] = [], plan: PhasePlan? = nil, lifeModes: [LifeModePeriod] = [], calendar: SystemCalendar? = nil,
        lift: AppSummary? = nil, checkIns: [CheckIn] = [], supplements: [Supplement] = [], supplementLogs: [SupplementLog] = [],
        water: [WaterLog] = [], fasts: [Fast] = [], today: Day = .today, now: Date = Date(), readsLift: Bool = true
    ) {
        self.profile = profile
        self.settings = settings
        // Food logged for later hasn't happened: nothing the engine works out sees it until its time.
        let log = FoodLog(entries, now: now)
        self.entries = log.eaten
        upcoming = log.upcoming
        self.weighIns = weighIns
        self.dayStatus = dayStatus
        self.plan = plan
        // Deleted periods travel as tombstones so the delete reaches every app; the engine never sees them.
        self.lifeModes = lifeModes.live
        self.calendar = calendar
        self.lift = lift
        self.readsLift = readsLift
        // Two on one day (a plan started after the day's check-in, or two devices before they
        // synced): the newer one is in force.
        self.checkIns = checkIns.sorted { $0.day != $1.day ? $0.day < $1.day : $0.updatedAt < $1.updatedAt }
        self.supplements = supplements
        self.supplementLogs = supplementLogs
        self.water = water
        self.fasts = fasts
        self.today = today
        self.now = now
    }

    /// Bedtime on a day, from the person's bedtime (after midnight counts as that night).
    public func bedtime(on day: Day, calendar: Calendar = .current) -> Date {
        let minutes = settings.minutes(.bedtime)
        let night = DoseTime.isPastMidnight(bedtime: minutes) ? day.adding(days: 1) : day
        let clock = minutes % (24 * 60)
        // By the clock, not midnight plus so many hours, which is an hour off the days clocks change.
        // A Day is a Gregorian date whatever calendar the phone shows (Buddhist, Japanese), so the
        // clock is read in a Gregorian calendar in the same zone.
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        let c = night.components
        return gregorian.date(from: DateComponents(year: c.year, month: c.month, day: c.day, hour: clock / 60, minute: clock % 60))
            ?? night.date(calendar: calendar).addingTimeInterval(Double(clock) * 60)
    }
}

public struct AssessmentProgress: Hashable, Sendable {
    public var day: Int
    public var totalDays: Int
    public var learned: [String]
    public var complete: Bool
    public var progress: Double { Double(min(day, totalDays)) / Double(max(1, totalDays)) }
}

/// A prescriptive insight: what was seen, then the one thing to do.
public struct MacroAction: Hashable, Sendable, Identifiable {
    public enum Kind: String, Sendable { case weighIn, protein, logYesterday, planReady, whoosh, reviewPlan, weighInSoon, fastWater }

    public var id: String
    public var kind: Kind
    public var title: String
    public var detail: String
    public var action: String
    public var priority: Double
}

public struct MacroAnalysis: Sendable {
    public var trend: WeightTrend
    public var weeklyChange: Double?
    public var maintenance: MaintenanceEstimate
    public var assessment: AssessmentProgress?
    public var plan: PhasePlan?
    public var phase: PlannedPhase?
    public var targets: DailyTargets
    /// All of today's food: what's been eaten (with the doses taken) and what's logged for later.
    /// What's left is counted from it, since food logged ahead is the plan for the rest of the day.
    public var todayIntake: Nutrients
    /// What's been eaten each day, by now: what the check-ins, the estimate and the habit learn from.
    public var intakeByDay: [Day: Nutrients]
    public var discipline: DisciplineScore
    /// Logged days over expected days in the last four weeks: the habit, separate from targets.
    public var loggingRate: Double?
    public var actions: [MacroAction]
    public var life: LifeModeEffects
    public var plannerInput: PlannerInput
    /// Days that teach the estimate: complete (or fasting) with their calories.
    public var usable: [Day: Double]
    /// The targets each usable day of the last four weeks had: its own life modes, check-in and
    /// phase, so a day is judged as it stood, not by today's targets.
    public var dayTargets: [Day: DailyTargets] = [:]
    /// The check-in in force today, as stored: the latest dated on or before it.
    public var checkIn: CheckIn?
    /// The check-in the analysis made, for the app to save: the week's when it's due (made on Sunday,
    /// it's dated the Monday its targets start; made late, the day it's made), or next week's made
    /// again because the phase on its day isn't the one it was made for.
    public var dueCheckIn: CheckIn?
    /// The check-in in force today, counting the one made today only when it's dated today: today's
    /// numbers never come from Monday's, made on Sunday.
    public var checkInToday: CheckIn?
    /// Next week's day, targets and phase, from the Sunday its check-in is made until that Monday.
    public struct NextWeek: Hashable, Sendable {
        /// The day next week's check-in is dated: the Monday its targets start.
        public var day: Day
        /// That day's targets as it will have them: its life modes and a deload included.
        public var targets: DailyTargets
        /// The phase that day, when it's another than today's; nil when today's runs on.
        public var phase: PlannedPhase?

        public init(day: Day, targets: DailyTargets, phase: PlannedPhase?) {
            self.day = day
            self.targets = targets
            self.phase = phase
        }
    }
    /// Set while the newest check-in is dated after today (Sunday, once it's made); nil the rest of
    /// the week.
    public var nextWeek: NextWeek?
    /// The change to the plan the week's check-in found (`CheckIn.planCheck`, on the newest: next
    /// week's from Sunday), as the data has it today, starting on that check-in's day while it's
    /// still ahead or today, else on the next Monday (`PhasePlanner.changeDay`). Nil once it no longer
    /// holds, and until the next check-in after it's used or kept: a rule that starts to hold midweek
    /// waits for the next check-in.
    public var planCheck: PhasePlan?
    /// What Today shows over the day about the week's check-in (`CheckIns.shown`).
    public var weekCheckIn: WeekCheckIn?
    /// The person's own targets, while they're in force over the plan's (`OwnTargets`).
    public var own: OwnTargets.InForce?
    /// The plan's numbers for today, whatever life or a deload is doing and whether or not the
    /// person's own targets are on: what the targets sheet starts from and shows beside, and what
    /// Plan says the plan would set. In the assessment, which sets no calories, maintenance so far
    /// split as the plan would (`planSource`).
    public var planNumbers = MacroTargets(kcal: 0, protein: 0, carbs: 0, fat: 0)
    public var planSource = OwnTargets.Source.plan
    /// How the trend sits against what's aimed for: the phase's rate, or with the person's own
    /// targets on, what their calories aim for once maintenance rests on data (`PhasePace`).
    public var pace: PhasePace.Verdict?
    /// With the person's own targets on, the weekly change in kg their calories aim for from the
    /// maintenance estimate (0 holds).
    public var ownAim: Double?
    /// Body weight to scale targets by.
    public var referenceKg: Double
    /// Resting burn at the trend weight: the floor a cut's calories stop at.
    public var restingKcal: Double
    /// Stadig Lift's deload week, running or next, and what it does to the targets, once there's a
    /// plan; nil with no deload on its calendar.
    public var deload: DeloadWeek?
    /// Vitamins and minerals over the last week of complete days.
    public var micros: MicroReport = .empty
    /// Whole against ultra-processed, and fermented foods, over the same days.
    public var quality: QualityReport = .empty
    /// Today's caffeine and drinks.
    public var caffeine: CaffeineReport?
    public var hydration: HydrationDay?
    /// Every fast, with when it ended; the one running now; and the last meal, which the time since
    /// counts from when no fast is running.
    public var fasts: [FastRun] = []
    public var fast: FastStatus?
    public var lastMeal: Moment?
    /// Today's meals and gaps so far, and the week's pattern.
    public var eatingToday: EatingDay?
    public var mealTiming: MealTimingReport = .empty

    // The managed plan (`ManagedAnalysis.swift`).

    /// What the managed plan reads, with the week's due check-in among its check-ins: what Replan,
    /// Keep cutting and the recommendation start from.
    public var managedInput: ManagedInput?
    /// The plan as the managed rules have it today (`ManagedPlan.update`), for the app to save under
    /// its id; nil when they change nothing, and for a plan the person runs.
    public var managedUpdate: PhasePlan?
    /// How far there is to go, while the goals include Leaner.
    public var finishLine: FinishLine?
    /// What the plan's deload week decided, while that week runs; the finish line's until the person
    /// declines the offer or Leaner leaves their goals.
    public var decision: PlanDecision?
    /// A cut or mini-cut is in force, so the week's check-in asks how the week felt.
    public var asksHowItFelt = false
    /// The goals the plan was made for, when they're no longer the person's.
    public var goalsChange: GoalsChange?
    /// In a cut or mini-cut, the weekly change, as a fraction of body weight, that the calories in
    /// force deliver: slower than the phase asks when resting burn holds them up.
    public var deliveredRate: Double?

    public var remaining: Nutrients? {
        guard let kcal = targets.kcal else { return nil }
        return Nutrients(
            kcal: kcal - todayIntake.kcal, protein: (targets.protein ?? 0) - todayIntake.protein,
            carbs: (targets.carbs ?? 0) - todayIntake.carbs, fat: (targets.fat ?? 0) - todayIntake.fat)
    }
}

public enum MacroAnalyst {
    /// Assessment length: three weeks, two when Health already had a fortnight of weigh-ins.
    public static func assessmentDays(weighInsBeforeStart: Int) -> Int { weighInsBeforeStart >= 10 ? 14 : 21 }

    public static func analyse(_ state: MacroState) -> MacroAnalysis { analyse(state, calendar: .current) }

    /// `calendar` is where the day's 4 AM falls: a separate form, not a default, so `analyse` can
    /// still be passed around as a one-argument function.
    public static func analyse(_ state: MacroState, calendar: Calendar) -> MacroAnalysis {
        let today = state.today
        // Days just back from a trip or illness are water: they don't move the trend.
        var ignored = Set<Day>()
        for period in state.lifeModes {
            switch period.kind {
            case .vacation, .illness:
                if let end = period.end {
                    for d in 0...LifeModes.reentryDays { ignored.insert(end.adding(days: d)) }
                }
                for d in period.range(openUntil: today).days { ignored.insert(d) }
            default:
                break
            }
        }
        // A long fast's weigh-ins, and those of the days after it, are water and glycogen: they
        // leave the trend, but the fast's days still count for intake.
        let fastRuns = Fasting.runs(state.fasts, entries: state.entries, now: state.now)
        let trend = Weight.trend(
            state.weighIns, through: today, ignored: ignored.union(Fasting.waterDays(fastRuns, now: state.now, calendar: calendar)))
        // Without a trend, the newest reading it could have used (never a typo or an ignored one),
        // else a typical weight.
        let weight =
            trend.latest?.trend ?? state.weighIns.filter(Weight.counts).max { $0.date < $1.date }?.kg
            ?? (state.profile.sex == .female ? 68 : 82)
        let weighInDays = state.weighIns.map(\.day)

        // Intake per day, and which days count as fully logged.
        var intakeByDay: [Day: Nutrients] = [:]
        for entry in state.entries { intakeByDay[entry.day] = (intakeByDay[entry.day] ?? .zero) + entry.nutrients }
        // A supplement's few calories count on days with food logged; alone, they don't make a day logged.
        for log in state.supplementLogs {
            if let day = intakeByDay[log.day] { intakeByDay[log.day] = day + Intake.calories(of: log) }
        }

        let trainingDays =
            state.lift.map { summary in
                Int((Double(summary.sessions.filter { $0.kind == .strength && $0.day > today.adding(days: -28) }.count) / 4).rounded())
            } ?? state.profile.schedule.daysPerWeek
        // Stadig Lift's steps, when it has them, stand in for everyday movement; walks are already in them.
        let dailySteps = state.lift?.steps.flatMap { summary in
            Steps.average(summary.days, in: DayRange(today.adding(days: -28), today.adding(days: -1)), minimumDays: 14)
        }.map(Double.init)
        let onFoot: Set<ActivityType> = dailySteps == nil ? [] : [.walking, .hiking]
        let otherMinutes =
            Double(
                state.lift?.sessions.filter { $0.kind == .activity && $0.day > today.adding(days: -28) && !onFoot.contains($0.activity ?? .other) }
                    .map(\.minutes).reduce(0, +) ?? 0) / 4
            + Double(state.profile.recurring.map { $0.minutes * $0.weekdays.count }.reduce(0, +))
        let formula = Energy.formula(
            sex: state.profile.sex, kg: weight, heightCm: state.profile.heightCm, age: state.profile.age(on: today),
            trainingDays: trainingDays, otherActiveMinutes: otherMinutes, dailySteps: dailySteps)
        // Usable days: marked complete (or fasting), whole days inside a fast with no meal, or finished
        // yesterday-or-earlier with at least three entries logged live reaching 70% of the day's need.
        // Everything else is unknown.
        let states = Dictionary(state.dayStatus.map { ($0.day, $0.state) }, uniquingKeysWith: { a, _ in a })
        // By when each was first logged: fixing a food later doesn't undo that it was logged live.
        var loggedTimes: [Day: [Date]] = [:]
        for i in state.entries.indices { loggedTimes[state.entries[i].day, default: []].append(state.entries[i].firstLogged) }
        let fastedDays = Fasting.fastedDays(fastRuns, today: today, now: state.now, calendar: calendar)
        var complete: [Day: Double] = [:]
        for day in Set(intakeByDay.keys).union(states.keys).union(fastedDays) where day < today {
            let kcal = intakeByDay[day]?.kcal ?? 0
            switch states[day] {
            case .complete?: if kcal > 0 { complete[day] = kcal }
            // Black coffee or tea leaves it fasted.
            case .fasting?: if kcal < MealTiming.mealKcal { complete[day] = kcal }
            case .partial?, .inProgress?: break
            case nil:
                if fastedDays.contains(day), kcal < MealTiming.mealKcal {
                    // Black coffee or tea through a fast leaves it a fasted day.
                    complete[day] = kcal
                    continue
                }
                guard kcal >= formula * 0.7, let times = loggedTimes[day], times.count >= 3 else { continue }
                let cutoff = day.adding(days: 1).date(calendar: calendar).addingTimeInterval(4 * 3600)
                if times.count(where: { $0 <= cutoff }) >= 3 { complete[day] = kcal }
            }
        }
        // Around a long fast, the estimate and the check-in learn as if its days were eaten at
        // maintenance; the trend shown is the real one, its water days left out.
        let fastAdjustment = Fasting.adjustment(
            fastRuns, usable: complete, maintenance: state.checkIns.last { $0.day <= today }?.expenditure ?? formula, today: today,
            now: state.now, calendar: calendar)
        let learning = complete.filter { !ignored.contains($0.key) && !fastAdjustment.excluded.contains($0.key) }
        let learningTrend =
            fastAdjustment.isEmpty
            ? trend : Weight.trend(fastAdjustment.adjusted(state.weighIns), through: today, ignored: ignored.union(fastAdjustment.excluded))
        let maintenance = Energy.estimate(trend: learningTrend, usable: learning, formula: formula, through: today.adding(days: -1))

        let checkIn = state.checkIns.last { $0.day <= today }
        // The person's own targets don't stop the assessment: it learns maintenance from whatever's
        // eaten, so its lines say what they're eating to.
        let ownToday = checkIn?.isOwn == true

        // Assessment.
        var assessment: AssessmentProgress?
        if let start = state.settings.assessmentStart {
            let before = weighInDays.filter { $0 < start && $0 >= start.adding(days: -21) }
            let total = assessmentDays(weighInsBeforeStart: Set(before).count)
            let elapsed = start.days(until: today) + 1
            if state.plan == nil {
                var learned: [String] = []
                let logged = complete.keys.filter { $0 >= start }.count
                learned.append(
                    logged == 0
                        ? (ownToday ? "Log what you eat today, to your own targets." : "Log what you eat today; nothing needs to change yet.")
                        : "\(logged) full day\(logged == 1 ? "" : "s") logged so far.")
                let weighed = Set(weighInDays.filter { $0 >= start }).count
                if elapsed <= 7 {
                    learned.append("Week 1 weight is mostly water, so it isn't used for the estimate yet.")
                } else {
                    learned.append(
                        "\(maintenance.label): maintenance about \(Int(maintenance.kcal)) kcal (\(Int(maintenance.low))–\(Int(maintenance.high))).")
                }
                if weighed < max(3, elapsed / 2) { learned.append("Daily weigh-ins sharpen this fastest: first thing, after the bathroom.") }
                if let change = trend.weeklyChange(), elapsed > 10 {
                    let unit = state.profile.units.weight
                    let value = unit.fromKilograms(change)
                    learned.append(
                        "Trend: \(value >= 0 ? "+" : "−")\(abs(value).formatted(.number.precision(.fractionLength(2)))) \(unit.symbol) a week \(ownToday ? "on your own targets" : "while eating as usual")."
                    )
                }
                let protein = complete.keys.filter { $0 >= start }.compactMap { intakeByDay[$0]?.protein }.mean
                if let protein { learned.append("Protein has averaged \(Int(protein)) g a day.") }
                assessment = AssessmentProgress(day: min(elapsed, total), totalDays: total, learned: learned, complete: elapsed > total)
            }
        }

        // Planner input, from this app and Stadig Lift.
        let liftMeasurements = state.lift?.measurements
        let input = PlannerInput(
            profile: state.profile, history: DietHistory.learned(from: state.checkIns, today: today, setup: state.settings.dietHistory),
            today: today, weightKg: weight,
            weeklyChange: trend.weeklyChange(days: 21), maintenance: maintenance, waistCm: liftMeasurements?.waistCm,
            bodyFatPercent: liftMeasurements?.bodyFatPercent, strengthScore: state.lift?.strength?.overall,
            strengthTrend: state.lift?.stats.first { $0.stat == .strength }?.trend, physique: state.lift?.physique, readsLift: state.readsLift)

        let life = LifeModes.effects(on: today, periods: state.lifeModes)
        let restingKcal = Energy.restingEnergy(profile: state.profile, kg: weight, on: today)
        let assessing = state.plan == nil
        let referenceKg = Targets.referenceWeight(kg: weight, heightCm: state.profile.heightCm, waistToHeight: input.waistToHeight)
        var managed = managedInput(state, planner: input, restingKcal: restingKcal, completeDays: Set(complete.keys), trend: trend)
        // The week's check-in: next week's from the Sunday it's made, which the check-in in force
        // (`checkIn`) isn't until Monday.
        let newest = CheckIns.newest(state.checkIns, today: today)
        // The plan as the managed rules have it today, decided before the week's check-in is made, so
        // a phase the week's decision starts on Monday gets its own numbers from Sunday's check-in.
        let decided = state.plan.flatMap { ManagedPlan.update($0, input: managed) } ?? state.plan
        // The week's review for the check-in dated `day`, stepping from the one in force today, for
        // the phase the plan has that day.
        func review(on day: Day) -> CheckIn {
            var made = CheckIns.review(
                previous: checkIn, trend: learningTrend, usable: learning, today: today, on: day,
                phase: ManagedPlan.checkInPhase(decided, on: day, input: managed), weightKg: weight, referenceKg: referenceKg,
                fallbackExpenditure: maintenance.kcal, restingKcal: restingKcal,
                strengthTrend: input.strengthTrend, steps: state.lift?.steps,
                longFast: Fasting.recentLongFast(fastRuns, today: today, now: state.now, calendar: calendar))
            // The plan is looked at with the targets, once a week, for a change from the check-in's day.
            made.planCheck = decided.flatMap { PhasePlanner.check($0, input: input, from: day)?.headline }
            return made
        }
        var dueCheckIn: CheckIn?
        if !assessing, CheckIns.isDue(last: newest, today: today) {
            dueCheckIn = review(on: CheckIns.dueDay(last: newest, today: today))
            // Stadig Lift's latest tape, so Stadig Macro keeps its own record of the waist week by week.
            dueCheckIn?.waist = tape(liftMeasurements)
            // Stamped at the start of its day, not when it's worked out: whatever the person changes
            // on the day's check-in (answers, own targets, a plan started) is stamped from the clock
            // and wins over it, on another device that made its own copy before the two synced too,
            // and two devices' copies of the week tie, which the store settles the same way on both.
            dueCheckIn?.updatedAt = today.date(calendar: calendar)
        } else if !assessing, let newest, newest.day > today, let stamp = newest.madeFor,
            stamp != decided?.phase(on: newest.day).map(PhaseStamp.init)
        {
            dueCheckIn = remade(newest, review(on: newest.day))
        }
        // In force today: the one made today only when it's dated today, never Monday's on Sunday.
        let checkInToday = dueCheckIn?.day == today ? dueCheckIn : checkIn
        // A check-in made again replaces its stored copy here too, so nothing reads the two side by side.
        if let dueCheckIn { managed.checkIns = managed.checkIns.filter { $0.day != dueCheckIn.day } + [dueCheckIn] }
        // A day's targets as they stood that day: its life modes, the check-in then in force, the
        // plan's phase, a deload, and only protein before the plan began.
        let planStart = (state.plan?.created).map { Day($0) }
        func targetsThen(on day: Day, checkIn: CheckIn?, assessing: Bool, plan: PhasePlan?) -> DailyTargets {
            Targets.today(
                day: day, assessing: assessing, plan: plan, override: state.settings.phaseOverride, maintenance: maintenance,
                checkIn: checkIn, weightKg: weight, restingKcal: restingKcal, heightCm: state.profile.heightCm, waistToHeight: input.waistToHeight,
                life: LifeModes.effects(on: day, periods: state.lifeModes), deload: state.calendar?.isDeload(day) ?? false)
        }
        let targets = targetsThen(on: today, checkIn: checkInToday, assessing: assessing, plan: state.plan)
        // What the plan would set today, apart from life modes and a deload: the reference for the
        // person's own targets.
        let planToday = Targets.today(
            day: today, assessing: assessing, plan: state.plan, override: state.settings.phaseOverride, maintenance: maintenance,
            checkIn: checkInToday, weightKg: weight, restingKcal: restingKcal, heightCm: state.profile.heightCm,
            waistToHeight: input.waistToHeight,
            life: LifeModeEffects(), deload: false, keepsOwn: false)
        let planNumbers =
            MacroTargets(planToday)
            ?? MacroTargets.split((maintenance.kcal / 10).rounded() * 10, referenceKg: referenceKg, phase: .maintenance)
        // Every usable day of the last four weeks (the discipline window and what's published).
        var dayTargets: [Day: DailyTargets] = [:]
        for day in DayRange(today.adding(days: -Discipline.windowDays), today.adding(days: -1)).days where complete[day] != nil {
            dayTargets[day] = targetsThen(
                on: day, checkIn: state.checkIns.last { $0.day <= day }, assessing: assessing || day < planStart ?? day, plan: state.plan)
        }

        // Discipline: target adherence on logged days. Not logging is unknown, never a miss.
        let window = Discipline.window(ending: today.adding(days: -1))
        let start = state.settings.assessmentStart ?? window.start
        var items: [AdherenceItem] = []
        var expected = 0
        var loggedDays = 0
        for day in window.days where day >= start {
            if LifeModes.effects(on: day, periods: state.lifeModes).disciplineExempt { continue }
            expected += 1
            guard let dayTarget = dayTargets[day], let n = intakeByDay[day] ?? (complete[day] == 0 ? .zero : nil) else {
                items.append(AdherenceItem(day: day, kind: .mealLog, label: "Targets", done: nil))
                continue
            }
            loggedDays += 1
            let hit = dayTarget.hits(n)
            let done: Bool? =
                switch (hit.protein, hit.calories) {
                case (nil, nil): true
                case (let p?, nil): p
                case (nil, let c?): c
                case (let p?, let c?): p && c
                }
            items.append(AdherenceItem(day: day, kind: .mealLog, label: "Targets", done: done))
        }
        let discipline = Discipline.score(items, exempt: [], window: window)
        let loggingRate = expected == 0 ? nil : Double(loggedDays) / Double(expected)

        var analysis = MacroAnalysis(
            trend: trend, weeklyChange: trend.weeklyChange(), maintenance: maintenance, assessment: assessment,
            plan: state.plan, phase: state.plan?.phase(on: today), targets: targets,
            todayIntake: (intakeByDay[today] ?? .zero) + Intake.total(state.upcoming.filter { $0.day == today }),
            intakeByDay: intakeByDay, discipline: discipline,
            loggingRate: loggingRate, actions: [], life: life, plannerInput: input, usable: complete,
            dayTargets: dayTargets, checkIn: checkIn, dueCheckIn: dueCheckIn, checkInToday: checkInToday, referenceKg: referenceKg,
            restingKcal: restingKcal)
        // Next week's check-in, from the Sunday it's made until its Monday.
        let upcoming = (dueCheckIn ?? newest).flatMap { $0.day > today ? $0 : nil }
        // Monday's numbers as Monday will have them, from the plan its check-in was made for.
        if let upcoming {
            let phase = decided?.phase(on: upcoming.day)
            analysis.nextWeek = MacroAnalysis.NextWeek(
                day: upcoming.day, targets: targetsThen(on: upcoming.day, checkIn: upcoming, assessing: assessing, plan: decided),
                phase: phase?.id != analysis.phase?.id ? phase : nil)
        }
        // The week's check-in's plan check, as the data has it today, from that check-in's day.
        if let plan = state.plan, let week = dueCheckIn ?? newest, week.planCheck != nil {
            analysis.planCheck = PhasePlanner.check(plan, input: input, from: PhasePlanner.changeDay(checkIn: week.day, today: today))
        }
        analysis.weekCheckIn = CheckIns.shown(
            state.checkIns + [dueCheckIn].compactMap { $0 }, planCheck: analysis.planCheck, putAway: state.settings.checkInPutAway, today: today)
        analysis.own = OwnTargets.inForce(state.checkIns, due: checkInToday, on: today)
        analysis.planNumbers = planNumbers
        manage(&analysis, state: state, input: managed)
        if !assessing, let days = DeloadWeek.days(in: state.calendar, today: today) {
            // Its first day still to come as that day will have it: today's while it runs, and one
            // still ahead from the plan next week's check-in is made for, and that check-in once it's
            // made, so a deload starting Monday shows on Sunday the numbers Monday gets.
            let first = max(days.start, today)
            let inForce = upcoming.flatMap { $0.day <= first ? $0 : nil } ?? checkInToday
            analysis.deload = DeloadWeek(
                days: days, targets: targetsThen(on: first, checkIn: inForce, assessing: false, plan: first > today ? decided : state.plan))
        }
        analysis.planSource = planToday.kcal == nil ? .maintenance : .plan
        let paceKg = trend.latest?.trend ?? referenceKg
        if let own = analysis.own {
            let aim = OwnTargets.aim(kcal: own.numbers.kcal, maintenance: maintenance.kcal)
            analysis.ownAim = aim
            // Against the formula alone the aim is a guess either way, so there's no verdict until
            // the logs and the scale have a say.
            if maintenance.basis != .formula { analysis.pace = PhasePace.verdict(weeklyChange: analysis.weeklyChange, aim: aim, weightKg: paceKg) }
        } else {
            analysis.pace = PhasePace.verdict(weeklyChange: analysis.weeklyChange, phase: analysis.phase, weightKg: paceKg)
        }
        // Everything from here reads the last two weeks at most, so it's handed only those rather than
        // going over the whole history once each.
        let fortnight = state.entries.filter { $0.day >= today.adding(days: -14) }
        analysis.micros = MicroAnalyst.report(
            entries: fortnight, supplements: state.supplementLogs, complete: Set(complete.keys),
            profile: state.profile, kcal: targets.kcal ?? maintenance.kcal, today: today)
        // Caffeine and drinks look at today and the week before.
        let week = DayRange(today.adding(days: -7), today)
        let weekEntries = fortnight.filter { week.contains($0.day) }
        analysis.caffeine = Caffeine.report(
            day: today, entries: weekEntries, supplements: state.supplementLogs.filter { week.contains($0.day) },
            bedtime: state.bedtime(on: today, calendar: calendar), limit: state.settings.caffeineLimit ?? Caffeine.defaultLimit,
            cutBack: state.settings.caffeineCutBack, complete: Set(complete.keys))
        analysis.hydration = Hydration.day(
            today, water: state.water, entries: weekEntries,
            target: state.settings.waterTarget ?? Hydration.target(sex: state.profile.sex))
        analysis.quality = QualityAnalyst.report(entries: fortnight, complete: Set(complete.keys), today: today)
        analysis.fasts = fastRuns
        analysis.fast = Fasting.active(fastRuns).map { Fasting.status($0.fast, now: state.now) }
        analysis.lastMeal = MealTiming.lastMeal(before: state.now, entries: weekEntries)
        // Today counts so far; a day the analysis doesn't use is unknown, so it isn't read.
        let known = Set(complete.keys).union([today])
        let recent = fortnight.filter { $0.day >= today.adding(days: -11) }
        analysis.eatingToday =
            MealTiming.days(
                recent, in: DayRange(today, today), known: known, bedtime: { state.bedtime(on: $0, calendar: calendar) },
                proteinPerMeal: nil, calendar: calendar
            ).first
        analysis.mealTiming = MealTiming.report(
            recent, today: today, known: known, bedtime: { state.bedtime(on: $0, calendar: calendar) },
            phase: analysis.phase?.kind, referenceKg: referenceKg, calendar: calendar)
        analysis.actions = actions(state, analysis, calendar: calendar)
        return analysis
    }

    /// Next week's check-in made again by `review` for the phase its Monday has now. The answers and
    /// the tape are the week's, not the targets', so they stay; and it's stamped from the copy it
    /// replaces, not the clock, so it wins over that copy and two devices that make it write the same
    /// record.
    private static func remade(_ saved: CheckIn, _ review: CheckIn) -> CheckIn {
        var made = review
        made.answers = saved.answers
        made.waist = saved.waist
        made.updatedAt = saved.updatedAt.addingTimeInterval(0.001)
        return made
    }

    // MARK: Actions

    /// From this hour a day that's short of protein says so (`MacroAction.Kind.protein`). Before it there's most of a day to eat it in.
    static let proteinHour = 15

    /// Whether an analysis made at `made` would say more at `now`, later the same day, with nothing written since: the protein still to
    /// go comes with the hour.
    public static func isDueByTheHour(since made: Date, at now: Date, calendar: Calendar) -> Bool {
        calendar.component(.hour, from: made) < proteinHour && calendar.component(.hour, from: now) >= proteinHour
    }

    static func actions(_ state: MacroState, _ a: MacroAnalysis, calendar: Calendar) -> [MacroAction] {
        var list: [MacroAction] = []
        let today = state.today
        let weighedToday = state.weighIns.contains { $0.day == today }
        let expectingLogs = a.targets.mode != .vacation && a.targets.mode != .illness

        if !weighedToday, expectingLogs {
            list.append(
                MacroAction(
                    id: "weigh-\(today.iso)", kind: .weighIn, title: "Weigh in",
                    detail: "Daily weigh-ins are what turn your logging into a maintenance estimate.",
                    action: "First thing, after the bathroom, before eating.", priority: a.assessment != nil ? 6 : 3))
        }
        if let assessment = a.assessment, assessment.complete {
            list.append(
                MacroAction(
                    id: "plan-ready", kind: .planReady, title: "Your plan is ready",
                    detail:
                        "The assessment is done. Maintenance looks like about \(Int(a.maintenance.kcal)) kcal (\(Int(a.maintenance.low))–\(Int(a.maintenance.high))).",
                    action: "See the recommendation and start it.", priority: 9))
        }
        // Protein short late in the day.
        let hour = calendar.component(.hour, from: state.now)
        if let target = a.targets.protein, a.todayIntake.kcal > 0, hour >= proteinHour, a.fast == nil {
            let gap = target - a.todayIntake.protein
            if gap >= 25 {
                list.append(
                    MacroAction(
                        id: "protein-\(today.iso)", kind: .protein, title: "\(Int(gap)) g protein to go",
                        detail: "Protein is what protects muscle\(a.phase?.kind.energy == .deficit ? " in a cut" : "").",
                        action: gap >= 45 ? "A protein-heavy dinner plus a shake closes it." : "A shake or Greek yogurt closes it.",
                        priority: 5))
            }
        }
        let yesterday = today.adding(days: -1)
        if expectingLogs, a.intakeByDay[yesterday] == nil, a.usable[yesterday] == nil,
            !LifeModes.effects(on: yesterday, periods: state.lifeModes).disciplineExempt, !state.entries.isEmpty
        {
            list.append(
                MacroAction(
                    id: "yesterday-\(yesterday.iso)", kind: .logYesterday, title: "Yesterday is empty",
                    detail: "An unlogged day is unknown, not a miss, but the estimate learns from every full day.",
                    action: "Copy a typical day, or log what you remember.", priority: 4))
        }
        if a.targets.mode == .dietBreak, let change = a.weeklyChange, change >= -0.05 {
            list.append(
                MacroAction(
                    id: "whoosh", kind: .whoosh, title: "The scale stalled: expected",
                    detail: "At maintenance the scale should hold, and more carbs bring water with them.",
                    action: "Hold the targets; nothing tightens mid-cut because of the scale.", priority: 2))
        }
        if let run = Fasting.recentLongFast(a.fasts, today: today, now: state.now, calendar: calendar), let end = run.end {
            let days = run.vouched(at: end) / 86_400
            list.append(
                MacroAction(
                    id: "fast-water-\(run.id.uuidString)", kind: .fastWater, title: "The scale after a fast is water",
                    detail:
                        "A fast of \(days >= 1.5 ? "\(days.formatted(.number.precision(.fractionLength(0...1)))) days" : "a day or more") empties glycogen and the water it holds; eating brings most of it back over a few days.",
                    action: "Weigh in as usual: these days stay out of the trend, and the check-in waits for it to settle.", priority: 2))
        }
        // The plan check isn't one of these: it comes with the weekly check-in (`planCheck`), which
        // Today shows over the day.
        if let plan = a.plan, let last = plan.phases.last, today > last.end {
            // Targets hold the last phase after a plan ends; without this, only a visit to the Plan
            // tab would say so.
            list.append(
                MacroAction(
                    id: "plan-ended-\(last.end.iso)", kind: .reviewPlan, title: "Plan finished",
                    detail: "The plan's last phase is over; targets stay where it left them until you choose what comes next.",
                    action: "See the new recommendation.", priority: 7))
        }
        return list.sorted { $0.priority > $1.priority }
    }

    // MARK: Publishing

    /// What Stadig Lift reads: the phase and the plan's phases after it, maintenance, and day-by-day
    /// logging and targets.
    public static func nutritionSummary(_ state: MacroState, _ a: MacroAnalysis) -> NutritionSummary {
        func published(_ phase: PlannedPhase) -> NutritionPhase {
            NutritionPhase(kind: phase.kind, ratePerWeek: phase.ratePerWeek, plannedWeeks: phase.weeks, start: phase.start, source: .macroTrack)
        }
        let phase = a.phase.map(published)
        // What's still to come, so Stadig Lift's blocks can end with each phase.
        let upcoming = a.plan.map { plan in plan.phases.filter { $0.start > state.today }.map(published) }
        var days: [NutritionDay] = []
        for day in stride(from: state.today.adding(days: -27), through: state.today, by: 1) {
            guard let n = a.intakeByDay[day] else {
                days.append(NutritionDay(day: day, logged: false, proteinHit: nil, caloriesHit: nil))
                continue
            }
            // Judged against that day's own targets, and only when it was fully logged: a partial
            // day, or today so far, is logged but unknown, never a miss.
            let hit = a.dayTargets[day]?.hits(n)
            days.append(NutritionDay(day: day, logged: true, proteinHit: hit?.protein, caloriesHit: hit?.calories))
        }
        // Stadig Lift hears about a fast only while meal timing is on, as the person sees it here.
        let fast = state.settings.mealTiming ? a.fast.map { PublishedFast(start: $0.fast.start, goalHours: $0.fast.goalHours) } : nil
        return NutritionSummary(
            phase: phase, upcoming: upcoming, maintenanceKcal: a.assessment == nil || a.maintenance.basis != .formula ? a.maintenance.kcal : nil,
            days: days, fast: fast)
    }

    public static func appSummary(_ state: MacroState, _ a: MacroAnalysis) -> AppSummary {
        var stats: [StatReading] = []
        if let rate = a.discipline.rate {
            stats.append(
                StatReading(
                    stat: .discipline, score: (a.discipline.credit ?? 0) * 100,
                    label: "Nutrition \(Int((rate * 100).rounded()))%", trend: .notEnoughData, updated: state.today.date()))
        }
        if let logged = a.loggingRate {
            stats.append(
                StatReading(
                    stat: .vitality, score: logged * 100, label: "Logged \(Int((logged * 100).rounded()))% of days",
                    trend: .notEnoughData, updated: state.today.date()))
        }
        let sessions: [SessionSummary] = a.intakeByDay.filter { $0.key > state.today.adding(days: -28) }.sorted { $0.key < $1.key }.map { day, n in
            SessionSummary(
                id: UUID(dayNamespace, salt: day.ordinal), app: .macroTrack, kind: .nutrition,
                start: day.date(), minutes: 0,
                metrics: ["kcal": n.kcal, "protein": n.protein, "carbs": n.carbs, "fat": n.fat], planned: true)
        }
        var measurements: BodyMeasurements?
        if let latest = a.trend.latest { measurements = BodyMeasurements(day: latest.day, weightKg: (latest.trend * 10).rounded() / 10) }
        return AppSummary(
            app: .macroTrack, stats: stats, sessions: sessions, discipline: a.discipline, measurements: measurements,
            phaseUsed: a.phase.map { NutritionPhase(kind: $0.kind, ratePerWeek: $0.ratePerWeek, source: .macroTrack) })
    }
}

/// Stable ids for per-day summaries, so republishing doesn't churn them.
let dayNamespace = UUID(uuidString: "6D41C2A0-1F1E-4C3B-9E5A-8A7D2C9B0F11")!

extension UUID {
    /// A stable id derived from another and a number.
    init(_ base: UUID, salt: Int) {
        var bytes = base.uuid
        withUnsafeMutableBytes(of: &bytes) { raw in
            var s = UInt64(bitPattern: Int64(salt)).littleEndian
            withUnsafeBytes(of: &s) { saltBytes in
                for i in 0..<8 { raw[8 + i] ^= saltBytes[i] }
            }
        }
        self.init(uuid: bytes)
    }
}
