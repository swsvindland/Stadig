import NutritionEngine
import SwiftUI
import SystemCore

/// The assessment while it runs, then one recommendation with its reasons, then the plan in force:
/// any change the week's check-in found (or what's next, once it's over), the phase and its weeks,
/// today's targets and the trend against them, the year ahead, the next weekly check-in (its
/// history behind it) and Stadig Lift's deload week. Meal prep, supplements and maintenance follow.
struct PlanView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var sizeClass

    var compact: Bool { sizeClass == .compact }

    var body: some View {
        NavigationStack {
            ScrollView {
                if compact {
                    VStack(alignment: .leading, spacing: 12) {
                        PageHeader(eyebrow: eyebrow, title: "Plan") { PlanHeaderButtons() }
                        if let analysis = model.analysis { cards(analysis) }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 24)
                    .readableWidth()
                } else if let analysis = model.analysis {
                    // With room: the phase and its reasons, and beside them what feeds and follows it.
                    VStack(alignment: .leading, spacing: 4) {
                        WideHeader(eyebrow: eyebrow, title: "Plan") { PlanHeaderButtons() }
                        HStack(alignment: .top, spacing: 16) {
                            VStack(alignment: .leading, spacing: 12) { phase(analysis) }
                                .frame(maxWidth: .infinity)
                            VStack(alignment: .leading, spacing: 12) { side(analysis) }
                                .frame(minWidth: 300, idealWidth: 380, maxWidth: 420)
                        }
                        .padding([.horizontal, .bottom], 20)
                    }
                    .padding(.top, 12)
                    .frame(maxWidth: 1180)
                    .frame(maxWidth: .infinity)
                }
            }
            .roomForComposer()
            .background(.pageBackground)
            .navigationTitle("Plan")
            .widePage(!compact)
            .hidesNavigationBar()
            .windowTopRoom()
        }
    }

    /// The phase's dates, or how far the assessment is.
    var eyebrow: String {
        if let phase = model.analysis?.phase {
            return
                "\(Format.day(phase.start, style: .dateTime.month(.abbreviated).day())) – \(Format.day(phase.end, style: .dateTime.month(.abbreviated).day()))"
        }
        if let assessment = model.analysis?.assessment, !assessment.complete {
            return "Assessment · day \(assessment.day) of \(assessment.totalDays)"
        }
        return "Your plan"
    }
}

/// The header's round buttons: the plan's menu, once there's a plan to change, beside Settings. The
/// Mac has both in its menu bar instead (the Plan menu, and Settings at ⌘,).
private struct PlanHeaderButtons: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if !Platform.isMac {
            if model.plan != nil {
                Menu {
                    Button("Replan…", systemImage: "arrow.triangle.2.circlepath", action: replan)
                        .accessibilityIdentifier("plan.replan")
                } label: {
                    CircleIcon(symbol: "ellipsis")
                }
                .circleMenuStyle()
                .accessibilityLabel("Plan options")
                .accessibilityIdentifier("plan.menu")
            }
            CircleIconButton(symbol: "gearshape", label: "Settings", identifier: "plan.settings", action: settings)
        }
    }

    private func replan() { model.showReplan = true }

    private func settings() { model.showSettings = true }
}

extension PlanView {
    /// The phone's one column: the phase, then what feeds and follows it.
    @ViewBuilder
    func cards(_ analysis: MacroAnalysis) -> some View {
        if let plan = model.plan {
            PlanChangeCard(analysis: analysis)
            if let phase = analysis.phase { PhaseCard(phase: phase, today: model.today, next: analysis.nextWeek) }
            TargetsCard(plan: plan, analysis: analysis)
            sources
            YearCard(plan: plan, today: model.today)
            NextCheckInRow(analysis: analysis)
            if let waist = model.leanerFinishWaist { FinishLineRow(waist: waist) }
            if let deload = analysis.deload { DeloadRow(deload: deload) }
            MealPrepCard()
            SupplementsCard()
            MaintenanceCard(estimate: analysis.maintenance)
        } else {
            // The person's own targets through the assessment, which runs under them all the same.
            if analysis.own != nil { TargetsCard(plan: nil, analysis: analysis) }
            if let assessment = analysis.assessment { AssessmentCard(assessment: assessment) }
            MaintenanceCard(estimate: analysis.maintenance)
            if let recommendation = model.recommendation {
                RecommendationCard(plan: recommendation, ready: analysis.assessment?.complete ?? true)
            }
            sources
            // Before the first plan too: a managed one is planned to it.
            if let waist = model.leanerFinishWaist { FinishLineRow(waist: waist) }
            MealPrepCard()
            SupplementsCard()
        }
    }

    /// With room, the phase and its history on the left.
    @ViewBuilder
    func phase(_ analysis: MacroAnalysis) -> some View {
        if let plan = model.plan {
            PlanChangeCard(analysis: analysis)
            if let phase = analysis.phase { PhaseCard(phase: phase, today: model.today, next: analysis.nextWeek) }
            TargetsCard(plan: plan, analysis: analysis)
            sources
            YearCard(plan: plan, today: model.today)
            CheckInHistory(checkIns: model.checkIns)
        } else {
            if analysis.own != nil { TargetsCard(plan: nil, analysis: analysis) }
            if let assessment = analysis.assessment { AssessmentCard(assessment: assessment) }
            if let recommendation = model.recommendation {
                RecommendationCard(plan: recommendation, ready: analysis.assessment?.complete ?? true)
            }
            sources
        }
    }

    /// What the targets, the phase and maintenance rest on.
    private var sources: some View {
        SourcesLink(
            [MacroSources.calories, MacroSources.lossRate, MacroSources.macros, MacroSources.gaining, MacroSources.waist, MacroSources.scale],
            screen: "plan"
        )
        .padding(.horizontal, 4)
    }

    /// And maintenance, meal prep and supplements beside it.
    @ViewBuilder
    func side(_ analysis: MacroAnalysis) -> some View {
        if model.plan != nil { NextCheckInRow(analysis: analysis) }
        if let waist = model.leanerFinishWaist { FinishLineRow(waist: waist) }
        if let deload = analysis.deload { DeloadRow(deload: deload) }
        MaintenanceCard(estimate: analysis.maintenance)
        MealPrepCard()
        SupplementsCard()
    }
}

/// The phase in force as its name, big, which week and its pace; a ruler a week, the one it is
/// filling. In a cut with Leaner among the goals, how far the finish line is under them. From the
/// Sunday next week's check-in is made, the phase Monday starts, when it's another.
struct PhaseCard: View {
    @Environment(AppModel.self) private var model
    let phase: PlannedPhase
    let today: Day
    /// Next week, from the Sunday its check-in is made (`MacroAnalysis.nextWeek`).
    var next: MacroAnalysis.NextWeek?

    var body: some View {
        let week = phase.week(on: today)
        // Today counts: the first day of a phase is a seventh of its first week.
        let into = Double(max(0, phase.start.days(until: today) + 1)) / 7
        VStack(alignment: .leading, spacing: 12) {
            // The phase, its week and its rate on a line, or where they don't fit (the larger text
            // sizes), a line each.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    heading(week: week)
                    Spacer(minLength: 4)
                    rateLine
                }
                VStack(alignment: .leading, spacing: 2) {
                    heading(week: week)
                    rateLine
                }
            }
            VStack(spacing: 5) {
                HStack(spacing: 4) {
                    ForEach(0..<phase.weeks, id: \.self) { index in
                        Ruler(value: min(1, max(0, into - Double(index))), height: 14, divisions: 0)
                    }
                }
                // Over 12 weeks only the first and the current week are labelled.
                let sparse = phase.weeks > 12
                HStack(spacing: 4) {
                    ForEach(0..<phase.weeks, id: \.self) { index in
                        let current = index + 1 == week
                        weekLabel(index, current: current, sparse: sparse)
                            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                            .opacity(!sparse || current || (index == 0 && !(2...3).contains(week)) ? 1 : 0)
                    }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Week \(week) of \(phase.weeks)")
            if let next, let coming = next.phase {
                Text(Self.nextPhase(coming, on: next.day)).font(.subheadline.weight(.semibold)).foregroundStyle(Ink.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("plan.nextPhase")
            }
            if let finish = model.finishLineProgress {
                Text(finish).font(.subheadline).foregroundStyle(Ink.text2).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("plan.finishLineProgress")
            }
        }
        .inkCard()
    }

    /// "Cut from Monday": the phase next week starts, by the weekday its check-in is dated.
    static func nextPhase(_ phase: PlannedPhase, on day: Day) -> String {
        "\(phase.kind.label) from \(Format.day(day, style: .dateTime.weekday(.wide)))"
    }

    /// A week's label under the ruler. "Week 1" is too wide for a column of a long phase: with the
    /// labels beside it hidden it runs on over them (and gives way while the current week is one
    /// it would run into); with them all shown it's "1" where it doesn't fit, not "W…".
    @ViewBuilder
    func weekLabel(_ index: Int, current: Bool, sparse: Bool) -> some View {
        if index != 0 {
            ScaleLabel("\(index + 1)", highlighted: current)
        } else if sparse {
            ScaleLabel("Week 1", highlighted: current).fixedSize()
        } else {
            ViewThatFits(in: .horizontal) {
                ScaleLabel("Week 1", highlighted: current)
                ScaleLabel("1", highlighted: current)
            }
        }
    }

    @ViewBuilder
    func heading(week: Int) -> some View {
        Text(phase.kind.label).numeral(48, weight: .heavy).foregroundStyle(Ink.text)
            .accessibilityIdentifier("plan.currentPhase")
        Text("week \(week) of \(phase.weeks)").font(.title3.weight(.semibold).monospacedDigit()).foregroundStyle(Ink.text2)
            .lineLimit(1).minimumScaleFactor(0.8)
            .accessibilityIdentifier("plan.week")
    }

    /// The pace, as the calories in force deliver it in a cut (`AppModel.phasePace`). A cut's shows
    /// at 0% too: resting burn at or over maintenance holds its calories there, and a cut with no
    /// pace on its card would look like one going to plan.
    @ViewBuilder
    var rateLine: some View {
        let pace = model.phasePace ?? phase.ratePerWeek
        if pace != 0 || phase.kind.energy == .deficit {
            Text(Self.rate(pace)).font(.caption.monospacedDigit()).foregroundStyle(Ink.text3).lineLimit(1)
                .accessibilityIdentifier("plan.pace")
        }
    }

    /// "−0.5% a week", or "0% a week".
    static func rate(_ rate: Double) -> String {
        let sign = rate == 0 ? "" : rate > 0 ? "+" : "−"
        return "\(sign)\(abs(rate * 100).formatted(.number.precision(.fractionLength(0...2))))% a week"
    }
}

/// Today's targets: calories as the hero with Adjust beside them, the macros in their colours, then
/// the trend against the phase in a line, with the plan's reasons behind Why?. With the person's own
/// targets on, they say so, what the plan would set, and the way back to it.
struct TargetsCard: View {
    @Environment(AppModel.self) private var model
    /// The plan, for its reasons; nil in the assessment, when the person's own targets are on.
    let plan: PhasePlan?
    let analysis: MacroAnalysis
    @State private var showsWhy = false
    @State private var adjusting = false

    var body: some View {
        let targets = analysis.targets
        VStack(alignment: .leading, spacing: 14) {
            // Adjust beside the calories, or under them where the two don't fit on a line.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    calories(targets)
                    Spacer(minLength: 4)
                    adjust
                }
                VStack(alignment: .leading, spacing: 8) {
                    calories(targets)
                    adjust
                }
            }
            HStack(alignment: .top, spacing: 14) {
                macro(.protein, targets.protein)
                if model.settings.showAllMacros {
                    macro(.carbs, targets.carbs)
                    macro(.fat, targets.fat)
                } else {
                    Spacer().frame(maxWidth: .infinity)
                    Spacer().frame(maxWidth: .infinity)
                }
            }
            if let next = analysis.nextWeek, let words = Self.nextWeek(next, allMacros: model.settings.showAllMacros) {
                nextWeekLine(words)
            }
            if let own = analysis.own { ownLine(own) }
            if targets.mode != .phase, targets.mode != .own {
                Text(targets.note).font(.caption).foregroundStyle(Ink.text2).fixedSize(horizontal: false, vertical: true)
            }
            Rectangle().fill(Ink.hairline).frame(height: 1)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                trend.font(.subheadline).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                if plan != nil {
                    Button {
                        withAnimation(.snappy) { showsWhy.toggle() }
                    } label: {
                        Text("Why?").frame(minHeight: 44).contentShape(.rect)
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Ink.words(.accentColor))
                    .buttonStyle(.plain)
                    .padding(.vertical, -12)
                    .accessibilityIdentifier("plan.why")
                }
            }
            if showsWhy, let plan {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(plan.reasons.enumerated()), id: \.offset) { _, reason in
                        Label(reason, systemImage: "circle.fill").labelStyle(BulletLabelStyle()).font(.subheadline).foregroundStyle(Ink.text)
                    }
                    if let confidence = plan.confidence {
                        Label(confidence, systemImage: "info.circle").font(.footnote).foregroundStyle(Ink.text2)
                    }
                }
                .transition(.opacity)
            }
        }
        .inkCard()
        .sheet(isPresented: $adjusting) { PlanTargetsSheet() }
        .debugSheet("targets") { adjusting = true }
    }

    @ViewBuilder
    func calories(_ targets: DailyTargets) -> some View {
        if let kcal = targets.kcal {
            Measure(value: Format.whole(kcal), unit: "kcal a day", size: 48, weight: .heavy)
                .foregroundStyle(Ink.text)
                .accessibilityIdentifier("plan.kcal")
        }
    }

    var adjust: some View {
        Button {
            adjusting = true
        } label: {
            // A fingertip's height inside the button, where it's hit, not round it.
            Text("Adjust").frame(minHeight: 44).contentShape(.rect)
        }
        .font(.subheadline)
        .foregroundStyle(Ink.text2)
        .buttonStyle(.plain)
        .padding(.vertical, -12)
        .accessibilityLabel("Adjust targets")
        .accessibilityIdentifier("plan.adjust")
    }

    func macro(_ macro: Macro, _ grams: Double?) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Measure(value: grams.map(Format.whole) ?? "–", unit: "g", size: 30).foregroundStyle(Ink.text)
            Text(macro.label).font(.caption).foregroundStyle(Ink.words(macro.color))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    /// Next week's numbers under today's, which hold until then: "From Monday" in grey, then the
    /// numbers, tabular as the ones above.
    func nextWeekLine(_ words: NextWeekWords) -> some View {
        Text("\(Text(words.from).foregroundStyle(Ink.text2)) · \(words.numbers)")
            .font(.subheadline.weight(.semibold).monospacedDigit())
            .foregroundStyle(Ink.text)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel(words.spoken)
            .accessibilityIdentifier("plan.nextWeek")
    }

    /// Next week's line in words: "From Monday", "2,300 kcal · 180 P · 230 C · 60 F", and the two as
    /// VoiceOver says them, where "180 P" doesn't read aloud as it means.
    struct NextWeekWords: Equatable {
        let from: String
        let numbers: String
        let spoken: String
    }

    /// The words for next week's targets, from the Sunday its check-in is made: its weekday (so a
    /// check-in made late reads right), calories and protein, and carbs and fat where the macros above
    /// show them. Nil without a number to show (a trip from Monday, say).
    static func nextWeek(_ next: MacroAnalysis.NextWeek, allMacros: Bool) -> NextWeekWords? {
        let targets = next.targets
        var macros: [(grams: Double?, letter: String, name: String)] = [(targets.protein, "P", "protein")]
        if allMacros { macros += [(targets.carbs, "C", "carbs"), (targets.fat, "F", "fat")] }
        var shown = targets.kcal.map { [Format.kcal($0)] } ?? []
        var spoken = shown
        for macro in macros {
            guard let grams = macro.grams else { continue }
            shown.append("\(Format.whole(grams)) \(macro.letter)")
            spoken.append("\(Format.grams(grams)) \(macro.name)")
        }
        guard !shown.isEmpty else { return nil }
        let from = "From \(Format.day(next.day, style: .dateTime.weekday(.wide)))"
        return NextWeekWords(from: from, numbers: shown.joined(separator: " · "), spoken: "\(from): \(spoken.joined(separator: ", "))")
    }

    /// "Your own · Since Nov 13. The plan would set 2,150 kcal and 165 g protein.", and the way back.
    func ownLine(_ own: OwnTargets.InForce) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Pill(text: "Your own", color: .accentColor)
                Text(ownWords(own)).font(.caption).foregroundStyle(Ink.text2).fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("plan.ownTargets")
            Button {
                model.useThePlansTargets()
            } label: {
                Text(analysis.planSource == .plan ? "Use the plan's targets" : "Back to eating as usual")
                    .frame(minHeight: 44).contentShape(.rect)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Ink.words(.accentColor))
            .buttonStyle(.plain)
            .padding(.vertical, -8)
            .accessibilityIdentifier("plan.usePlans")
        }
    }

    func ownWords(_ own: OwnTargets.InForce) -> String {
        let since = own.since == model.today ? "From today." : "Since \(Format.day(own.since, style: .dateTime.month(.abbreviated).day()))."
        let plan = analysis.planNumbers
        switch analysis.planSource {
        case .plan:
            return "\(since) The plan would set \(Format.kcal(plan.kcal)) and \(Format.grams(plan.protein)) protein."
        case .maintenance, .startingPoint:
            return "\(since) The assessment sets no calories; your maintenance is about \(Format.kcal(analysis.maintenance.kcal)) so far."
        }
    }

    /// "Trend −1.09 kg a week. On pace." Under the person's own targets, against what they aim for.
    var trend: Text {
        let unit = model.units.weight
        guard let change = analysis.weeklyChange else {
            return Text("Trend: weigh in each morning and it shows here.").foregroundStyle(Ink.text2)
        }
        let words = Format.weeklyChange(change, unit: unit)
        let said = Text("\(Text("Trend").foregroundStyle(Ink.text2)) \(words).").foregroundStyle(Ink.text)
        if let aim = analysis.ownAim {
            guard let verdict = analysis.pace else {
                // Maintenance is still the formula's guess: what the calories aim for from it, no verdict.
                let aims = aim == 0 ? "Yours aim to hold steady." : "Yours aim for \(Format.weeklyChange(aim, unit: unit))."
                return Text("\(said) \(Text(aims).foregroundStyle(Ink.text2))")
            }
            return Text("\(said) \(Text(verdict.ownLabel).foregroundStyle(Ink.words(verdict.color)))")
        }
        guard let verdict = analysis.pace else { return said }
        return Text("\(said) \(Text(verdict.label).foregroundStyle(Ink.words(verdict.color)))")
    }
}

extension PhasePace.Verdict {
    var color: Color {
        switch self {
        case .onPace: Ink.good
        case .faster, .slower: Ink.ok
        case .offCourse: Ink.bad
        }
    }
}

/// The year as its phases on one line, each as long as it runs: the one now in the accent, the
/// rest on the track, with when each starts. The plan's long view under it.
struct YearCard: View {
    let plan: PhasePlan
    let today: Day

    var body: some View {
        let phases = plan.phases.filter { $0.end >= today }
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Your year").eyebrow()
                Spacer(minLength: 8)
                if let last = phases.last, phases.count > 1 {
                    Text("To \(Format.day(last.end, style: .dateTime.month(.wide)))").font(.caption).foregroundStyle(Ink.text3)
                }
            }
            WeightedRow(spacing: 4) {
                ForEach(phases) { phase in
                    let now = phase.range.contains(today)
                    VStack(alignment: .leading, spacing: 8) {
                        Capsule().fill(now ? Color.accentColor : Ink.track).frame(height: 6)
                        VStack(alignment: .leading, spacing: 1) {
                            // Two lines, so a short phase's "Lean bulk" isn't cut to "Lean…".
                            Text(phase.kind.label).font(.subheadline.weight(.semibold)).foregroundStyle(now ? Ink.words(.accentColor) : Ink.text)
                                .lineLimit(2).minimumScaleFactor(0.7)
                            // A short phase in force says "Now" where "Now · 5 weeks" doesn't fit, not
                            // "Now · 5 w…": its weeks are on the phase card.
                            ViewThatFits(in: .horizontal) {
                                Text(when(phase, now: now)).lineLimit(1).minimumScaleFactor(0.8)
                                if now { Text("Now").lineLimit(1) }
                            }
                            .font(.caption).foregroundStyle(Ink.text3)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    // As long as it runs, but a short phase keeps room for its name.
                    .layoutWeight(Double(max(5, phase.weeks)))
                }
            }
            .accessibilityElement(children: .combine)
            Text(plan.arc).font(.caption).foregroundStyle(Ink.text3).fixedSize(horizontal: false, vertical: true)
        }
        .inkCard()
        .accessibilityIdentifier("plan.year")
    }

    /// "Now · 4 weeks", "Dec 7", or the month for one further off.
    func when(_ phase: PlannedPhase, now: Bool) -> String {
        if now { return "Now · \(phase.weeks) weeks" }
        if today.days(until: phase.start) <= 45 { return Format.day(phase.start, style: .dateTime.month(.abbreviated).day()) }
        return Format.day(phase.start, style: .dateTime.month(.wide))
    }
}

/// The next weekly check-in, and every one so far behind it.
struct NextCheckInRow: View {
    @Environment(AppModel.self) private var model
    let analysis: MacroAnalysis

    var body: some View {
        NavigationLink {
            CheckInsScreen()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "calendar").font(.title3.weight(.light)).foregroundStyle(Ink.text2).frame(width: 24)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Check-in \(Self.day(model.nextCheckIn, today: model.today))").font(.subheadline.weight(.semibold))
                        .foregroundStyle(Ink.text)
                    // Under the person's own targets the check-in learns and leaves them be.
                    Text(analysis.own == nil ? "Targets adjust to your trend" : "Learns your maintenance; keeps your targets")
                        .font(.caption).foregroundStyle(Ink.text3)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Ink.text3)
            }
            .frame(minHeight: 36)
            .padding(.vertical, 12)
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.cardBackground, in: .rect(cornerRadius: 18, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("plan.checkIn")
    }

    /// "today" while one's due, else its weekday, "Sunday", the one a week on included (as it is once
    /// this Sunday's is made); the date when it's further, after a check-in made late.
    static func day(_ next: Day, today: Day) -> String {
        switch today.days(until: next) {
        case ...0: "today"
        case 1...7: Format.day(next, style: .dateTime.weekday(.wide))
        default: Format.day(next)
        }
    }
}

/// Each week's check-in with its reason, and the maintenance they're built on.
struct CheckInsScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        // The Mac reports no size class: it always has room.
        let wide = sizeClass != .compact
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if !wide { DetailHeader(eyebrow: "Plan", title: "Check-ins") }
                if let analysis = model.analysis { MaintenanceCard(estimate: analysis.maintenance) }
                CheckInHistory(checkIns: model.checkIns)
            }
            .padding(.horizontal, 16)
            .padding(.top, wide ? 16 : 0)
            .padding(.bottom, 24)
            .readableWidth()
        }
        .background(.pageBackground)
        .detailPage(title: "Check-ins", wide: wide)
        .pushedPage()
    }
}

struct AssessmentCard: View {
    @Environment(AppModel.self) private var model
    let assessment: AssessmentProgress
    @State private var settingTargets = false

    var body: some View {
        let own = model.analysis?.own != nil
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Assessment").font(.callout.weight(.semibold))
                Spacer()
                Text("Day \(assessment.day) of \(assessment.totalDays)").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                    .accessibilityIdentifier("plan.assessmentDay")
            }
            // "Day 9 of 21" above says how far along.
            Ruler(value: assessment.progress, height: 12, divisions: 3).accessibilityHidden(true)
            Text(
                own
                    ? "Eat to your own targets, log it, and weigh in each morning. Your maintenance is learned all the same."
                    : "Eat as you normally do, log it, and weigh in each morning. Nothing changes until the data says what your maintenance is."
            )
            .font(.subheadline)
            .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(assessment.learned.enumerated()), id: \.offset) { _, line in
                    Label(line, systemImage: "circle.fill").labelStyle(BulletLabelStyle()).font(.subheadline)
                }
            }
            // A coach's or a dietitian's numbers instead, while it learns.
            if !own {
                Button {
                    settingTargets = true
                } label: {
                    Text("Set my own targets").frame(minHeight: 44).contentShape(.rect)
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Ink.words(.accentColor))
                .buttonStyle(.plain)
                .padding(.vertical, -8)
                .accessibilityIdentifier("plan.setOwnTargets")
                .debugSheet("targets") { settingTargets = true }
            }
        }
        .card()
        .sheet(isPresented: $settingTargets) { PlanTargetsSheet() }
    }
}

/// Maintenance with its honest range: wide early, narrowing as days are logged.
struct MaintenanceCard: View {
    let estimate: MaintenanceEstimate

    private var title: some View { Text("Maintenance").font(.callout.weight(.semibold)).foregroundStyle(Ink.text) }

    private var pill: some View {
        Pill(text: estimate.label, color: estimate.spread >= 350 ? Ink.ok : estimate.spread >= 200 ? Ink.text2 : Ink.good)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // The pill under the title where the two don't fit on a line.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    title
                    Spacer()
                    pill
                }
                VStack(alignment: .leading, spacing: 6) {
                    title
                    pill
                }
            }
            Measure(value: Format.whole(estimate.kcal), unit: "kcal a day", size: 30).foregroundStyle(Ink.text)
            RangeBar(low: estimate.low, high: estimate.high, value: estimate.kcal, formula: estimate.formula)
            Text(basisText).font(.caption).foregroundStyle(Ink.text3).fixedSize(horizontal: false, vertical: true)
        }
        .card()
        .accessibilityElement(children: .combine)
    }

    var basisText: String {
        switch estimate.basis {
        case .formula: "From height, weight, age and activity so far. Your own logs and weigh-ins take over from week two."
        case .blended:
            "Your logs and weigh-ins, blended with the formula while data builds. Likely between \(Format.whole(estimate.low)) and \(Format.whole(estimate.high)). Week one is left out: it's mostly water."
        case .data:
            "From \(estimate.days) complete days against your weight trend. Likely between \(Format.whole(estimate.low)) and \(Format.whole(estimate.high))."
        }
    }
}

/// The likely range on a ruler: the range filled on the ticked track, the estimate a mark across
/// it, and the formula's guess a quieter one, with the range's ends under it.
struct RangeBar: View {
    let low: Double
    let high: Double
    let value: Double
    let formula: Double

    var body: some View {
        let lo = min(low, formula) - 150
        let hi = max(high, formula) + 150
        let x = { (v: Double) -> Double in min(1, max(0, (v - lo) / max(1, hi - lo))) }
        VStack(alignment: .leading, spacing: 6) {
            GeometryReader { proxy in
                let w = proxy.size.width
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Ink.track)
                    RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Color.accentColor)
                        .frame(width: max(8, w * (x(high) - x(low))))
                        .offset(x: w * x(low))
                    // Ticked every tenth, as the ruler is.
                    Path { path in
                        for index in 1..<10 {
                            let tick = (w * Double(index) / 10).rounded()
                            path.addRect(CGRect(x: tick - 0.75, y: 0, width: 1.5, height: 14))
                        }
                    }
                    .fill(Ink.tick)
                    Rectangle().fill(Ink.text3).frame(width: 2, height: 14).offset(x: w * x(formula) - 1)
                    Rectangle().fill(Ink.text).frame(width: 2, height: 20).offset(x: w * x(value) - 1)
                }
            }
            .frame(height: 14)
            HStack {
                ScaleLabel(Format.whole(low))
                Spacer()
                ScaleLabel("Likely range")
                Spacer()
                ScaleLabel(Format.whole(high))
            }
        }
        .accessibilityHidden(true)
    }
}

/// One recommendation, its reasons and how sure it is.
struct RecommendationCard: View {
    @Environment(AppModel.self) private var model
    let plan: PhasePlan
    let ready: Bool
    /// Over a finished plan, "Plan finished" rather than "Recommended".
    var eyebrow: String?
    @State private var choosing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(eyebrow ?? (ready ? "Recommended" : "Early look")).eyebrow(Color.accentColor)
            Text(plan.headline).font(.title3.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
            PhaseChips(phases: plan.phases)
            Text(plan.arc).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            WhyDisclosure(reasons: plan.reasons, confidence: plan.confidence)
            if ready {
                if model.analysis?.own != nil { OwnTargetsGiveWay() }
                Button {
                    model.start(plan)
                } label: {
                    Text("Start \(plan.phases.first?.kind.label.lowercased() ?? "plan")").font(.headline).frame(maxWidth: .infinity)
                }
                .primaryAction().controlSize(.large)
                .accessibilityIdentifier("plan.start")
                Button("Choose a different phase") { choosing = true }
                    .accessibilityIdentifier("plan.choosePhase")
                    .frame(maxWidth: .infinity)
                    .font(.subheadline)
            } else {
                Text("This firms up as the assessment finishes. Keep eating as usual until then.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .card()
        .sheet(isPresented: $choosing) {
            PhaseChooser(recommended: plan).macSheetSize(width: 460, height: 560)
        }
        .debugSheet("phase") { choosing = ready }
    }
}

/// The phases in order, as compact chips.
struct PhaseChips: View {
    let phases: [PlannedPhase]

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                ForEach(Array(phases.enumerated()), id: \.element.id) { i, phase in
                    if i > 0 { Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary) }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(phase.kind.label).font(.caption.weight(.semibold))
                        Text("\(phase.weeks) wk\(phase.ratePerWeek != 0 ? " · \(rate(phase))" : "")").font(.caption2).foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(phase.kind.color.opacity(0.15), in: .rect(cornerRadius: 10))
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    func rate(_ phase: PlannedPhase) -> String {
        "\(phase.ratePerWeek > 0 ? "+" : "−")\(abs(phase.ratePerWeek * 100).formatted(.number.precision(.fractionLength(0...2))))%/wk"
    }
}

extension PhaseKind {
    var color: Color {
        switch energy {
        case .deficit: Ink.ok
        case .maintenance: Ink.good
        case .surplus: Ink.carbs
        }
    }

    var explanation: String {
        switch self {
        case .cut: "Lose fat steadily over a few months."
        case .miniCut: "A short, hard cut of 2 to 6 weeks: for a trip, or to finish a long run."
        case .maintenance: "Hold weight; train and recover well."
        case .dietBreak: "Calories back to maintenance for a week or two inside a cut."
        case .reverseDiet: "Raise calories gradually after a long diet while weight stays steady."
        case .recomp: "Around maintenance with high protein: lose fat and build muscle slowly."
        case .leanBulk: "A slow surplus to build muscle with little fat."
        }
    }
}

/// The person's own choice over the recommendation: a plan they run, made for their goals
/// (`AppModel.choose`). Mini-cut asks how long first (`MiniCutLength`).
struct PhaseChooser: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let recommended: PhasePlan
    @State private var choosingLength = false
    #if DEBUG
    /// Once a launch: opened again, the chooser isn't pushed on to the mini-cut's length again.
    private static var openedOnLaunch = false
    #endif

    var body: some View {
        NavigationStack {
            List {
                FormHeading(
                    eyebrow: "Plan", title: "Choose a phase",
                    detail: model.analysis?.own == nil
                        ? "Your own choice over the recommendation. Targets still adapt each week from your logs and weigh-ins."
                        : "Your own choice over the recommendation. Its targets take over from yours, and adapt each week from your logs and weigh-ins."
                )
                Section {
                    ForEach(PhaseKind.allCases.filter { $0 != .dietBreak }) { kind in
                        Button {
                            start(kind)
                        } label: {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 8) {
                                        Text(kind.label).font(.callout.weight(.semibold)).foregroundStyle(Ink.text)
                                        if recommended.phases.first?.kind == kind { Pill(text: "Recommended", color: .accentColor) }
                                    }
                                    Text(kind.explanation).font(.caption).foregroundStyle(Ink.text3).fixedSize(horizontal: false, vertical: true)
                                }
                                Spacer(minLength: 4)
                                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Ink.text3)
                            }
                            .padding(.vertical, 4)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .hoverHighlight()
                        .accessibilityIdentifier("phaseChooser.\(kind.rawValue)")
                    }
                } footer: {
                    SourcesLink([MacroSources.lossRate, MacroSources.gaining, MacroSources.waist], screen: "phaseChooser")
                }
                .inkRows()
            }
            .inkForm()
            .inkSheet {
                SheetBar(label: "Cancel", identifier: "phaseChooser.cancel") { dismiss() }
            }
            .navigationDestination(isPresented: $choosingLength) {
                MiniCutLength(choices: MiniCutChoice.all(today: model.today, trip: model.miniCutTrip), recommended: recommended) {
                    dismiss()
                }
            }
            .task {
                #if DEBUG
                // -miniCutLength, with -sheet phase: on to the mini-cut's length, as a tap on Mini-cut goes.
                guard !Self.openedOnLaunch, LaunchOptions.current.has("-miniCutLength") else { return }
                Self.openedOnLaunch = true
                choosingLength = true
                #endif
            }
        }
    }

    private func start(_ kind: PhaseKind) {
        guard kind != .miniCut else {
            choosingLength = true
            return
        }
        model.choose(kind, over: recommended)
        dismiss()
    }
}

/// What's to decide about the plan, at the top of Plan: goals that have changed since it was made,
/// what its decision week decided, and the change the week's check-in found, or once the plan is
/// over, what comes next.
struct PlanChangeCard: View {
    @Environment(AppModel.self) private var model
    let analysis: MacroAnalysis

    var body: some View {
        if let change = model.planGoalsChange { GoalsChangedCard(change: change) }
        if let decision = model.planDecision { DecisionCard(decision: decision) }
        if let change = analysis.planCheck {
            ReviewCard(plan: change)
        } else if let next = model.nextPlan {
            RecommendationCard(plan: next, ready: true, eyebrow: "Plan finished")
        }
    }
}

/// The goals the plan was made for, now they're no longer the person's ("Planned for Leaner; your
/// goals are now Stronger."), with Replan for the goals as they stand. Today's Up next has the same
/// row, under the same title.
struct GoalsChangedCard: View {
    @Environment(AppModel.self) private var model
    let change: GoalsChange

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Goals changed").eyebrow(Color.accentColor).accessibilityAddTraits(.isHeader)
                Text(change.text).font(.subheadline).foregroundStyle(Ink.text).fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("plan.goalsChanged")
            Button("Replan", action: replan)
                .primaryAction()
                .accessibilityHint("Plans again for your goals now")
                .accessibilityIdentifier("plan.goalsReplan")
        }
        .inkCard()
    }

    private func replan() { model.showReplan = true }
}

/// A rule the week's check-in found holding: the suggested change and why, to use or to leave.
/// It's asked once a week, so keeping the plan puts it away until the next check-in.
struct ReviewCard: View {
    @Environment(AppModel.self) private var model
    let plan: PhasePlan

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Plan check").eyebrow(Color.accentColor)
            Text(plan.headline).font(.subheadline).fixedSize(horizontal: false, vertical: true)
            PhaseChips(phases: plan.phases.filter { $0.end >= model.today })
            WhyDisclosure(reasons: plan.reasons, confidence: plan.confidence)
            if model.analysis?.own != nil { OwnTargetsGiveWay() }
            // Side by side, or where they don't fit (the larger text sizes), one over the other.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    use
                    keep
                }
                VStack(alignment: .leading, spacing: 8) {
                    use
                    keep
                }
            }
        }
        .card()
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(Color.accentColor.opacity(0.4), lineWidth: 1))
    }

    var use: some View {
        Button("Use the updated plan") { model.start(plan, fromPlanCheck: true) }.primaryAction().accessibilityIdentifier("plan.useUpdated")
    }

    var keep: some View {
        Button("Keep my plan") { model.keepPlan() }
            .secondaryAction()
            .accessibilityHint("Asked again at next week's check-in")
            .accessibilityIdentifier("plan.keepPlan")
    }
}

/// Each week's small adjustment, with its reason and how the week felt: rows of a card, the newest
/// first. While a cut asks, the latest check-in's questions can be answered or changed here until
/// the next is due (`answerableCheckIn`); older answers are listed as they were given.
struct CheckInHistory: View {
    @Environment(AppModel.self) private var model
    let checkIns: [CheckIn]

    var body: some View {
        let answerable = model.answerableCheckIn?.id
        RowCard(title: "Weekly check-ins", detail: checkIns.count > 8 ? "The last 8" : nil) {
            ForEach(checkIns.suffix(8).reversed()) { c in
                VStack(alignment: .leading, spacing: 8) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(Format.day(c.day)).font(.subheadline.weight(.semibold)).foregroundStyle(Ink.text)
                            if c.isOwn { Pill(text: "Yours") }
                            Spacer(minLength: 8)
                            Measure(value: Format.whole(c.kcal), unit: "kcal", size: 17, weight: .heavy).foregroundStyle(Ink.text)
                        }
                        Text(c.reason).font(.caption).foregroundStyle(Ink.text3).fixedSize(horizontal: false, vertical: true)
                        if c.id != answerable, let said = WeekQuestion.said(c.answers) {
                            Text(said).font(.caption).foregroundStyle(Ink.text2).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    if c.id == answerable { WeekQuestions() }
                }
            }
        }
    }
}

/// Said before starting or changing the plan while the person's own targets are on: the plan's
/// take over from today.
struct OwnTargetsGiveWay: View {
    var body: some View {
        Label("Starting it uses the plan's targets in place of your own.", systemImage: "slider.horizontal.3")
            .font(.footnote)
            .foregroundStyle(Ink.text2)
            .fixedSize(horizontal: false, vertical: true)
    }
}
