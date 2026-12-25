import FoodDatabase
import FoodLogging
import NutritionEngine
import SwiftUI
import SystemCore

extension Format {
    /// "2,150 mg", "3.2 µg", "14 g".
    static func nutrient(_ value: Double, _ unit: NutrientUnit) -> String {
        "\(value.formatted(.number.precision(.fractionLength(0...NutrientAmount.digits(for: value))))) \(unit.symbol)"
    }

    /// A catalog name short enough for a sentence: "Potatoes, baked" from "Potatoes, baked, flesh, without salt".
    static func shortName(_ food: Food) -> String { FoodLabel.firstTwoParts(food.name) }
}

extension NutrientReading.Status {
    var color: Color {
        switch self {
        case .low, .high: Ink.ok
        case .ok: Ink.good
        case .unknown: Ink.text3
        }
    }
}

/// One nutrient against its target: its numbers over a thin ruler, the target marked two-thirds
/// along so going over shows.
struct NutrientBar: View {
    let reading: NutrientReading

    var body: some View {
        let unit = reading.nutrient.unit
        let name = Text(reading.nutrient.label).font(.subheadline.weight(.semibold)).foregroundStyle(Ink.text)
        let numbers = HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(value).font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(reading.status == .unknown ? Ink.text3 : Ink.text)
            if let target = reading.target {
                Text("/ \(Format.nutrient(target, unit))").font(.caption.monospacedDigit()).foregroundStyle(Ink.text3)
            }
        }
        VStack(alignment: .leading, spacing: 6) {
            // The numbers under the name where they don't fit beside it, rather than every word broken.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    name
                    Spacer(minLength: 8)
                    numbers
                }
                VStack(alignment: .leading, spacing: 2) {
                    name
                    numbers
                }
            }
            Ruler(value: reading.ruler, color: reading.status.color, height: 6, divisions: 0, marker: NutrientReading.rulerTarget)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(reading.nutrient.label): \(value)\(reading.target.map { " of \(Format.nutrient($0, unit))" } ?? ""), \(statusWords)")
    }

    var value: String {
        guard let shown = reading.shown else { return "not enough data" }
        return "\(reading.isEstimated ? "≈ " : "")\(Format.nutrient(shown, reading.nutrient.unit))"
    }

    var statusWords: String {
        switch reading.standing {
        case .low: "low"
        case .overLimit: "over the safe upper limit"
        case .over: "over"
        case .fine: "fine"
        case .unknown: "unknown"
        }
    }
}

/// The week's vitamins and minerals on Progress: the ones watched as rulers, under a title that
/// opens every nutrient on a page of its own.
struct NutrientsCard: View {
    let report: MicroReport

    var body: some View {
        let ready = report.isReady
        VStack(alignment: .leading, spacing: 12) {
            if ready {
                // At the card's head rather than its foot, which is where the composer sits once
                // Progress is scrolled to its end.
                NavigationLink {
                    AllNutrientsView(report: report)
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        CardTitle("Vitamins and minerals", detail: "All \(report.readings.count)")
                        Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Ink.text3)
                    }
                    // A fingertip's height to hit, taken back from the card's layout.
                    .frame(minHeight: 44)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .padding(.vertical, -12)
                .accessibilityLabel("Vitamins and minerals, all \(report.readings.count) nutrients")
                .accessibilityIdentifier("progress.allNutrientsLink")
            } else {
                CardTitle("Vitamins and minerals")
                Text("After three complete days of logging, this shows which nutrients are running short, with a food that fixes each.")
                    .font(.subheadline).foregroundStyle(Ink.text2).fixedSize(horizontal: false, vertical: true)
            }
            if ready {
                ForEach(report.watched) { NutrientBar(reading: $0) }
                Text(
                    "Daily, from the last \(report.days.count) complete days. Packaged foods often list only what the label must, so a nutrient they skip is shown as unknown rather than low."
                )
                .font(.caption).foregroundStyle(Ink.text3).fixedSize(horizontal: false, vertical: true)
                SourcesLink([MacroSources.nutrients], screen: "progress.nutrients")
            }
        }
        .card()
    }
}

/// The week's vitamins and minerals as a table, where there's room: each nutrient's daily amount
/// against its target, how sure that is, and what supplements add.
struct NutrientTableCard: View {
    let report: MicroReport

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Vitamins and minerals").font(.callout.weight(.semibold))
                Spacer()
                if !report.days.isEmpty {
                    Text("Daily, last \(report.days.count) complete day\(report.days.count == 1 ? "" : "s")").font(.caption).foregroundStyle(
                        .secondary)
                }
            }
            if !report.isReady {
                Text("After three complete days of logging, this shows which nutrients are running short, with a food that fixes each.")
                    .font(.subheadline).foregroundStyle(.secondary)
            } else {
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 8) {
                    GridRow {
                        Text("Nutrient")
                        Text("A day").gridColumnAlignment(.trailing)
                        Text("Target").gridColumnAlignment(.trailing)
                        Text("Of target")
                        Text("Supplements").gridColumnAlignment(.trailing)
                        Text("Listed for").gridColumnAlignment(.trailing)
                        Text("Mostly from")
                    }
                    .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Divider()
                    ForEach(report.readings) { reading in
                        NutrientTableRow(reading: reading)
                    }
                }
                Text("Packaged foods often list only what the label must, so a nutrient they skip is shown as unknown rather than low.")
                    .font(.caption).foregroundStyle(.secondary)
                SourcesLink([MacroSources.nutrients], screen: "progress.nutrients")
            }
        }
        .card()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("progress.nutrients")
    }
}

private struct NutrientTableRow: View {
    let reading: NutrientReading

    var body: some View {
        let unit = reading.nutrient.unit
        GridRow {
            Text(reading.nutrient.label).help(reading.nutrient.why)
            Text(reading.shown.map { Format.nutrient($0, unit) } ?? "—").monospacedDigit()
            Text(reading.target.map { "\(reading.nutrient.goal == .atLeast ? "" : "≤ ")\(Format.nutrient($0, unit))" } ?? "—")
                .monospacedDigit().foregroundStyle(.secondary)
            HStack(spacing: 8) {
                NutrientFill(reading: reading).frame(width: 90)
                Text(status).font(.caption).foregroundStyle(Ink.words(reading.status.color))
            }
            Text(reading.supplemented > 0 ? Format.nutrient(reading.supplemented, unit) : "—").monospacedDigit()
                .foregroundStyle(reading.supplemented > 0 ? .primary : .tertiary)
            Text(reading.coverage > 0 ? Format.percent(reading.coverage) : "—").monospacedDigit().foregroundStyle(.secondary)
            Text(reading.sources.prefix(2).joined(separator: ", ")).font(.caption).foregroundStyle(.secondary).lineLimit(1)
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
    }

    var status: String {
        switch reading.standing {
        case .low: "Low"
        case .overLimit: "Over the limit"
        case .over: "High"
        case .fine: "Fine"
        case .unknown: "Unknown"
        }
    }
}

/// A nutrient's share of its target as a small bar, the target two-thirds along.
private struct NutrientFill: View {
    let reading: NutrientReading

    var body: some View {
        Ruler(value: reading.ruler, color: reading.status.color, height: 6, divisions: 0, marker: NutrientReading.rulerTarget)
            .accessibilityHidden(true)
    }
}

/// Every nutrient followed, on a page pushed from Progress: what's short first, then what's over,
/// then what's on target and what too little of the food says, each with why it matters and how
/// much of what was eaten lists it.
struct AllNutrientsView: View {
    @Environment(\.horizontalSizeClass) private var sizeClass
    let report: MicroReport

    var body: some View {
        // The Mac reports no size class: it always has room.
        let wide = sizeClass != .compact
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if !wide { DetailHeader(eyebrow: "Progress", title: "Nutrients") }
                Text(summary).font(.subheadline).foregroundStyle(Ink.text2).fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
                ForEach(report.bands, id: \.status) { band in
                    let words = Self.words(band.status)
                    RowCard(title: words.title, detail: words.detail) {
                        ForEach(band.readings) { NutrientDetailRow(reading: $0) }
                    }
                }
                Text(
                    "Daily targets are the US National Academies' recommended intakes for adults of your age and sex; fiber is 14 g per 1,000 kcal and saturated fat under 10% of calories. Supplements you tick off count too, and where there's a safe upper limit, going over it is flagged."
                )
                .font(.caption).foregroundStyle(Ink.text3).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
                SourcesLink([MacroSources.nutrients], screen: "progress.allNutrients").padding(.horizontal, 4)
            }
            .padding(.horizontal, 16)
            .padding(.top, wide ? 16 : 0)
            .padding(.bottom, 24)
            .readableWidth()
        }
        .background(.pageBackground)
        .detailPage(title: "Nutrients", wide: wide)
        .pushedPage()
        .accessibilityIdentifier("progress.allNutrients")
    }

    /// "A day, from the last 7 complete days. The line on each ruler is its target."
    var summary: String {
        let days = report.days.count
        return "A day, from the last \(days) complete day\(days == 1 ? "" : "s"). The line on each ruler is its target."
    }

    /// A card's title, and what puts a nutrient in it.
    static func words(_ status: NutrientReading.Status) -> (title: String, detail: String?) {
        switch status {
        case .low: ("Running short", "Under 70% of target")
        case .high: ("Over", "Past a limit")
        case .ok: ("On target", nil)
        case .unknown: ("Not enough data", "Too few foods list it")
        }
    }
}

/// A nutrient on the full list: its ruler, why it matters, and what the numbers rest on.
private struct NutrientDetailRow: View {
    let reading: NutrientReading

    var body: some View {
        let unit = reading.nutrient.unit
        VStack(alignment: .leading, spacing: 6) {
            NutrientBar(reading: reading)
            Text(reading.nutrient.why).font(.caption).foregroundStyle(Ink.text3).fixedSize(horizontal: false, vertical: true)
            if reading.overUpper, let upper = reading.upper {
                Text("Over the safe upper limit of \(Format.nutrient(upper, unit)) a day").font(.caption.weight(.semibold)).foregroundStyle(
                    Ink.words(Ink.bad))
            }
            if !reading.notes.isEmpty {
                Text(reading.notes.map(words).joined(separator: " · ")).font(.caption2).foregroundStyle(Ink.text3).fixedSize(
                    horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 4)
    }

    /// What the number rests on: how much of the food lists it, what supplements add, where most came from.
    func words(_ note: NutrientReading.Note) -> String {
        switch note {
        case .listed(let share): "Listed for \(Format.percent(share)) of the calories eaten"
        case .supplements(let amount): "\(Format.nutrient(amount, reading.nutrient.unit)) a day from supplements"
        case .mostFrom(let sources): "Most from \(sources.joined(separator: " and "))"
        }
    }
}

/// A portion's vitamins and minerals, as a share of the day's targets.
struct PortionNutrientsView: View {
    @Environment(AppModel.self) private var model
    let food: Food
    let count: Double
    let unit: PortionUnit
    /// Every row in view, as a panel of its own (the Foods inspector), rather than folded away.
    var open = false
    @State private var expanded = false

    var body: some View {
        let portion = PortionNutrients(
            food, count: count, unit: unit, sex: model.profile?.sex, age: model.profile?.age(on: model.today),
            kcal: PortionNutrients.kcal(model.analysis))
        if open {
            list(portion)
        } else if !portion.rows.isEmpty {
            DisclosureGroup(isExpanded: $expanded) {
                list(portion)
            } label: {
                Text("Vitamins and minerals").font(.subheadline.weight(.medium))
            }
        }
    }

    /// Each nutrient the food lists, with its share of the day's target.
    @ViewBuilder
    func list(_ portion: PortionNutrients) -> some View {
        ForEach(portion.rows, id: \.info.key) { row in
            HStack {
                Text(row.info.label).font(.subheadline)
                Spacer()
                Text(Format.nutrient(row.value, row.info.unit)).font(.subheadline.monospacedDigit())
                if let share = row.share {
                    Text(Format.percent(share)).font(.caption.monospacedDigit()).foregroundStyle(.secondary).frame(
                        width: 44, alignment: .trailing)
                }
            }
        }
        if let sugar = portion.sugar {
            LabeledContent("Sugar", value: Format.nutrient(sugar, .g)).font(.subheadline)
        }
        if open, portion.rows.isEmpty, portion.sugar == nil {
            Text("This food lists no vitamins or minerals.").font(.subheadline).foregroundStyle(.secondary)
        }
    }
}
