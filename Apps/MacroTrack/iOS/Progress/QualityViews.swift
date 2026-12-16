import FoodDatabase
import NutritionEngine
import SwiftUI
import SystemCore

extension Processing {
    /// On the palette's good-to-bad scale: whole and kitchen staples good (the staples quieter, to
    /// tell them apart in one bar), processed so-so, ultra-processed bad.
    var color: Color {
        switch self {
        case .whole: Ink.good
        case .culinary: Ink.good.opacity(0.55)
        case .processed: Ink.ok
        case .ultraProcessed: Ink.bad
        }
    }

    /// "Whole food", "Ultra-processed": for one food.
    var tag: String { self == .whole ? "Whole food" : label }
}

extension QualityReport.Status {
    var color: Color {
        switch self {
        case .good: Ink.good
        case .fair: Ink.ok
        case .off: Ink.bad
        case .unknown: Ink.text3
        }
    }
}

/// How processed a food is, and whether it's fermented, under its name.
struct FoodQualityTags: View {
    let processing: Processing?
    let fermented: Bool

    var body: some View {
        if processing != nil || fermented {
            HStack(spacing: 6) {
                if let processing { tag(processing.tag, processing.color) }
                if fermented { tag("Fermented", Ink.text2) }
            }
            .padding(.top, 2)
        }
    }

    func tag(_ text: String, _ color: Color) -> some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color.opacity(0.16), in: .capsule)
            .foregroundStyle(color)
    }
}

/// The week's calories by NOVA group, as one bar.
struct ProcessingBar: View {
    let report: QualityReport

    var body: some View {
        GeometryReader { proxy in
            HStack(spacing: 2) {
                ForEach(Processing.allCases, id: \.self) { group in
                    let share = report.shares[group] ?? 0
                    if share > 0 {
                        Rectangle().fill(group.color).frame(width: max(3, (proxy.size.width - 6) * share))
                    }
                }
            }
            .clipShape(.capsule)
        }
        .frame(height: 12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            Processing.allCases.compactMap { g in report.shares[g].map { "\(g.label) \(Format.percent($0))" } }.joined(separator: ", "))
    }
}

/// Whole against ultra-processed, fermented foods and fiber, on Progress.
struct QualityCard: View {
    let report: QualityReport
    let fiber: NutrientReading?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // The days under the title where the two don't fit on a line.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    title
                    Spacer()
                    days
                }
                VStack(alignment: .leading, spacing: 2) {
                    title
                    days
                }
            }
            if report.days.count < QualityAnalyst.minimumDays {
                Text(
                    "After three complete days of logging, this shows how much of what you eat is whole food, how much is ultra-processed, and how often something fermented is in it."
                )
                .font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            } else {
                processing
                Divider()
                fermented
                if let fiber, fiber.status != .unknown {
                    Divider()
                    NutrientBar(reading: fiber)
                }
                SourcesLink([MacroSources.quality], screen: "progress.quality")
            }
        }
        .card()
    }

    var title: some View { Text("Food quality").font(.callout.weight(.semibold)) }

    @ViewBuilder var days: some View {
        if !report.days.isEmpty {
            Text("Last \(report.days.count) complete day\(report.days.count == 1 ? "" : "s")").font(.caption).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder var processing: some View {
        if report.known {
            VStack(alignment: .leading, spacing: 10) {
                ProcessingBar(report: report)
                legend
                row(
                    title: "Ultra-processed", value: Format.percent(report.share(.ultraProcessed) ?? 0),
                    aim: "under \(Format.percent(QualityAnalyst.ultraAim))", status: report.ultraStatus)
                if !report.ultraSources.isEmpty, report.ultraStatus != .good {
                    Text(
                        "Most from \(report.ultraSources.prefix(2).map { "\(Format.shortName($0.name)) (\(Format.percent($0.share)))" }.joined(separator: " and "))."
                    )
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                if report.ultraStatus != .good {
                    Text("In a small trial, people ate about 500 kcal a day more when their meals were ultra-processed.")
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                if report.coverage < 0.95 {
                    Text("How processed it is is known for \(Format.percent(report.coverage)) of the calories logged.")
                        .font(.caption2).foregroundStyle(.tertiary)
                }
            }
        } else {
            Text(
                "Too little of what was logged says how processed it is (\(Format.percent(report.coverage)) of the calories). Foods from the catalogs and barcodes usually do; quick adds and your own foods don't."
            )
            .font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    var legend: some View {
        let groups = Processing.allCases.filter { (report.shares[$0] ?? 0) >= 0.005 }
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { ForEach(groups, id: \.self) { legendItem($0) } }
            VStack(alignment: .leading, spacing: 4) { ForEach(groups, id: \.self) { legendItem($0) } }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }

    func legendItem(_ group: Processing) -> some View {
        HStack(spacing: 4) {
            Circle().fill(group.color).frame(width: 8, height: 8)
            Text("\(group.label) \(Format.percent(report.shares[group] ?? 0))").monospacedDigit()
        }
    }

    var fermented: some View {
        VStack(alignment: .leading, spacing: 4) {
            row(
                title: "Fermented foods", value: "\(report.fermentedDays) of \(report.days.count) days",
                aim: "most days", status: report.fermentedStatus)
            Text(
                report.fermentedFoods.isEmpty
                    ? "In a small Stanford trial, yogurt, kefir, kimchi or sauerkraut every day made gut bacteria more varied and lowered markers of inflammation."
                    : "From \(report.fermentedFoods.prefix(2).map(Format.shortName).joined(separator: " and "))."
            )
            .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    func row(title: String, value: String, aim: String, status: QualityReport.Status) -> some View {
        let name = HStack(alignment: .firstTextBaseline) {
            Circle().fill(status.color).frame(width: 8, height: 8)
            Text(title).font(.subheadline.weight(.medium))
        }
        let numbers = HStack(alignment: .firstTextBaseline) {
            Text(value).font(.subheadline.monospacedDigit())
            Text("aim \(aim)").font(.caption).foregroundStyle(.secondary)
        }
        // The numbers under the name where they don't fit beside it, rather than all in columns.
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) {
                name
                Spacer()
                numbers
            }
            VStack(alignment: .leading, spacing: 2) {
                name
                numbers
            }
        }
        .accessibilityElement(children: .combine)
    }
}
