import MealPlanner
import NutritionEngine
import SwiftUI
import SystemCore

/// Up next on Today: the few things waiting (`UpNext`, two at most), each a sentence with its one
/// action, in a card under the eyebrow. Not there at all while nothing is. The first row's action is
/// the screen's one accent, the second's a ghost. Each action is the one the screen that offered it
/// before had: the check-in card's Review and Got it, the meal plan's Log, the plan's asks, and the
/// nutrient's and What fits tonight's Log.
struct UpNextSection: View {
    let items: [UpNext.Item]

    var body: some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                SectionEyebrow("Up next").padding(.horizontal, 4)
                RowCard(minHeight: 62) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        UpNextRow(item: item, index: index)
                    }
                }
            }
            .animation(.snappy, value: items.map(\.id))
        }
    }
}

/// One thing waiting: what it is over a line saying more, and its action.
private struct UpNextRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    let item: UpNext.Item
    let index: Int

    var body: some View {
        let words = words
        // The action under the words at the accessibility sizes, rather than both squeezed to a column.
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
        layout {
            VStack(alignment: .leading, spacing: 2) {
                Text(words.title).font(.callout.weight(.semibold)).foregroundStyle(Ink.text)
                    .fixedSize(horizontal: false, vertical: true)
                Text(words.caption).font(.caption).foregroundStyle(Ink.text3).lineLimit(typeSize.isAccessibilitySize ? nil : 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(words.title). \(words.spoken)")
            if let action { button(action) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("today.upNext.\(index)")
    }

    /// The first row's action is the screen's one accent; the second's is a ghost.
    @ViewBuilder
    func button(_ action: Action) -> some View {
        let button = Button(action: action.run) {
            // At least the board's 68 points across with the button's own inset.
            Text(action.title).frame(minWidth: 36).lineLimit(1)
        }
        .fixedSize()
        .accessibilityLabel(action.spoken)
        .accessibilityIdentifier("today.upNext.\(index).action")
        if index == 0 { button.primaryAction() } else { button.secondaryAction() }
    }

    // MARK: Words

    /// What it is, the line under it, and that line as VoiceOver says it, where the signs and
    /// letters on screen ("−100", "42 P") don't read aloud as they mean.
    var words: (title: String, caption: String, spoken: String) {
        switch item {
        case .overLimit(let reading):
            let caption =
                reading.sources.first.map { "Most is from \($0): take it every other day, or a lower strength." }
                ?? reading.upper.map { "The safe upper limit is \(Format.nutrient($0, reading.nutrient.unit)) a day." } ?? ""
            return ("\(reading.nutrient.label) is over the safe upper limit", caption, caption)
        case .planCheck(let plan):
            return ("Plan check", plan.headline, plan.headline)
        case .catchUp(let action), .plan(let action), .protein(let action):
            return (action.title, action.detail, action.detail)
        case .planMeal(let meal):
            let slot = planned(meal)?.meal.slot.label
            return (
                slot.map { "\($0) from your plan" } ?? "From your plan",
                "\(meal.name) · \(Format.kcal(meal.nutrients.kcal)) · \(Format.whole(meal.nutrients.protein)) P",
                "\(meal.name), \(Format.kcal(meal.nutrients.kcal)), \(Format.grams(meal.nutrients.protein)) protein"
            )
        case .whatFits(let option):
            let foods = option.items.map { FoodLabel.title($0.name) }
            let leaves = option.onTarget ? "on target" : "leaves \(Format.whole(option.leaves))"
            return (
                "What fits tonight", "\(foods.joined(separator: " + ")) · \(Format.kcal(option.nutrients.kcal)) · \(leaves)",
                "\(foods.joined(separator: " and ")), \(Format.kcal(option.nutrients.kcal)), \(option.onTarget ? leaves : "leaves \(Format.kcal(option.leaves))")"
            )
        case .checkIn(let checkIn, let previous):
            let change = checkIn.change(from: previous)
            return (
                checkIn.eyebrow(today: model.today), "\(Format.whole(checkIn.kcal)) kcal a day \(change.shown). \(checkIn.reason)",
                "\(Format.kcal(checkIn.kcal)) a day, \(change.spoken). \(checkIn.reason)"
            )
        }
    }

    // MARK: Actions

    struct Action {
        let title: String
        let spoken: String
        let run: () -> Void
    }

    var action: Action? {
        switch item {
        case .overLimit(let reading):
            // A food that covers it is the nutrient row's Log; over a limit there's rarely one, and
            // the row's other way is to put it away for a few days.
            if let fix = model.microFix, fix.nutrient.key == reading.nutrient.key {
                return Action(title: "Log", spoken: "Log \(fix.portion) of \(Format.shortName(fix.food))") {
                    model.log([model.entry(for: fix.food, count: fix.count, unit: fix.unit, source: .search)])
                }
            }
            return Action(title: "Not now", spoken: "Not now: put \(reading.nutrient.label) away for a few days") {
                model.hideNutrient(reading.nutrient.key)
            }
        case .planCheck:
            return Action(title: "Review", spoken: "Review the plan change") { model.tab = .plan }
        case .catchUp:
            return Action(title: "Catch up", spoken: "Catch up on yesterday") { model.show(day: model.today.adding(days: -1)) }
        case .plan:
            return Action(title: "See plan", spoken: "See the plan") { model.tab = .plan }
        case .planMeal(let meal):
            return Action(title: "Log", spoken: "Log \(meal.name)") {
                guard let planned = planned(meal) else { return }
                model.logPlanned(planned.meal, in: planned.plan)
            }
        case .whatFits(let option):
            let foods = option.items.map { FoodLabel.short($0.name) }.joined(separator: " and ")
            return Action(title: "Log", spoken: "Log \(foods), \(Format.kcal(option.nutrients.kcal))") { model.log(option) }
        case .checkIn:
            return Action(title: "Got it", spoken: "Put the check-in away") { withAnimation(.snappy) { model.putAwayCheckIn() } }
        case .protein:
            return Action(title: "Log", spoken: "Log some protein") { model.openLogger(.search) }
        }
    }

    /// The plan's own meal for Up next's, which logs it as the meal plan's row does.
    func planned(_ meal: UpNext.PlanMeal) -> (meal: PlannedMeal, plan: MealPlan)? {
        guard let plan = model.mealPlan(covering: model.today), let planned = plan.meals(on: model.today).first(where: { $0.id == meal.id })
        else { return nil }
        return (planned, plan)
    }
}

// MARK: - The weekly check-in's note

extension CheckIn {
    /// "Weekly check-in", and its day once it's not today's.
    func eyebrow(today: Day) -> String {
        day == today ? "Weekly check-in" : "Weekly check-in · \(Format.day(day, style: .dateTime.weekday(.wide)))"
    }

    /// What the check-in did to the calories: "−100" ("100 less"), or "holds".
    func change(from previous: CheckIn?) -> (shown: String, spoken: String) {
        let delta = kcal - (previous?.kcal ?? kcal)
        guard abs(delta) >= 5 else { return ("holds", "holding") }
        let amount = Format.whole(abs(delta))
        return ("\(delta > 0 ? "+" : "−")\(amount)", "\(amount) \(delta > 0 ? "more" : "less")")
    }
}
