import Charts
import NutritionEngine
import SwiftUI
import SystemCore

/// The weight trend as the hero, calories against target and maintenance, and the habit, under a
/// way into Your shape (the six scores). Then food quality, meal timing, and the vitamins and
/// minerals. With room, Your shape opens the page, the cards sit side by side, the charts are wider
/// with one range for both, and the vitamins and minerals are a table.
struct ProgressTab: View {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var range = 60

    var compact: Bool { sizeClass == .compact }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    if compact {
                        VStack(alignment: .leading, spacing: 12) {
                            PageHeader(eyebrow: eyebrow, title: "Progress") {
                                CircleIconButton(symbol: "scalemass", label: "Weigh in", identifier: "progress.weighIn") { model.showWeighIn = true }
                            }
                            if let analysis = model.analysis { list(analysis) }
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 24)
                        .readableWidth()
                    } else if let analysis = model.analysis {
                        VStack(alignment: .leading, spacing: 4) {
                            // The charts' one range and the weigh-in, as the page's own controls.
                            WideHeader(eyebrow: eyebrow, title: "Progress") {
                                InkSegmented(options: ProgressRange.allCases.map { ($0.days, $0.label) }, selection: $range)
                                    .frame(width: 240)
                                    .help("How far back the charts go")
                                    .accessibilityIdentifier("progress.range")
                                CircleIconButton(symbol: "scalemass", label: "Weigh in", identifier: "progress.weighIn") { model.showWeighIn = true }
                                    .help("Record a weigh-in")
                            }
                            board(analysis)
                        }
                        .padding(.top, 12)
                        .frame(maxWidth: 1180)
                        .frame(maxWidth: .infinity)
                    }
                }
                .roomForComposer()
                .background(.pageBackground)
                .navigationTitle("Progress")
                .widePage(!compact)
                .hidesNavigationBar()
                .windowTopRoom()
                // The Weight tile opens Progress on its weight card, wherever the tab was left scrolled.
                // The analysis may arrive after the tab does, so the request waits for the card to exist.
                .onAppear { showWeightCard(proxy) }
                .onChange(of: model.weightCardRequested) { showWeightCard(proxy) }
                .onChange(of: model.analysis != nil) { showWeightCard(proxy) }
            }
        }
    }

    private func showWeightCard(_ proxy: ScrollViewProxy) {
        guard model.weightCardRequested, model.analysis != nil else { return }
        model.weightCardShown()
        proxy.scrollTo(Self.weightCardID, anchor: .top)
    }

    private static let weightCardID = "progress.weightCard"

    var eyebrow: String { Self.eyebrow(model.analysis, today: model.today) }

    /// Where the plan is: "Cut, week 1 of 4".
    static func eyebrow(_ analysis: MacroAnalysis?, today: Day) -> String {
        switch analysis?.progressPlace(today: today) {
        case .phase(let kind, let week, let weeks): "\(kind.label), week \(week) of \(weeks)"
        case .assessment(let day, let total): "Assessment, day \(day) of \(total)"
        case .trend, nil: "Your trend"
        }
    }

    func list(_ analysis: MacroAnalysis) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            YourShapeRow()
            WeightCard(analysis: analysis, range: $range).id(Self.weightCardID)
            IntakeCard(analysis: analysis)
            DisciplineCard(analysis: analysis)
            QualityCard(report: analysis.quality, fiber: analysis.micros.reading("fiber"))
            if model.tracksMealTiming { MealTimingCard(report: analysis.mealTiming) }
            NutrientsCard(report: analysis.micros)
        }
    }

    func board(_ analysis: MacroAnalysis) -> some View {
        Grid(alignment: .topLeading, horizontalSpacing: 16, verticalSpacing: 16) {
            GridRow {
                YourShapeCard().gridCellColumns(2)
            }
            GridRow {
                WeightCard(analysis: analysis, range: $range, chartHeight: 280, showsRange: false)
                    .gridCellColumns(2)
                    .id(Self.weightCardID)
            }
            GridRow {
                IntakeCard(analysis: analysis, days: range, chartHeight: 220)
                VStack(spacing: 16) {
                    QualityCard(report: analysis.quality, fiber: analysis.micros.reading("fiber"))
                    DisciplineCard(analysis: analysis)
                }
            }
            if model.tracksMealTiming {
                GridRow {
                    MealTimingCard(report: analysis.mealTiming).gridCellColumns(2)
                }
            }
            GridRow {
                NutrientTableCard(report: analysis.micros).gridCellColumns(2)
            }
        }
        .padding([.horizontal, .bottom], 20)
    }
}

extension ProgressRange {
    var label: String {
        switch self {
        case .month: "1M"
        case .twoMonths: "2M"
        case .half: "6M"
        case .year: "1Y"
        }
    }
}

/// Target adherence on logged days as a score over a ruler (the 80% that starts the zone marked),
/// and how many days are logged at all.
struct DisciplineCard: View {
    let analysis: MacroAnalysis

    var body: some View {
        let score = analysis.discipline
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Nutrition discipline").font(.callout.weight(.semibold)).foregroundStyle(Ink.text)
                Spacer()
                Text(score.rate.map { Format.whole($0 * 100) } ?? "–").numeral(30).foregroundStyle(score.rate == nil ? Ink.text3 : Ink.text)
            }
            .accessibilityElement(children: .combine)
            // The score above says it, and the band under it what it means.
            Ruler(value: score.rate ?? 0, color: score.band == .below ? Ink.ok : Ink.good, height: 14, marker: 0.8)
                .accessibilityHidden(true)
            Text(score.band.map { "\($0.label). \(score.note)" } ?? score.note)
                .font(.caption).foregroundStyle(Ink.text2).fixedSize(horizontal: false, vertical: true)
            if let rate = analysis.loggingRate {
                Text("Logged \(Format.percent(rate)) of days in the last four weeks. Unlogged days are unknown, not misses.")
                    .font(.caption).foregroundStyle(Ink.text3).fixedSize(horizontal: false, vertical: true)
            }
        }
        .inkCard()
        .accessibilityIdentifier("progress.discipline")
    }
}

/// The trend's weight as the hero, how fast it's moving and what that means for the phase, then
/// the scale's readings as dots and the trend as a line: the line is what's real.
struct WeightCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    let analysis: MacroAnalysis
    @Binding var range: Int
    var chartHeight: CGFloat = 110
    /// The card's own range picker; off where the screen has one for every chart.
    var showsRange = true

    var rangePicker: some View {
        InkSegmented(options: ProgressRange.allCases.map { ($0.days, $0.label) }, selection: $range)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Range")
            .accessibilityIdentifier("progress.range")
    }

    var body: some View {
        let unit = model.units.weight
        let facts = WeightFacts(analysis, range: range, today: model.today)
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    if let latest = facts.latestKg {
                        Measure(value: Format.number(unit.fromKilograms(latest)), unit: unit.symbol, size: 76, weight: .heavy)
                            .foregroundStyle(Ink.text)
                            .accessibilityIdentifier("progress.trendWeight")
                    } else {
                        Text("Weight trend").font(.callout.weight(.semibold)).foregroundStyle(Ink.text)
                    }
                    Spacer(minLength: 8)
                    if let change = facts.weeklyKg {
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(Format.signed(unit.fromKilograms(change))).numeral(20).foregroundStyle(facts.verdict?.color ?? Ink.text)
                            Text("\(unit.symbol) a week").font(.caption).foregroundStyle(Ink.text3)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(Format.signed(unit.fromKilograms(change))) \(unit.symbol) a week")
                    }
                }
                if let sentence = facts.sentence {
                    Text(Self.words(sentence, unit: unit)).font(.subheadline).foregroundStyle(Ink.text).fixedSize(horizontal: false, vertical: true)
                }
            }
            if facts.hasChart {
                chart(facts, unit: unit)
                if typeSize.isAccessibilitySize {
                    // The range under the legend, the card's width, where beside it no label fits.
                    HStack(spacing: 12) {
                        legend(dot: true, "Scale")
                        legend(dot: false, "Trend")
                    }
                    if showsRange { rangePicker }
                } else {
                    HStack(spacing: 12) {
                        legend(dot: true, "Scale")
                        legend(dot: false, "Trend")
                        Spacer(minLength: 8)
                        if showsRange { rangePicker.frame(maxWidth: 196) }
                    }
                }
            } else {
                Text("Weigh in each morning and the trend appears after a few days.").font(.subheadline).foregroundStyle(Ink.text2)
            }
            if facts.misreads > 0 {
                Text(
                    "\(facts.misreads) reading\(facts.misreads == 1 ? "" : "s") far from the days around \(facts.misreads == 1 ? "it" : "them") left out as likely misreads."
                )
                .font(.caption).foregroundStyle(Ink.text3)
            }
            SourcesLink([MacroSources.scale, MacroSources.calories, MacroSources.lossRate], screen: "progress.weight")
        }
        .inkCard()
    }

    /// What the trend means for the phase, or for the person's own targets, in a sentence.
    static func words(_ sentence: PaceSentence, unit: WeightUnit) -> String {
        // A sentence has the target or the rate its words name.
        let target = sentence.target.map {
            "\(Format.number(unit.fromKilograms($0.kg))) \(unit.symbol) by \(Format.day($0.day, style: .dateTime.month(.abbreviated).day()))"
        }
        let rate = sentence.rateKg.map { "about \(Format.weeklyChange($0, unit: unit))" }
        return words(sentence, target: target ?? "", rate: rate ?? "")
    }

    private static func words(_ sentence: PaceSentence, target: String, rate: String) -> String {
        switch sentence.kind {
        case .ownHoldSoFar: "Your own targets aim to hold steady, from maintenance so far."
        case .ownHolding: "Holding steady, as your own targets aim to."
        case .ownDrifting: "Drifting: your own targets aim to hold steady."
        case .ownRateSoFar: "Your own targets aim for \(rate), from maintenance so far."
        case .ownOnPace: "On pace for your own targets: \(rate)."
        case .ownFaster: "Faster than your own targets aim for, \(rate)."
        case .ownSlower: "Slower than your own targets aim for, \(rate)."
        case .ownOffCourse: "Going the other way from your own targets, which aim for \(rate)."
        case .noPhase: "The line is the trend; the dots are the scale's day-to-day swings, mostly water."
        case .holding: "Holding steady, as maintenance should."
        case .drifting: "Drifting: maintenance aims to hold steady."
        case .onPace: "On pace to reach \(target)."
        case .faster: "Ahead of the plan, which aims for \(target)."
        case .slower: "Behind the plan, which aims for \(target)."
        case .offCourse: "Going the wrong way for a \(sentence.phase?.label.lowercased() ?? "phase"): the plan aims for \(target)."
        }
    }

    func chart(_ facts: WeightFacts, unit: WeightUnit) -> some View {
        let points = facts.points
        return VStack(spacing: 6) {
            Chart {
                ForEach(points, id: \.day) { p in
                    if let scale = p.scale {
                        PointMark(x: .value("Day", p.day.date()), y: .value("Scale", unit.fromKilograms(scale)))
                            .symbolSize(22)
                            .foregroundStyle(Ink.text3)
                    }
                    LineMark(x: .value("Day", p.day.date()), y: .value("Trend", unit.fromKilograms(p.trend)))
                        .interpolationMethod(.monotone)
                        .foregroundStyle(Color.accentColor)
                        .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                }
                if let last = points.last {
                    PointMark(x: .value("Day", last.day.date()), y: .value("Trend", unit.fromKilograms(last.trend)))
                        .symbol {
                            Circle().fill(Color.accentColor).frame(width: 10, height: 10)
                                .overlay { Circle().stroke(Ink.surface, lineWidth: 2.5) }
                        }
                }
            }
            .chartYScale(domain: WeightFacts.domain(points.flatMap { [$0.trend] + ($0.scale.map { [$0] } ?? []) }.map(unit.fromKilograms)))
            .chartXAxis(.hidden)
            .chartYAxis {
                AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { value in
                    AxisGridLine().foregroundStyle(Ink.hairline)
                    AxisValueLabel {
                        if let weight = value.as(Double.self) { Text(Format.number(weight)).font(.caption2).foregroundStyle(Ink.text3) }
                    }
                }
            }
            .frame(height: chartHeight)
            .accessibilityLabel("Weight over the last \(ProgressRange(rawValue: range)?.label ?? "\(range) days")")
            if let first = points.first?.day, let middle = facts.middle {
                HStack {
                    ScaleLabel(Format.day(first, style: .dateTime.month(.abbreviated).day()))
                    Spacer()
                    ScaleLabel(Format.day(middle, style: .dateTime.month(.abbreviated).day()))
                    Spacer()
                    ScaleLabel("Today")
                }
                .padding(.trailing, 28)
                .accessibilityHidden(true)
            }
        }
    }

    func legend(dot: Bool, _ title: String) -> some View {
        HStack(spacing: 6) {
            if dot {
                Circle().fill(Ink.text3).frame(width: 6, height: 6)
            } else {
                Capsule().fill(Color.accentColor).frame(width: 14, height: 2.5)
            }
            Text(title).font(.caption).foregroundStyle(Ink.text3)
        }
    }
}

/// The last four weeks (or `days`) of calories as bars, partly logged days on the track, against the
/// target (a solid line) and maintenance (dashed). Unlogged days are left blank.
struct IntakeCard: View {
    @Environment(AppModel.self) private var model
    let analysis: MacroAnalysis
    var days = 28
    var chartHeight: CGFloat = 60

    var body: some View {
        let facts = CalorieFacts(analysis, days: days, today: model.today)
        VStack(alignment: .leading, spacing: 10) {
            CardTitle("Calories", detail: Self.detail(facts))
            Chart {
                ForEach(facts.bars, id: \.day) { bar in
                    if let kcal = bar.kcal {
                        BarMark(x: .value("Day", bar.day.date(), unit: .day), y: .value("kcal", kcal))
                            .foregroundStyle(bar.full ? Color.accentColor : Ink.track)
                            .clipShape(.rect(topLeadingRadius: 3, topTrailingRadius: 3))
                    }
                }
                RuleMark(y: .value("Maintenance", facts.maintenance))
                    .foregroundStyle(Ink.text3).lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                if let kcal = facts.target {
                    RuleMark(y: .value("Target", kcal)).foregroundStyle(Ink.text).lineStyle(StrokeStyle(lineWidth: 1.5))
                }
            }
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .frame(height: chartHeight)
            .accessibilityLabel("Daily calories, \(title). Fully logged days are filled; partly logged days are grey.")
            HStack {
                legend(dashed: true, "Maintenance \(Format.whole(facts.maintenance))")
                Spacer(minLength: 8)
                if let kcal = facts.target { legend(dashed: false, "Target \(Format.whole(kcal))") }
            }
        }
        .inkCard(padding: 16)
    }

    /// When the phase began, if it's in the chart: "Cut began Monday".
    static func detail(_ facts: CalorieFacts) -> String {
        guard let began = facts.began else { return title(facts.bars.count) }
        let when =
            switch began.when {
            case .today: "today"
            case .yesterday: "yesterday"
            case .weekday: Format.day(began.day, style: .dateTime.weekday(.wide))
            case .date: Format.day(began.day, style: .dateTime.month(.abbreviated).day())
            }
        return "\(began.kind.label) began \(when)"
    }

    var title: String { Self.title(days) }

    static func title(_ days: Int) -> String {
        switch days {
        case 28: "Last 4 weeks"
        case ...45: "Last month"
        case ...100: "Last 2 months"
        case ...200: "Last 6 months"
        default: "Last year"
        }
    }

    func legend(dashed: Bool, _ text: String) -> some View {
        HStack(spacing: 6) {
            Path { path in
                path.move(to: CGPoint(x: 0, y: 1))
                path.addLine(to: CGPoint(x: 14, y: 1))
            }
            .stroke(dashed ? Ink.text3 : Ink.text, style: StrokeStyle(lineWidth: 1.5, dash: dashed ? [3, 2] : []))
            .frame(width: 14, height: 2)
            Text(text).font(.caption.monospacedDigit()).foregroundStyle(Ink.text3)
        }
    }
}
