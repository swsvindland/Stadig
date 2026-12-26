import MealPlanner
import NutritionEngine
import SwiftUI
import SystemCore

/// Up next on Today: the few things waiting (`UpNext`, two at most), each a sentence with its one
/// action, in a card under the eyebrow. Not there at all while nothing is. The first row's action is
/// the screen's one accent, the second's a ghost. Each action is the one the screen that offered it
/// before had: the check-in card's Review and Got it, the meal plan's Log, the plan's asks, What
/// fits tonight's Log, and Not now for a nutrient over its limit. A managed plan adds what its
/// deload decided (Keep cutting, or at the finish line Change goal with Not now) and Replan when
/// the goals have changed; in a cut the check-in asks how the week felt, under its words. A device
/// that was never asked about Apple Health gets Connect and Not now.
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

/// One thing waiting: what it is over a line saying more, and its action beside them. Where there
/// are two (the finish line's, connecting Health's) they go under the words, and so do the week's questions on a check-in that asks
/// them.
private struct UpNextRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    let item: UpNext.Item
    let index: Int

    var body: some View {
        let words = words
        let actions = actions
        // The action under the words at the accessibility sizes, rather than both squeezed to a column.
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
        VStack(alignment: .leading, spacing: 10) {
            layout {
                VStack(alignment: .leading, spacing: 2) {
                    Text(words.title).font(.callout.weight(.semibold)).foregroundStyle(Ink.text)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(words.caption).font(.caption).foregroundStyle(Ink.text3)
                        .lineLimit(words.inFull || typeSize.isAccessibilitySize ? nil : 2)
                        .fixedSize(horizontal: false, vertical: words.inFull)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(words.title). \(words.spoken)")
                .accessibilityIdentifier(words.identifier ?? "today.upNext.\(index).words")
                if actions.count == 1, let action = actions.first { button(action, primary: index == 0) }
            }
            if actions.count > 1 {
                // Side by side, or where they don't fit (the larger text sizes), one over the other.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { buttons(actions) }
                    VStack(alignment: .leading, spacing: 8) { buttons(actions) }
                }
            }
            if asks { WeekQuestions() }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("today.upNext.\(index)")
    }

    /// The first row's action is the screen's one accent; the second's is a ghost.
    @ViewBuilder
    func button(_ action: Action, primary: Bool) -> some View {
        let button = Button(action: action.run) {
            // At least the board's 68 points across with the button's own inset.
            Text(action.title).frame(minWidth: 36).lineLimit(1)
        }
        .fixedSize()
        .accessibilityLabel(action.spoken)
        .accessibilityIdentifier(action.identifier ?? "today.upNext.\(index).action")
        if primary { button.primaryAction() } else { button.secondaryAction() }
    }

    /// The row's actions under its words: the first as `button` has it, the rest ghosts.
    @ViewBuilder
    func buttons(_ actions: [Action]) -> some View {
        ForEach(Array(actions.enumerated()), id: \.element.title) { position, action in
            button(action, primary: index == 0 && position == 0)
        }
    }

    /// The check-in's questions, while a cut asks them: on the check-in `AppModel.answer` writes to.
    var asks: Bool {
        guard case .checkIn(let checkIn, _) = item else { return false }
        return model.answerableCheckIn?.id == checkIn.id
    }

    // MARK: Words

    /// What it is, the line under it, and that line as VoiceOver says it, where the signs and
    /// letters on screen ("−100", "42 P") don't read aloud as they mean.
    struct Words {
        let title: String
        let caption: String
        var spoken: String
        /// The row's own, where it has one: the deload's decision, the goals' change.
        var identifier: String?
        /// The caption whole rather than in two lines, where it's the point: what follows the
        /// deload and why, and which goals have changed.
        var inFull = false

        init(_ title: String, _ caption: String, spoken: String? = nil, identifier: String? = nil, inFull: Bool = false) {
            self.title = title
            self.caption = caption
            self.spoken = spoken ?? caption
            self.identifier = identifier
            self.inFull = inFull
        }
    }

    var words: Words {
        switch item {
        case .overLimit(let reading):
            let caption =
                reading.overLimitSource.map {
                    "Most is from \($0): take it every other day, or a lower strength. Ask your doctor first if it was prescribed."
                }
                ?? reading.upper.map { "The safe upper limit is \(Format.nutrient($0, reading.nutrient.unit)) a day." } ?? ""
            return Words("\(reading.nutrient.label) is over the safe upper limit", caption)
        case .connectHealth:
            return Words("Connect Apple Health", HealthWords.offer, identifier: "upNext.connectHealth", inFull: true)
        case .planCheck(let plan):
            return Words("Plan check", plan.headline)
        case .decision(let decision):
            return Words(decision.title, decision.detail, identifier: "upNext.decision", inFull: true)
        case .goalsChanged(let change):
            // Not "Plan check": a plan the person runs can have one of those beside it.
            return Words("Goals changed", change.text, identifier: "upNext.goalsChanged", inFull: true)
        case .catchUp(let action), .plan(let action), .protein(let action):
            return Words(action.title, action.detail)
        case .planMeal(let meal):
            let slot = planned(meal)?.meal.slot.label
            return Words(
                slot.map { "\($0) from your plan" } ?? "From your plan",
                "\(meal.name) · \(Format.kcal(meal.nutrients.kcal)) · \(Format.whole(meal.nutrients.protein)) P",
                spoken: "\(meal.name), \(Format.kcal(meal.nutrients.kcal)), \(Format.grams(meal.nutrients.protein)) protein"
            )
        case .whatFits(let option):
            let foods = option.items.map { FoodLabel.title($0.name) }
            let leaves = option.onTarget ? "on target" : "leaves \(Format.whole(option.leaves))"
            return Words(
                "What fits tonight", "\(foods.joined(separator: " + ")) · \(Format.kcal(option.nutrients.kcal)) · \(leaves)",
                spoken:
                    "\(foods.joined(separator: " and ")), \(Format.kcal(option.nutrients.kcal)), \(option.onTarget ? leaves : "leaves \(Format.kcal(option.leaves))")"
            )
        case .checkIn(let checkIn, let previous):
            let change = checkIn.change(from: previous)
            return Words(
                checkIn.eyebrow(today: model.today), "\(Format.whole(checkIn.kcal)) kcal a day \(change.shown). \(checkIn.reason)",
                spoken: "\(Format.kcal(checkIn.kcal)) a day, \(change.spoken). \(checkIn.reason)"
            )
        }
    }

    // MARK: Actions

    struct Action {
        let title: String
        let spoken: String
        /// Its own identifier, where a test looks for it by what it does; else the row's place.
        var identifier: String?
        let run: () -> Void
    }

    var actions: [Action] {
        switch item {
        case .overLimit(let reading):
            // Nothing to log for a nutrient over its limit (`microFix` is only ever for one that's
            // short): the row's one way is to put it away for a few days.
            return [
                Action(title: "Not now", spoken: "Not now: put \(reading.nutrient.label) away for a few days") {
                    model.hideNutrient(reading.nutrient.key)
                }
            ]
        case .connectHealth:
            return [
                Action(title: "Connect", spoken: "Connect Apple Health", identifier: "upNext.connect") {
                    Task { await model.connectHealth() }
                },
                Action(title: "Not now", spoken: "Not now: leave Apple Health unconnected", identifier: "upNext.declineHealth") {
                    withAnimation(.snappy) { model.healthLink.decline() }
                },
            ]
        case .planCheck:
            return [Action(title: "Review", spoken: "Review the plan change") { model.tab = .plan }]
        case .decision(let decision):
            return decisionActions(decision)
        case .goalsChanged:
            return [Action(title: "Replan", spoken: "Replan for your goals now") { model.showReplan = true }]
        case .catchUp:
            return [Action(title: "Catch up", spoken: "Catch up on yesterday") { model.show(day: model.today.adding(days: -1)) }]
        case .plan:
            return [Action(title: "See plan", spoken: "See the plan") { model.tab = .plan }]
        case .planMeal(let meal):
            return [
                Action(title: "Log", spoken: "Log \(meal.name)") {
                    guard let planned = planned(meal) else { return }
                    model.logPlanned(planned.meal, in: planned.plan)
                }
            ]
        case .whatFits(let option):
            let foods = option.items.map { FoodLabel.short($0.name) }.joined(separator: " and ")
            return [Action(title: "Log", spoken: "Log \(foods), \(Format.kcal(option.nutrients.kcal))") { model.log(option) }]
        case .checkIn:
            return [Action(title: "Got it", spoken: "Put the check-in away") { withAnimation(.snappy) { model.putAwayCheckIn() } }]
        case .protein:
            return [Action(title: "Log", spoken: "Log some protein") { model.openLogger(.search) }]
        }
    }

    /// Keep cutting over a decision the data made; at the finish line, Change goal and Not now;
    /// else Plan, where the weeks ahead are.
    func decisionActions(_ decision: PlanDecision) -> [Action] {
        switch DecisionOffer(decision) {
        case .keepCutting:
            return [
                Action(title: "Keep cutting", spoken: "Keep cutting for one more block", identifier: "upNext.keepCutting") {
                    withAnimation(.snappy) { model.keepCutting() }
                }
            ]
        case .changeGoal:
            return [
                Action(title: "Change goal", spoken: "Change your goal from Leaner to Bigger and stronger", identifier: "upNext.changeGoal") {
                    model.changeGoalAfterFinish()
                },
                Action(title: "Not now", spoken: "Not now: keep your goals as they are", identifier: "upNext.notNow") {
                    withAnimation(.snappy) { model.declineFinishOffer() }
                },
            ]
        case .seePlan:
            return [Action(title: "See plan", spoken: "See the plan") { model.tab = .plan }]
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
    /// "Weekly check-in", and its day once it's not today's; "Next week" for the one made on Sunday
    /// for the week ahead, until its Monday.
    func eyebrow(today: Day) -> String {
        let note = CheckInNote(self, previous: nil, today: today)
        return switch note.when {
        case .nextWeek: "Next week"
        case .today: "Weekly check-in"
        case .past: "Weekly check-in · \(Format.day(note.day, style: .dateTime.weekday(.wide)))"
        }
    }

    /// What the check-in did to the calories: "−100" ("100 less"), or "holds".
    func change(from previous: CheckIn?) -> (shown: String, spoken: String) {
        // Today is only for the eyebrow: the change is the same whatever day it is.
        guard let delta = CheckInNote(self, previous: previous, today: day).change else { return ("holds", "holding") }
        let amount = Format.whole(abs(delta))
        return ("\(delta > 0 ? "+" : "−")\(amount)", "\(amount) \(delta > 0 ? "more" : "less")")
    }
}
