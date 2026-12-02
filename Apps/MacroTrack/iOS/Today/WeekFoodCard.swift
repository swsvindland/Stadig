import FoodDatabase
import NutritionEngine
import SwiftUI
import SystemCore

/// This week's food on Today: the ultra-processed share against its 20% aim, the days with
/// something fermented, and fiber a day, as thin rulers (the numbers Progress's food quality
/// reads), then the one fix the week calls for (`FoodAction.week`, past what's urgent, which Up
/// next has), with Log where it has a food to log. Not there until the week has the
/// complete days those numbers need, unless there's a fix.
struct WeekFoodCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let analysis = model.analysis {
            let report = analysis.quality
            let enough = report.days.count >= QualityAnalyst.minimumDays
            let fiber = analysis.micros.reading("fiber")
            // Up next has the day's own asks, so the week's food has a place of its own here.
            let fix = FoodAction.week(analysis, model: model).first { !$0.isUrgent }
            if enough || fix != nil {
                VStack(alignment: .leading, spacing: 8) {
                    SectionEyebrow("This week's food", detail: enough ? "Last \(report.days.count) complete days" : nil)
                        .padding(.horizontal, 4)
                    RowCard(minHeight: 52) {
                        if enough {
                            if report.known { ultra(report) }
                            fermented(report)
                            if let fiber, fiber.status != .unknown, let target = fiber.target, target > 0 { self.fiber(fiber, target: target) }
                        }
                        if let fix { FoodFixRow(action: fix) }
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("today.weekFood")
            }
        }
    }

    func ultra(_ report: QualityReport) -> some View {
        let share = report.share(.ultraProcessed) ?? 0
        let aim = QualityAnalyst.ultraAim
        return FoodGauge(
            title: "Ultra-processed", aim: "aim under \(Format.percent(aim))", value: Format.whole(share * 100), unit: "%", fraction: share,
            color: report.ultraStatus.color, marker: aim,
            spoken: "Ultra-processed, \(Format.percent(share)) of calories, aim under \(Format.percent(aim))")
    }

    func fermented(_ report: QualityReport) -> some View {
        let days = report.days.count
        return FoodGauge(
            title: "Fermented foods", aim: "aim most days", value: "\(report.fermentedDays)", unit: "of \(days) days",
            fraction: days > 0 ? Double(report.fermentedDays) / Double(days) : 0, color: report.fermentedStatus.color,
            spoken: "Fermented foods on \(report.fermentedDays) of \(days) days, aim most days")
    }

    func fiber(_ reading: NutrientReading, target: Double) -> some View {
        let unit = reading.nutrient.unit
        let amount = reading.daily ?? reading.measured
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
            Button("Not now", systemImage: "eye.slash") { model.hideNutrient(hideKey) }
                .accessibilityIdentifier("today.weekFood.notNow")
        }
        .accessibilityIdentifier("today.weekFood.fix")
    }

    var hideKey: String {
        switch action {
        case .nutrient(let reading): reading.nutrient.key
        case .quality(let kind): kind.hideKey
        }
    }

    var words: (title: String, caption: String) {
        switch action {
        case .nutrient(let reading):
            let low = reading.status == .low
            let title = low ? "Low on \(Format.inSentence(reading.nutrient))" : "\(reading.nutrient.label) has run high"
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
            return ("A swap for \(Format.shortName(source.name))", QualitySwap.advice(for: source))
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

/// A food-quality action of the week's: too much ultra-processed food, or too little fermented.
enum QualityAction: String {
    case ultra, fermented

    /// The key "Not now" puts it away under, beside the nutrients'.
    var hideKey: String { "quality.\(rawValue)" }
}

/// One thing the week's food calls for: a nutrient off its target (over a safe upper limit it's
/// urgent, and Up next's), or a food-quality action.
enum FoodAction: Identifiable {
    case nutrient(NutrientReading)
    case quality(QualityAction)

    var id: String {
        switch self {
        case .nutrient(let reading): reading.nutrient.key
        case .quality(let kind): kind.hideKey
        }
    }

    /// Over a safe upper limit: about safety, not food quality, so Up next says it.
    var isUrgent: Bool {
        if case .nutrient(let reading) = self { return reading.overUpper }
        return false
    }

    /// What the week's food calls for, in order: a lot of ultra-processed food, then the most
    /// pressing nutrient, then fermented foods. Each is left out while put away ("Not now"), the
    /// nutrient once today has its food, and fermented foods once today has one.
    static func week(_ analysis: MacroAnalysis, model: AppModel) -> [FoodAction] {
        let todays = model.entries(on: model.today)
        var list: [FoodAction] = []
        if analysis.quality.ultraStatus == .off, !model.isNutrientHidden(QualityAction.ultra.hideKey) {
            list.append(.quality(.ultra))
        }
        if let nutrient = analysis.micros.flagged.first(where: { !model.isNutrientHidden($0.nutrient.key) }) {
            // Done for today once its food is logged; the week's numbers catch up tomorrow.
            let fixed =
                model.microFix.map { fix in fix.nutrient.key == nutrient.nutrient.key && todays.contains { $0.foodID == fix.food.id } } ?? false
            if !fixed { list.append(.nutrient(nutrient)) }
        }
        if analysis.quality.fermentedStatus == .off, !model.isNutrientHidden(QualityAction.fermented.hideKey),
            !todays.contains(where: Fermented.isFermented)
        {
            list.append(.quality(.fermented))
        }
        return list
    }
}
