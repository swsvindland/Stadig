import ExerciseLibrary
import LiftEngine
import SwiftUI
import SystemCore

/// After a session: its minutes, sets and load in large numbers against the plan and the last time,
/// what moved, what it taught the app, and Done with what's next. Every set is a row away.
struct SessionSummaryView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var sizeClass
    let record: SessionRecord

    var body: some View {
        let moved = self.moved
        let learned = self.learned
        let tally = self.tally
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("\(record.title) · done · \(Format.day(record.day, style: .dateTime.weekday(.abbreviated).day().month(.abbreviated)))")
                            .eyebrow(.accentColor)
                        PageTitle("What this session taught us")
                    }
                    .padding(.horizontal, 4)
                    .padding(.top, 10)
                    numbers(tally)
                        .padding(.horizontal, 4)
                        .padding(.top, 10)
                        .padding(.bottom, 4)
                    if !moved.isEmpty || strengthMove != nil {
                        whatMoved(moved)
                    }
                    if !learned.isEmpty {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(Array(learned.enumerated()), id: \.offset) { index, line in
                                if index > 0 { Rectangle().fill(Ink.hairline).frame(height: 1) }
                                HStack(spacing: 12) {
                                    Circle().fill(line.tone.color).frame(width: 8, height: 8)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(line.title).font(.callout.weight(.semibold)).foregroundStyle(Ink.text)
                                        Text(line.detail).font(.caption).foregroundStyle(Ink.text3)
                                    }
                                    .fixedSize(horizontal: false, vertical: true)
                                }
                                .padding(.vertical, 8)
                                .frame(minHeight: 52, alignment: .leading)
                                .accessibilityElement(children: .combine)
                            }
                        }
                        .tightCard()
                        .accessibilityIdentifier("summary.lessons")
                    }
                    sets
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
                .readableWidth()
            }
            .background(.pageBackground)
            .safeAreaInset(edge: .bottom) {
                if !sizeClass.isWide {
                    VStack(spacing: 10) {
                        Button {
                            dismiss()
                        } label: {
                            Text("Done").frame(maxWidth: .infinity)
                        }
                        .primaryAction()
                        .controlSize(.large)
                        .accessibilityIdentifier("summary.done")
                        if let next = nextLine {
                            Text(next).font(.caption).foregroundStyle(Ink.text3)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 4)
                    .readableWidth()
                    .background(alignment: .top) {
                        // What scrolls under the foot fades out above Done, as under the design's
                        // tab bar, rather than being cut off at its edge.
                        VStack(spacing: 0) {
                            LinearGradient(colors: [Ink.ground.opacity(0), Ink.ground], startPoint: .top, endPoint: .bottom).frame(height: 28)
                            Ink.ground
                        }
                        .padding(.top, -28)
                        .ignoresSafeArea(edges: .bottom)
                        .allowsHitTesting(false)
                    }
                }
            }
            .navigationTitle(record.title)
            .inlineTitle()
            #if os(iOS)
            .toolbarVisibility(sizeClass.isWide ? .automatic : .hidden, for: .navigationBar)
            #endif
            .toolbar {
                if sizeClass.isWide {
                    ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.accessibilityIdentifier("summary.done") }
                }
            }
        }
        .sheetFrame()
    }

    // MARK: The numbers

    private var tally: SessionTally {
        let baseline = model.finishedBaseline?.sessionID == record.id ? model.finishedBaseline : nil
        return SessionTally(record, plannedMinutes: baseline?.plannedMinutes, plannedSets: baseline?.plannedSets, earlier: model.sessions)
    }

    /// Minutes, sets and what was lifted, each with a line on how it went against the plan or the last time.
    private func numbers(_ tally: SessionTally) -> some View {
        HStack(alignment: .top, spacing: 12) {
            stat("\(tally.minutes)", unit: "min", caption: minutesLine(tally))
            stat("\(tally.sets)", unit: nil, caption: setsLine(tally))
            if let lifted = lifted(tally.liftedKg) {
                stat(lifted.value, unit: lifted.unit, caption: liftedLine(tally))
            } else if let rate = model.analysis?.discipline.rate {
                stat(Format.percent(rate), unit: nil, caption: "on plan")
            }
        }
    }

    private func minutesLine(_ tally: SessionTally) -> String {
        guard let under = tally.underPlan else { return tally.minutes == 1 ? "minute" : "minutes" }
        if under == 0 { return "on plan" }
        return under > 0 ? "\(under) under plan" : "\(-under) over plan"
    }

    private func setsLine(_ tally: SessionTally) -> String {
        guard let planned = tally.plannedSets, planned > 0 else { return tally.sets == 1 ? "set" : "sets" }
        return tally.sets >= planned ? "sets · all \(planned) done" : "sets · \(tally.sets) of \(planned)"
    }

    private func liftedLine(_ tally: SessionTally) -> String {
        guard let percent = SummaryFacts.liftedChangePercent(tally.liftedChange) else { return "lifted" }
        return percent == 0 ? "lifted · same as last time" : "lifted · \(percent > 0 ? "+" : "−")\(abs(percent))%"
    }

    private func stat(_ value: String, unit: String?, caption: String) -> some View {
        // Close under the numeral: its line is taller than the design's, which sets it at .95.
        VStack(alignment: .leading, spacing: 1) {
            Measure(value: value, unit: unit, size: 44, weight: .heavy)
            Text(caption).font(.caption).foregroundStyle(Ink.text3).lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    /// What was lifted: "6.9 t", or pounds in thousands.
    private func lifted(_ kg: Double) -> (value: String, unit: String)? {
        guard let lifted = SummaryFacts.lifted(kg, unit: model.gym.unit) else { return nil }
        return (Format.number(lifted.amount, digits: lifted.digits), lifted.unit.rawValue)
    }

    /// "Next: Lower B on Friday".
    private var nextLine: String? {
        guard let next = model.analysis?.next else { return nil }
        let when = next.nextDay.map { " on \(Format.day($0, style: .dateTime.weekday(.wide)))" } ?? ""
        return "Next: \(next.day.name)\(when)"
    }

    // MARK: What moved

    private func whatMoved(_ moved: [SummaryFacts.Best]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("What moved").eyebrow()
            ForEach(Array(moved.enumerated()), id: \.offset) { index, best in
                if index > 0 { Rectangle().fill(Ink.hairline).frame(height: 1) }
                movedRow(
                    title: best.name, caption: caption(of: best), before: Format.number(best.before), after: Format.number(best.after),
                    unit: model.gym.unit.symbol)
            }
            if let strength = strengthMove {
                if !moved.isEmpty { Rectangle().fill(Ink.hairline).frame(height: 1) }
                movedRow(
                    title: "Strength", caption: caption(of: strength), before: "\(strength.before)", after: "\(strength.after)", unit: nil)
                VStack(spacing: 6) {
                    GainRuler(from: strength.fromFraction, to: strength.toFraction)
                    HStack {
                        Text("\(strength.lowerName) \(strength.lowerScore)")
                        Spacer()
                        Text("+\(strength.after - strength.before) today").foregroundStyle(Ink.words(Ink.good))
                        Spacer()
                        Text("\(strength.upperName) \(strength.upperScore)")
                    }
                    .font(.system(size: 10, weight: .semibold)).textCase(.uppercase).tracking(0.6).foregroundStyle(Ink.text3)
                    .accessibilityHidden(true)
                }
            }
            SourcesLink([SystemSources.strength], screen: "summary")
        }
        .inkCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("summary.moved")
    }

    /// The name with before and after on its baseline, and what's behind it under both, so a lift's
    /// three-figure estimates don't squeeze the line onto two.
    private func movedRow(title: String, caption: String, before: String, after: String, unit: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.callout.weight(.semibold)).foregroundStyle(Ink.text)
                Spacer(minLength: 8)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("\(before) →").font(.title3.weight(.bold).monospacedDigit()).foregroundStyle(Ink.text3)
                    Measure(value: after, unit: unit, size: 30, weight: .bold)
                }
                .fixedSize()
            }
            Text(caption).font(.caption).foregroundStyle(Ink.text3)
        }
        .accessibilityElement(children: .combine)
    }

    /// Strength before the session and now, when it moved: its level, the one after, and where both
    /// sit between them.
    private var strengthMove: SummaryFacts.StrengthMove? {
        guard let baseline = model.finishedBaseline, baseline.sessionID == record.id else { return nil }
        return SummaryFacts.strengthMove(before: baseline.strength, now: model.analysis?.strength.overall)
    }

    private func caption(of strength: SummaryFacts.StrengthMove) -> String {
        "\(strength.level) · \(strength.points) \(strength.points == 1 ? "point" : "points") to \(strength.nextLevel)"
    }

    /// "Est. 1RM · 70 × 9 best set".
    private func caption(of best: SummaryFacts.Best) -> String {
        guard let reps = best.bestReps else { return "Est. 1RM" }
        return "Est. 1RM · \(Format.short(reps: reps, amount: best.bestShortAmount).replacingOccurrences(of: "×", with: " × ")) best set"
    }

    /// Every set, a row away: the summary keeps to what it taught.
    @ViewBuilder
    private var sets: some View {
        if !record.exercises.isEmpty || !(record.heat ?? []).isEmpty || !record.tests.isEmpty {
            NavigationLink {
                SessionSetsList(record: record, header: false, heading: (eyebrow: record.title, title: "Every set"))
                    .formPage("Every set")
                    #if os(iOS)
                .toolbarVisibility(.visible, for: .navigationBar)
                    #endif
            } label: {
                LinkRowLabel(
                    title: "Every set",
                    caption:
                        "\(record.workSetCount) work \(record.workSetCount == 1 ? "set" : "sets") across \(record.exercises.count) \(record.exercises.count == 1 ? "exercise" : "exercises")"
                )
                .padding(.vertical, 8)
                .frame(minHeight: 52)
            }
            .buttonStyle(.plain)
            .tightCard()
            .accessibilityIdentifier("summary.sets")
        }
    }

    /// New best estimates this session, with the set that made each.
    private var moved: [SummaryFacts.Best] {
        guard let analysis = model.analysis else { return [] }
        return SummaryFacts.moved(record, analysis: analysis, catalog: model.catalog, unit: model.gym.unit)
    }

    /// What the session taught, worked out as it ended (`SummaryBaseline.lessons`): next time's
    /// loads, the rests and the ratings. Without that (never, as summaries are shown), what the record
    /// alone says: the ratings, misses and weights found.
    private var learned: [SessionLesson] {
        if let baseline = model.finishedBaseline, baseline.sessionID == record.id { return baseline.lessons }
        return SessionLessons.lessons(record: record, plan: nil, next: [:], rest: nil, catalog: model.catalog, unit: model.gym.unit)
    }
}

extension SessionLesson.Tone {
    /// The dot: green for a load going up or a weight found, amber held, red a miss, the accent rest.
    var color: Color {
        switch self {
        case .good: Ink.good
        case .ok: Ink.ok
        case .bad: Ink.bad
        case .accent: .accentColor
        }
    }
}

/// A score's gain on the ruler between two levels: where it was in the accent, today's gain in green.
struct GainRuler: View {
    let from: Double
    let to: Double
    var height: CGFloat = 14

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Ink.track)
                RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Ink.good).frame(width: max(height * 0.5, width * to))
                RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Color.accentColor).frame(width: width * from)
                Path { path in
                    for index in 1..<10 {
                        let x = (width * Double(index) / 10).rounded()
                        path.addRect(CGRect(x: x - 0.75, y: 0, width: 1.5, height: height))
                    }
                }
                .fill(Ink.tick)
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}
