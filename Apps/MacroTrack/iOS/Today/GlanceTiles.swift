import NutritionEngine
import SwiftUI
import SystemCore

/// Today's tiles: the few numbers the person tracks (`AppModel.glances`), two to a row with an odd
/// last one across both, and one to a row at the accessibility sizes. Each is a tap to where its
/// number lives: the weigh-in (then the trend on Progress), Today's own Drinks card past the water's
/// +, the Supplements tab, and the fast.
struct GlanceTiles: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let glances: [Glance]
    /// The water tile's tap past its +: the Drinks card further down Today.
    let showDrinks: () -> Void

    /// Between a tile's lines: the number 6 points under the eyebrow (the spacer between them takes
    /// it twice), and the line close under the number, whose own line leaves room under its digits.
    static let lineSpacing: CGFloat = 3

    var body: some View {
        if !glances.isEmpty {
            let columns = typeSize.isAccessibilitySize ? 1 : 2
            Grid(horizontalSpacing: 10, verticalSpacing: 10) {
                ForEach(Self.rows(glances, columns: columns), id: \.self) { row in
                    GridRow {
                        ForEach(row) { glance in
                            GlanceTile(glance: glance, showDrinks: showDrinks)
                                .gridCellColumns(row.count < columns ? columns : 1)
                        }
                    }
                }
            }
        }
    }

    /// The tiles a row at a time.
    static func rows(_ glances: [Glance], columns: Int) -> [[Glance]] {
        stride(from: 0, to: glances.count, by: columns).map { Array(glances[$0..<min($0 + columns, glances.count)]) }
    }

    /// The Weight tile's line under the reading: "−0.45 a week, slower than planned", or `short`,
    /// "−0.45 a week, slower", where the rest doesn't fit beside the other tile.
    static func pace(_ weekly: String, _ verdict: PhasePace.Verdict?, short: Bool = false) -> String {
        "\(weekly) a week\(verdict.map { ", \(short ? shortWords($0) : words($0))" } ?? "")"
    }

    /// "on pace", "slower than planned": the verdict as the end of a line.
    static func words(_ pace: PhasePace.Verdict) -> String {
        let label = pace.label.hasSuffix(".") ? String(pace.label.dropLast()) : pace.label
        return label.prefix(1).lowercased() + label.dropFirst()
    }

    /// The verdict in a word or two: "slower", "off course".
    static func shortWords(_ pace: PhasePace.Verdict) -> String {
        switch pace {
        case .faster: "faster"
        case .slower: "slower"
        default: words(pace)
        }
    }

    /// "Since lunch", or "Since your snack": the meal by its name on the Log tab's cards.
    static func since(_ meal: Moment) -> String {
        let name = MealName.of(meal)
        switch name {
        case "Breakfast", "Lunch", "Dinner": return "Since \(name.lowercased())"
        default: return "Since your \(name.lowercased())"
        }
    }
}

/// A tile: what it measures as the eyebrow, its number, and a line or a thin ruler under it, a tap
/// as a whole. Water's + is a button of its own in the corner.
private struct GlanceTile: View {
    @Environment(AppModel.self) private var model
    let glance: Glance
    let showDrinks: () -> Void

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: GlanceTiles.lineSpacing) {
                switch glance {
                case .weight: WeightGlanceView()
                case .water: WaterGlanceView()
                case .supplements: SupplementsGlanceView()
                case .lastMeal: LastMealGlanceView()
                }
            }
            // The board's 88 points at the least, and as tall as the other tile in its row.
            .frame(maxWidth: .infinity, minHeight: 68, maxHeight: .infinity, alignment: .topLeading)
            .padding(.vertical, 8)
            .tightCard()
            .contentShape(.rect(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .hoverHighlight()
        .accessibilityHint(hint)
        .accessibilityIdentifier("today.glance.\(glance.rawValue)")
        .overlay(alignment: .topTrailing) {
            if glance == .water { AddWaterButton() }
        }
    }

    func open() {
        switch glance {
        case .weight: model.openWeight()
        case .water: showDrinks()
        case .supplements: model.tab = .supplements
        case .lastMeal: model.showFast = true
        }
    }

    var hint: String {
        switch glance {
        case .weight:
            if case .weighIn = model.weightGlance { return "Opens the weigh-in" }
            return "Opens the trend on Progress"
        case .water: return "Shows today's drinks"
        case .supplements: return "Opens Supplements"
        case .lastMeal: return "Opens the fast"
        }
    }
}

/// Before today's reading, "Weigh in" with the last one to go by; after it, the reading and how
/// fast the trend is moving, in the pace's colour.
private struct WeightGlanceView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let unit = model.units.weight
        Text("Weight").eyebrow()
        Spacer(minLength: 0)
        switch model.weightGlance {
        case .weighIn(let last):
            Text("Weigh in").font(.title3.weight(.bold)).foregroundStyle(Ink.text)
            Text(
                last.map { "Last \(Format.weight($0.kg, unit: unit)), \(Format.relative($0.day, today: model.today))" }
                    ?? "First thing, after the bathroom"
            )
            .font(.caption).foregroundStyle(Ink.text3).lineLimit(2)
        case .weighed(let reading, let weekly):
            Measure(value: Format.number(unit.fromKilograms(reading.kg)), unit: unit.symbol).foregroundStyle(Ink.text)
            if let weekly {
                let pace = model.analysis?.pace
                let amount = Format.signed(unit.fromKilograms(weekly))
                let line = GlanceTiles.pace(amount, pace)
                // A line, as the tile beside it has: on two, the second row of tiles went under the
                // composer's fade on a 6.1-inch phone. The verdict's first word where the whole
                // doesn't fit, and wrapped only where neither does (the larger text sizes).
                ViewThatFits(in: .horizontal) {
                    Text(line).lineLimit(1)
                    Text(GlanceTiles.pace(amount, pace, short: true)).lineLimit(1)
                    Text(line)
                }
                .font(.caption).foregroundStyle(pace.map { Ink.words($0.color) } ?? Ink.text3)
                .accessibilityLabel(line)
            }
        }
    }
}

/// Water so far of the day's aim, over a thin ruler.
private struct WaterGlanceView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Text("Water").eyebrow()
        Spacer(minLength: 0)
        if let hydration = model.analysis?.hydration {
            let amount = Self.amount(hydration, ounces: model.fluidOunces)
            Measure(value: amount.value, unit: amount.unit).foregroundStyle(Ink.text)
            Ruler.thin(hydration.fraction).accessibilityHidden(true)
        } else {
            Measure(value: "–").foregroundStyle(Ink.text3)
        }
    }

    /// "1.25" "of 3 L", or "42" "of 101 fl oz".
    static func amount(_ hydration: HydrationDay, ounces: Bool) -> (value: String, unit: String) {
        if ounces {
            return ("\(Int((hydration.total / 29.5735).rounded()))", "of \(Int((hydration.target / 29.5735).rounded())) fl oz")
        }
        return (Format.number(hydration.total / 1000, digits: 2), "of \(Format.number(hydration.target / 1000, digits: 1)) L")
    }
}

/// The tile's + in its corner: the first of the water sizes, a glass, in one tap.
private struct AddWaterButton: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let size = model.waterSizes.first {
            Button {
                model.addWater(ml: size.ml)
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Ink.words(.accentColor))
                    .frame(width: 30, height: 30)
                    .background(Color.accentColor.opacity(Platform.isVision ? 0.6 : 0.15), in: .circle)
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .hoverHighlight()
            .padding(2)
            .accessibilityLabel("Add \(Format.volume(size.ml, ounces: model.fluidOunces)) of water")
            .accessibilityIdentifier("today.glance.water.add")
        }
    }
}

/// What's left to take and which, or once they're all marked, what was taken.
private struct SupplementsGlanceView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let doses = model.doses(on: model.today)
        let summary = SupplementPlan.summary(doses)
        Text("Supplements").eyebrow()
        Spacer(minLength: 0)
        Measure(value: summary.heroCount.formatted(), unit: summary.heroUnit).foregroundStyle(Ink.text)
        // A line, as the board has it: the Supplements tab has the rest of the names.
        Text(summary.allMarked ? summary.progressLabel : Self.names(doses))
            .font(.caption).foregroundStyle(Ink.text3).lineLimit(1)
    }

    /// The supplements still to take, each once: "Fish oil, Magnesium".
    static func names(_ doses: [DueDose]) -> String {
        var seen = Set<UUID>()
        return doses.filter { $0.open && seen.insert($0.supplement.id).inserted }.map(\.supplement.name).joined(separator: ", ")
    }
}

/// The time since the last meal, with last night's fast under it; while a fast runs, its time
/// against its goal instead. On the minute.
private struct LastMealGlanceView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let analysis = model.analysis
        TimelineView(.everyMinute) { context in
            VStack(alignment: .leading, spacing: GlanceTiles.lineSpacing) {
                if let fast = analysis?.fast?.fast {
                    let status = Fasting.status(fast, now: context.date)
                    Text("Fasting").eyebrow()
                    Spacer(minLength: 0)
                    DurationMeasure(interval: status.elapsed)
                    Ruler.thin(status.progress).accessibilityHidden(true)
                    Text(status.goalReached ? "Goal reached" : "of \(Format.goal(fast.goalHours))")
                        .font(.caption).foregroundStyle(status.goalReached ? Ink.words(Ink.good) : Ink.text3)
                } else if let last = analysis?.lastMeal {
                    Text(GlanceTiles.since(last)).eyebrow()
                    Spacer(minLength: 0)
                    DurationMeasure(interval: context.date.timeIntervalSince(last.end))
                    if let overnight = analysis?.eatingToday?.overnight {
                        Text("Overnight fast \(Format.duration(overnight.duration))").font(.caption).foregroundStyle(Ink.text3).lineLimit(2)
                    }
                } else {
                    Text("Last meal").eyebrow()
                    Spacer(minLength: 0)
                    Measure(value: "–").foregroundStyle(Ink.text3)
                    Text("Nothing logged yet").font(.caption).foregroundStyle(Ink.text3)
                }
            }
            .frame(maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

/// "2 h 30 m" with each unit set smaller, as `Measure` sets one, read as one phrase.
private struct DurationMeasure: View {
    let interval: TimeInterval

    var body: some View {
        let words = Format.duration(interval)
        let parts = words.split(separator: " ").map(String.init)
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            ForEach(Array(stride(from: 0, to: parts.count - 1, by: 2)), id: \.self) { index in
                Measure(value: parts[index], unit: parts[index + 1])
            }
        }
        .foregroundStyle(Ink.text)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(words)
    }
}
