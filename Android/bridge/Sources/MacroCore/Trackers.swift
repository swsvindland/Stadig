import BridgeSupport
import FoodLogging
import Foundation
import NutritionEngine
import SystemCore

// A day's water, caffeine, doses and meal times for Kotlin. The rules are NutritionEngine's (`Hydration`, `Caffeine`, `SupplementPlan`,
// `MealTiming`, `Fasting`), read from the records as they are at the call's moment: what a tap logged shows without waiting for `settle`.
// The analysis is asked only which days were logged in full.

/// The drinks a tap can log, as they were offered.
struct DrinksOnOffer {
    var quick: [MacroQuickDrink] = []
    var usual: [MacroUsualDrink] = []
}

extension MacroTrackers {
    /// Everything off, or a day ahead: there's nothing to show.
    init(day: Day, status: MacroAppStatus, moment: MacroApp.Moment) {
        self.init(
            revision: status.revision, analysis: status.analysis, today: moment.today.iso, day: day.iso, past: day < moment.today)
    }

    init(
        day: Day, records: MacroRecords, profile: SharedProfile, analysis: MacroAnalysis?, offered: DrinksOnOffer, status: MacroAppStatus,
        moment: MacroApp.Moment
    ) {
        self.init(day: day, status: status, moment: moment)
        let settings = records.settings
        let person = MacroState(profile: profile, settings: settings, today: moment.today, now: moment.now)
        let isToday = day == moment.today
        // As far back as any of it looks: a week for caffeine and the last meal, and three days for a night. The day after is for a meal
        // past midnight.
        let eaten = records.eaten(on: day.adding(days: -8)...day.adding(days: 1))
        let known = Set((analysis?.usable ?? [:]).keys)
        if settings.drinks {
            drinks = MacroDrinks(day: day, records: records, person: person, eaten: eaten, known: known, offered: offered, moment: moment)
        }
        if records.tracksSupplements {
            doses = MacroDoses(day: day, records: records, profile: profile, moment: moment)
        }
        let clock = isToday && settings.mealTiming ? MealClock(records, moment) : nil
        if settings.mealTiming {
            lastMeal = clock.map { MacroLastMeal($0, moment) }
            // Today counts so far.
            overnight = MealTiming.day(
                day, entries: eaten, known: known.union([moment.today]), bedtime: { person.bedtime(on: $0, calendar: moment.calendar) },
                calendar: moment.calendar
            )?.overnight.map { MacroOvernight($0, calendar: moment.calendar) }
        }
        if isToday {
            asksAgainMillis = Self.asksAgain(records, clock, drinks: drinks != nil, doses: doses != nil, moment)
        }
    }

    /// The soonest that any of what's shown reads differently.
    private static func asksAgain(
        _ records: MacroRecords, _ clock: MealClock?, drinks: Bool, doses: Bool, _ moment: MacroApp.Moment
    ) -> Int64? {
        guard drinks || doses || clock != nil else { return nil }
        // Tomorrow has its own.
        var changes = [moment.today.adding(days: 1).date(calendar: moment.calendar)]
        if doses, let next = DoseTime.change(after: moment.now, settings: records.settings, calendar: moment.calendar) { changes.append(next) }
        // Food logged for later is drunk, and is the last meal, from its time on.
        if drinks || clock != nil, let next = records.foodLog.nextChange { changes.append(next) }
        switch clock {
        case .fasting(let status):
            changes += [DurationParts.change(since: status.fast.start, after: moment.now), status.fast.goalEnd] + status.fast.overUnwritten
        case .since(let meal): changes.append(DurationParts.change(since: meal.end, after: moment.now))
        case .some(.none), nil: break
        }
        return moment.asksAgain(at: changes)
    }
}

extension MacroRecords {
    /// What was eaten on these days, without the food logged for later.
    func eaten(on days: ClosedRange<Day>) -> [FoodEntry] { entries(on: days).filter { !foodLog.isUpcoming($0) } }

    /// Whether the person drinks in fluid ounces: as on the iPhone, those who weigh in pounds.
    var fluidOunces: Bool { profile?.units.weight == .lb }

    /// A day's doses, each with its mark. Nothing comes over from Stadig Lift yet, so the training days are the schedule's.
    func doses(on day: Day, _ profile: SharedProfile, _ calendar: Calendar) -> [DueDose] {
        SupplementPlan.due(
            on: day, stack: supplements, logs: supplementLogs, training: SupplementPlan.isTrainingDay(day, profile: profile, lift: nil),
            calendar: calendar)
    }

    /// The person as bedtimes and targets go by, without what was logged. Nil without a profile.
    func person(_ moment: MacroApp.Moment) -> MacroState? {
        profile.map { MacroState(profile: $0, settings: settings, today: moment.today, now: moment.now) }
    }

    /// A day's caffeine and the average of the week before it, by the food `eaten` in both and the days `known` to be logged in full. Not the
    /// analysis's own: after a dose, or another bedtime, that one is of before it until it has settled.
    func caffeine(on day: Day, _ person: MacroState, eaten: [FoodEntry], known: Set<Day>, _ calendar: Calendar) -> CaffeineReport {
        let week = day.adding(days: -7)...day
        return Caffeine.report(
            day: day, entries: eaten, supplements: supplementLogs.filter { week.contains($0.day) },
            bedtime: person.bedtime(on: day, calendar: calendar), limit: settings.caffeineLimit ?? Caffeine.defaultLimit,
            cutBack: settings.caffeineCutBack, complete: known)
    }

    /// The meal that the time since one counts from, as far back as a week.
    func lastMeal(_ moment: MacroApp.Moment) -> NutritionEngine.Moment? {
        MealTiming.lastMeal(before: moment.now, entries: eaten(on: moment.today.adding(days: -7)...moment.today.adding(days: 1)))
    }

    /// When the last week's meals were, by the phase and the weight in `analysis`. Not its own, for the same reason.
    func mealTiming(_ person: MacroState, _ analysis: MacroAnalysis, _ calendar: Calendar) -> MealTimingReport {
        // As far back as the analysis looks: a fast that ended in the week can have begun days before it.
        MealTiming.report(
            eaten(on: person.today.adding(days: -11)...person.today), today: person.today, known: Set(analysis.usable.keys).union([person.today]),
            bedtime: { person.bedtime(on: $0, calendar: calendar) }, phase: analysis.phase?.kind, referenceKg: analysis.referenceKg,
            calendar: calendar)
    }
}

// MARK: - Drinks

extension MacroDrinks {
    init(
        day: Day, records: MacroRecords, person: MacroState, eaten: [FoodEntry], known: Set<Day>, offered: DrinksOnOffer,
        moment: MacroApp.Moment
    ) {
        let (settings, ounces) = (records.settings, records.fluidOunces)
        let hydration = Hydration.day(
            day, water: records.water, entries: eaten, target: settings.waterTarget ?? Hydration.target(sex: person.profile.sex))
        let tile = hydration.tile(ounces: ounces)
        self.init(
            total: MacroQuantity(ml: hydration.total, ounces: ounces), target: MacroQuantity(ml: hydration.target, ounces: ounces),
            fromDrinks: hydration.drinks > 0 ? MacroQuantity(ml: hydration.drinks, ounces: ounces) : nil,
            fraction: onRuler(hydration.fraction), tileTotal: MacroQuantity(tile.total).value, tileTarget: MacroQuantity(tile.target).value,
            tileUnit: tile.target.unit.rawValue, glasses: Hydration.glasses(fluidOunces: ounces).map { MacroGlass($0, ounces: ounces) },
            cuttingBack: settings.caffeineCutBack != nil, quick: offered.quick, usual: offered.usual)
        guard day == moment.today else {
            let taken = Caffeine.doses(on: day, entries: eaten, supplements: records.supplementLogs)
            caffeineTaken = taken.isEmpty ? nil : Int(whole: taken.map(\.mg).reduce(0, +))
            return
        }
        let report = records.caffeine(on: day, person, eaten: eaten, known: known, moment.calendar)
        caffeine = MacroCaffeineDay(report)
        advice = report.advice.map(MacroCaffeineAdvice.init)
    }
}

extension MacroQuantity {
    init(_ volume: Volume) { self.init(value: Double(rounded(volume.value, decimals: 0...volume.digits)) ?? 0, unit: volume.unit.rawValue) }

    init(ml: Double, ounces: Bool) { self.init(Volume(ml: ml, ounces: ounces)) }
}

extension MacroGlass {
    init(_ glass: WaterGlass, ounces: Bool) {
        self.init(
            ml: glass.ml, name: glass.ounces == nil ? glass.label : nil, size: glass.ounces.map { MacroQuantity(value: $0, unit: "oz") },
            volume: MacroQuantity(ml: glass.ml, ounces: ounces))
    }
}

extension MacroCaffeineDay {
    init(_ report: CaffeineReport) {
        self.init(
            total: Int(whole: report.total), limit: Int(whole: report.limit),
            // Any at all is over a limit of none.
            fraction: onRuler(report.limit > 0 ? report.total / report.limit : report.total), over: report.over,
            lastMillis: report.last?.date.wholeMilliseconds, atBedtime: report.showsBedtime ? Int(whole: report.atBedtime) : nil)
    }
}

extension MacroCaffeineAdvice {
    init(_ advice: CaffeineAdvice) {
        func kind(_ kind: MacroAdviceKind) -> String { kind.rawValue }
        switch advice {
        case .over(let limit, let cuttingBack): self.init(kind: kind(cuttingBack ? .overStep : .over), mg: Int(whole: limit))
        case .bedtime(let mg, let bedtime, let cutoff):
            self.init(
                kind: kind(.bedtime), mg: Int(whole: mg), bedtimeMillis: bedtime.wholeMilliseconds, cutoffMillis: cutoff.wholeMilliseconds)
        case .step(let limit, let goal, let day): self.init(kind: kind(.step), mg: Int(whole: limit), goal: Int(whole: goal), day: day.iso)
        case .average(let mg): self.init(kind: kind(.average), mg: Int(whole: mg))
        }
    }
}

// MARK: - Doses

extension MacroDoses {
    init(day: Day, records: MacroRecords, profile: SharedProfile, moment: MacroApp.Moment) {
        let due = records.doses(on: day, profile, moment.calendar)
        let summary = SupplementPlan.summary(due)
        let present = day == moment.today ? DoseTime.at(moment.now, settings: records.settings, calendar: moment.calendar) : nil
        self.init(
            taken: summary.taken, skipped: summary.skipped, open: summary.open, allMarked: summary.allMarked, count: summary.heroCount,
            times: summary.times.map { time in
                let doses = due.filter { $0.dose.time == time.time }
                return MacroDoseTime(
                    time: time.time.rawValue, label: time.time.label, isNow: time.time == present, done: time.done, total: time.total,
                    open: doses.count(where: \.open), doses: doses.map(MacroDueDose.init))
            }, extras: SupplementPlan.extras(on: day, logs: records.supplementLogs).map(MacroExtraDose.init),
            openNames: SupplementPlan.openNames(due), names: SupplementPlan.names(due),
            canTake: SupplementStack(records.supplements).active.map {
                MacroStackName(id: $0.id.uuidString, name: $0.name, form: $0.facts.form.rawValue)
            })
    }
}

extension MacroServing {
    init(_ count: Double, of unit: String) {
        self.init(count: Double(rounded(count, decimals: 0...2)) ?? 0, unit: SupplementServing.word(count, unit))
    }
}

extension MacroDueDose {
    init(_ due: DueDose) {
        let state: MacroDoseState = due.open ? .open : due.taken ? .taken : .skipped
        self.init(
            supplement: due.supplement.id.uuidString, dose: due.dose.id.uuidString, name: due.supplement.name,
            serving: MacroServing(due.dose.count, of: due.supplement.facts.unit), state: state.rawValue,
            takenMillis: due.taken ? due.log?.date.wholeMilliseconds : nil)
    }
}

extension MacroExtraDose {
    init(_ log: SupplementLog) {
        self.init(id: log.id.uuidString, name: log.name, serving: MacroServing(log.count, of: log.unit), takenMillis: log.date.wholeMilliseconds)
    }
}

// MARK: - Meal times

/// What the clock on Today counts: the fast that runs, or the time since the last meal.
private enum MealClock {
    case fasting(FastStatus)
    case since(NutritionEngine.Moment)
    case none

    init(_ records: MacroRecords, _ moment: MacroApp.Moment) {
        if let run = records.runningFast(at: moment.now) {
            self = .fasting(Fasting.status(run.fast, now: moment.now))
        } else if let meal = records.lastMeal(moment) {
            self = .since(meal)
        } else {
            self = .none
        }
    }
}

extension MacroLastMeal {
    fileprivate init(_ clock: MealClock, _ moment: MacroApp.Moment) {
        switch clock {
        case .fasting(let status):
            self.init(
                kind: MacroMealClock.fasting.rawValue, lasted: MacroDuration(status.elapsed), fraction: onRuler(status.progress),
                goal: MacroGoal(hours: status.fast.goalHours), goalReached: status.goalReached, isNamed: false)
        case .since(let meal):
            let (name, isNamed) =
                switch MealName.since(meal, calendar: moment.calendar) {
                case .named(let name): (name, true)
                case .your(let name): (name, false)
                }
            self.init(
                kind: MacroMealClock.since.rawValue, lasted: MacroDuration(moment.now.timeIntervalSince(meal.end)), goalReached: false,
                meal: name, isNamed: isNamed)
        case .none: self.init(kind: MacroMealClock.none.rawValue, goalReached: false, isNamed: false)
        }
    }
}

extension MacroDuration {
    init(_ interval: TimeInterval) {
        let parts = DurationParts(interval)
        self.init(days: parts.days, hours: parts.hours, minutes: parts.minutes)
    }
}

extension MacroGoal {
    init(hours: Double) {
        self.init(hours: Int(whole: hours))
        if case .days(let days) = FastGoal(hours: hours) { self.days = days }
    }
}

extension MacroOvernight {
    /// The day it's said on is the one it ended on: "from Tue 21:10".
    init(_ gap: MealGap, calendar: Calendar) {
        self.init(
            lasted: MacroDuration(gap.duration),
            from: MacroMoment(
                millis: gap.from.wholeMilliseconds, onToday: Day(gap.from, calendar: calendar) == Day(gap.to, calendar: calendar)),
            toMillis: gap.to.wholeMilliseconds)
    }
}

/// A share as far as a ruler goes, and none for one that isn't a number.
func onRuler(_ share: Double) -> Double { share > 0 ? min(1, share) : 0 }
