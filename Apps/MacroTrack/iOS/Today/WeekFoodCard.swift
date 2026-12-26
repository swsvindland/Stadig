import FoodDatabase
import FoodLogging
import NutritionEngine
import SwiftUI
import SystemCore

/// This week's food on Today: the ultra-processed share against its 20% aim, the days with
/// something fermented, and fiber a day, as thin rulers (the numbers Progress's food quality
/// reads), then the one fix the week calls for (`WeekFoodFacts`, past what's urgent, which Up
/// next has), with Log where it has a food to log. Not there until the week has the
/// complete days those numbers need, unless there's a fix.
struct WeekFoodCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let facts = model.weekFood {
            VStack(alignment: .leading, spacing: 8) {
                SectionEyebrow("This week's food", detail: facts.numbers.map { "Last \($0.days) complete days" })
                    .padding(.horizontal, 4)
                RowCard(minHeight: 52) {
                    if let numbers = facts.numbers {
                        if let share = numbers.ultra { ultra(share, status: numbers.ultraStatus) }
                        fermented(numbers)
                        if let fiber = numbers.fiber { self.fiber(fiber) }
                    }
                    if let fix = facts.fix { FoodFixRow(action: fix) }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("today.weekFood")
        }
    }

    func ultra(_ share: Double, status: QualityReport.Status) -> some View {
        let aim = QualityAnalyst.ultraAim
        return FoodGauge(
            title: "Ultra-processed", aim: "aim under \(Format.percent(aim))", value: Format.whole(share * 100), unit: "%", fraction: share,
            color: status.color, marker: aim,
            spoken: "Ultra-processed, \(Format.percent(share)) of calories, aim under \(Format.percent(aim))")
    }

    func fermented(_ numbers: WeekFoodFacts.Numbers) -> some View {
        FoodGauge(
            title: "Fermented foods", aim: "aim most days", value: "\(numbers.fermentedDays)", unit: "of \(numbers.days) days",
            fraction: numbers.fermentedShare, color: numbers.fermentedStatus.color,
            spoken: "Fermented foods on \(numbers.fermentedDays) of \(numbers.days) days, aim most days")
    }

    func fiber(_ fiber: WeekFoodFacts.Fiber) -> some View {
        let (reading, amount, target) = (fiber.reading, fiber.amount, fiber.target)
        let unit = reading.nutrient.unit
        return FoodGauge(
            title: reading.nutrient.label, aim: "a day, of \(Format.nutrient(target, unit))", value: Format.whole(amount), unit: unit.symbol,
            fraction: amount / target, color: Ink.text2,
            spoken: "\(reading.nutrient.label), \(Format.nutrient(amount, unit)) a day of \(Format.nutrient(target, unit))")
    }
}

/// One of the week's numbers: its name and aim, the number, and a thin ruler, the aim marked on it
/// where it's a line to stay under.
private struct FoodGauge: View {
    let title: String
    let aim: String
    let value: String
    let unit: String
    let fraction: Double
    let color: Color
    var marker: Double?
    let spoken: String

    var body: some View {
        let name = HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Ink.text)
            Text(aim).font(.caption).foregroundStyle(Ink.text3)
        }
        let number = Measure(value: value, unit: unit, size: 17).foregroundStyle(Ink.text)
        VStack(alignment: .leading, spacing: 7) {
            // The number under the name where they don't fit on a line.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    name.lineLimit(1)
                    Spacer(minLength: 8)
                    number
                }
                VStack(alignment: .leading, spacing: 2) {
                    name
                    number
                }
            }
            Ruler(value: fraction, color: color, height: 6, divisions: 0, marker: marker)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }
}

/// The one fix the week's food calls for, in a line, with Log where there's a food to log: the
/// shortest nutrient's food, a fermented food, or the swap for what made it ultra-processed.
private struct FoodFixRow: View {
    @Environment(AppModel.self) private var model
    let action: FoodAction

    var body: some View {
        let words = words
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(words.title).font(.subheadline.weight(.semibold)).foregroundStyle(Ink.text)
                    .fixedSize(horizontal: false, vertical: true)
                Text(words.caption).font(.caption).foregroundStyle(Ink.text3).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            if let log {
                Button(action: log.run) {
                    Text("Log").frame(minWidth: 32)
                }
                .secondaryAction()
                .fixedSize()
                .accessibilityLabel(log.spoken)
                .accessibilityIdentifier("today.weekFood.log")
            }
        }
        .contextMenu {
            Button("Not now", systemImage: "eye.slash") { model.hideNutrient(action.hideKey) }
                .accessibilityIdentifier("today.weekFood.notNow")
        }
        .accessibilityIdentifier("today.weekFood.fix")
    }

    var words: (title: String, caption: String) {
        switch action {
        case .nutrient(let reading):
            let low = reading.status == .low
            let title = low ? "Low on \(reading.nutrient.inSentence)" : "\(reading.nutrient.label) has run high"
            if let fix = microFix(reading) {
                return (
                    title,
                    "\(fix.yours ? "Your " : "")\(Format.shortName(fix.food)), \(fix.portion), adds \(Format.nutrient(fix.amount, fix.nutrient.unit))."
                )
            }
            if !low, !reading.sources.isEmpty {
                return (title, "Most came from \(reading.sources.prefix(2).joined(separator: " and ")); a swap there does the most.")
            }
            return (title, reading.nutrient.why)
        case .quality(.ultra):
            guard let source = model.analysis?.quality.ultraSources.first else {
                return ("Less ultra-processed", "The aim is under \(Format.percent(QualityAnalyst.ultraAim)) of calories.")
            }
            return ("A swap for \(FoodLabel.firstTwoParts(source.name))", QualitySwap.advice(for: source))
        case .quality(.fermented):
            guard let fix = model.fermentedFix else { return ("Something fermented", "Yogurt, kefir, kimchi or sauerkraut, most days.") }
            return ("Something fermented today", "\(fix.yours ? "Your " : "")\(Format.shortName(fix.food)), \(fix.portion), counts for today.")
        }
    }

    struct Log {
        let spoken: String
        let run: () -> Void
    }

    /// The food to log, where the fix has one.
    var log: Log? {
        switch action {
        case .nutrient(let reading):
            guard let fix = microFix(reading) else { return nil }
            return Log(spoken: "Log \(fix.portion) of \(Format.shortName(fix.food))") {
                model.log([model.entry(for: fix.food, count: fix.count, unit: fix.unit, source: .search)])
            }
        case .quality(.fermented):
            guard let fix = model.fermentedFix else { return nil }
            return Log(spoken: "Log \(fix.portion) of \(Format.shortName(fix.food))") {
                model.log([model.entry(for: fix.food, count: fix.count, unit: fix.unit, source: .search)])
            }
        case .quality(.ultra):
            return nil
        }
    }

    func microFix(_ reading: NutrientReading) -> MicroFix? {
        model.microFix.flatMap { $0.nutrient.key == reading.nutrient.key ? $0 : nil }
    }
}

extension AppModel {
    /// This week's food on Today, with what's logged today, the food found for the shortest nutrient, and what's put away. Nil with
    /// nothing to show.
    var weekFood: WeekFoodFacts? {
        guard let analysis else { return nil }
        return WeekFoodFacts(
            analysis, todays: entries(on: today), fix: microFix.map { ($0.nutrient.key, $0.food.id) }, isHidden: { isNutrientHidden($0) })
    }
}
