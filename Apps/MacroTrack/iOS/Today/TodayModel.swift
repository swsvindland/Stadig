import Foundation
import MealPlanner
import NutritionEngine
import SystemCore

/// A tile on Today, for something the person tracks.
enum Glance: String, Identifiable {
    case weight, water, supplements, lastMeal

    var id: String { rawValue }
}

/// What Today's Weight tile says: weigh in, with the last reading to go by, or today's reading and
/// the trend's weekly change.
enum WeightGlance: Equatable {
    case weighIn(last: WeighIn?)
    case weighed(WeighIn, weeklyChange: Double?)
}

/// What Up next's row for a deload's decision offers: Keep cutting over a decision the data made,
/// Change goal (with Not now beside it) at the finish line until it's declined, else a look at the
/// plan.
enum DecisionOffer: Equatable {
    case keepCutting, changeGoal, seePlan

    init(_ decision: PlanDecision) {
        if decision.offersKeepCutting {
            self = .keepCutting
        } else if decision.outcome == .finish, decision.offerDeclined != true {
            self = .changeGoal
        } else {
            self = .seePlan
        }
    }
}

/// Today as a dashboard: what's waiting (Up next) and the tiles for what's tracked. What's waiting
/// and what fits are NutritionEngine's rules (`UpNext`, `WhatFits`); this hands them the store's.
extension AppModel {
    /// "Wed, Nov 11 · Cut, week 1 of 4": the day, and where the plan is, or whose targets these are.
    var todayEyebrow: String {
        let day = Format.day(today)
        switch TodayPlace(analysis, today: today) {
        case .none: return day
        case .ownTargets: return "\(day) · Your targets"
        case .assessment(let number, let total): return "\(day) · Assessment, day \(number) of \(total)"
        case .assessing: return "\(day) · Assessment"
        case .phase(let label, let week, let weeks): return "\(day) · \(label), week \(week) of \(weeks)"
        case .miniCutMaintenance: return "\(day) · Mini-cut, maintenance week"
        case .dietBreak: return "\(day) · Diet break"
        case .deloadWeek: return "\(day) · Deload week"
        case .crunch: return "\(day) · Crunch"
        case .ill: return "\(day) · Ill"
        case .vacation: return "\(day) · Vacation"
        }
    }

    // MARK: Up next

    /// The few things waiting on Today at `now`, most important first, as `UpNext` orders them: a
    /// nutrient over its safe upper limit, connecting Apple Health, Plan check, what the deload decided, the goals the plan
    /// no longer matches, Catch up, the plan ready or wanting a look, the meal plan's meal, What fits
    /// tonight, the check-in's note (kept on while its questions wait), and protein behind.
    func upNext(now: Date) -> [UpNext.Item] {
        let overLimit = analysis?.micros.flagged.filter { $0.overUpper && !isNutrientHidden($0.nutrient.key, now: now) } ?? []
        return UpNext.items(
            overLimit: overLimit, connectHealth: offersHealth, weekCheckIn: analysis?.weekCheckIn, decision: analysis?.decision,
            goalsChange: analysis?.goalsChange, asksHowItFelt: analysis?.asksHowItFelt ?? false, actions: analysis?.actions ?? [],
            planMeals: planMealsToday,
            whatFits: whatFitsTonight(now: now), now: now)
    }

    /// The check-in whose three questions can be answered or changed, on Today and under Plan's
    /// check-ins: the newest (`answer` writes to it; on Sunday, next week's, dated Monday), while a
    /// cut or mini-cut asks them. The next check-in takes its place when it's made, leaving this one's
    /// answers as they were. It's a week's own, or one that took its place midweek carrying its
    /// answers (a plan started, your own targets set); a plan's first targets have no week behind them
    /// to ask about.
    var answerableCheckIn: CheckIn? {
        guard analysis?.asksHowItFelt == true, let latest = CheckIns.newest(checkIns, today: today) else { return nil }
        let previous = checkIns.last { $0.day < latest.day }
        return latest.answers != nil || CheckIns.isWeekly(latest, after: previous) ? latest : nil
    }

    /// The meal plan's meals today, at their slots' usual times. Only today's: just after midnight
    /// last night's dinner is gone, not next.
    private var planMealsToday: [UpNext.PlanMeal] {
        guard let plan = mealPlan(covering: today) else { return [] }
        return plan.meals(on: today).compactMap { meal in
            guard let recipe = plan.recipe(meal.recipeID) else { return nil }
            return UpNext.PlanMeal(
                id: meal.id, name: recipe.title, time: today.at(minutes: Int((meal.slot.hour * 60).rounded())), nutrients: recipe.nutrients,
                logged: isLogged(meal, in: plan))
        }
    }

    /// What fits what's left tonight, from the foods usually eaten now. Nothing without a calorie
    /// target (the assessment, eating as usual): there's no "left" to fit.
    func whatFitsTonight(now: Date) -> [WhatFits.Option] {
        // The engine's own test, asked first: before five there's nothing to fit, and eight weeks of
        // history aren't gathered on every look at Today to find that out.
        guard WhatFits.isEvening(now, calendar: .current) else { return [] }
        guard let targets = analysis?.targets, let kcal = targets.kcal else { return [] }
        // Dinner already logged for later is in tonight's plan, so it's off what's left to fit.
        let counted = dayIntake(on: today, now: now).counted
        let left = Nutrients(
            kcal: kcal - counted.kcal, protein: max(0, (targets.protein ?? 0) - counted.protein),
            carbs: max(0, (targets.carbs ?? 0) - counted.carbs), fat: max(0, (targets.fat ?? 0) - counted.fat))
        // Pairs from the last eight weeks: what's eaten together now, not years ago.
        let history = DayRange(today.adding(days: -56), today).days.flatMap { entries(on: $0) }
        return WhatFits.tonight(logAgain.map(\.template), left: left, eatenToday: allEntries(on: today), history: history, now: now)
    }

    /// An option of What fits tonight: its foods at their usual amounts, now, with one Undo.
    func log(_ option: WhatFits.Option) {
        let now = Date()
        // A second apart, so they keep their order.
        log(option.items.enumerated().map { index, item in LogAgain.copy(item, to: now.addingTimeInterval(Double(index))) })
    }

    // MARK: Glances

    /// Today's tiles, in their order, each only while what it measures is tracked. Weight always,
    /// except away (vacation or illness) with nothing weighed today, when the weigh-in isn't asked
    /// for; supplements only on a day with doses due.
    var glances: [Glance] {
        var glances: [Glance] = []
        if todaysWeighIn != nil || !isAway { glances.append(.weight) }
        if tracksDrinks { glances.append(.water) }
        if tracksSupplements, !doses(on: today).isEmpty { glances.append(.supplements) }
        if tracksMealTiming { glances.append(.lastMeal) }
        return glances
    }

    var weightGlance: WeightGlance {
        guard let reading = todaysWeighIn else { return .weighIn(last: latestWeighIn) }
        return .weighed(reading, weeklyChange: analysis?.weeklyChange)
    }

    /// The Weight tile's tap: the weigh-in until today's reading, then the trend on Progress.
    func openWeight() {
        if todaysWeighIn == nil {
            showWeighIn = true
        } else {
            askForWeightCard()
            tab = .progress
        }
    }

    private var todaysWeighIn: WeighIn? { weighIns.last { $0.day == today && !$0.excluded } }

    private var isAway: Bool {
        guard let mode = analysis?.targets.mode else { return false }
        return mode == .vacation || mode == .illness
    }
}
