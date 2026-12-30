import ExerciseLibrary
import LiftEngine
import SwiftUI
import SystemCore

/// One recommendation by default, with "Why?". The person can override the phase answer, but the
/// default needs no expertise. Drawn as Plan's block card is: the split large, what it's for and how
/// long, its reasons a tap away, then each day as a row. With `replanning`, the same for a block
/// already planned, rebuilt (`Replan`).
struct NextBlockView: View {
    /// The block Replan rebuilds, and from when; nil plans the next block.
    var replanning: ReplanTarget?
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var answer: SelfReportedPhase?
    @State private var preview: Mesocycle?
    /// The target the preview was built for: what's shown and saved, should the model's move on.
    @State private var previewTarget: ReplanTarget?
    @State private var showWhy = false

    private var target: ReplanTarget? { previewTarget ?? replanning }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    let decision = Assessment.nextBlock(nutrition: model.nutrition, selfReported: answer ?? model.settings.selfReportedPhase)
                    if decision.askPhase && answer == nil {
                        phaseQuestion
                    } else {
                        if let target {
                            SheetHeading(eyebrow: "Replan", title: replanTitle(target), detail: replanDetail(target))
                        } else {
                            SheetHeading(eyebrow: "Plan", title: "The next block", detail: decision.reason)
                        }
                        if let preview {
                            summary(preview)
                        } else {
                            ProgressView().frame(maxWidth: .infinity).padding(.top, 24).onAppear { build(decision) }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
                .readableWidth(620)
            }
            .inkSheet {
                SheetBar(label: "Cancel", identifier: "nextBlock.cancel") { dismiss() }
            } foot: {
                if let preview {
                    SheetFoot {
                        Button {
                            accept(preview)
                        } label: {
                            Text(target == nil ? "Start this block" : "Use this plan").frame(maxWidth: .infinity)
                        }
                        .primaryAction()
                        .keyboardShortcut(.defaultAction)
                        .accessibilityIdentifier("nextBlock.start")
                    }
                }
            }
        }
        .sheetFrame()
    }

    private var phaseQuestion: some View {
        VStack(alignment: .leading, spacing: 12) {
            SheetHeading(
                eyebrow: target == nil ? "Plan the next block" : "Replan", title: "Right now, are you…",
                detail: "One tap. With Stadig Macro this is decided from your data instead.")
            ForEach(SelfReportedPhase.allCases) { option in
                ChoiceCard(title: option.label, selected: answer == option, identifier: "nextBlock.phase\(option.rawValue.identifierSuffix)") {
                    answer = option
                    var s = model.settings
                    s.selfReportedPhase = option
                    model.save(settings: s)
                }
            }
        }
    }

    private func summary(_ m: Mesocycle) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text(m.split.label).font(.title3.weight(.bold)).foregroundStyle(Ink.text)
                    Spacer(minLength: 8)
                    Button(showWhy ? "Hide why" : "Why?") { withAnimation(.snappy) { showWhy.toggle() } }
                        .font(.subheadline)
                        .foregroundStyle(Ink.text2)
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("nextBlock.why")
                }
                Text(
                    "\(m.block.loadingWeeks) week\(m.block.loadingWeeks == 1 ? "" : "s") + deload · \(m.days.count) days a week · \(m.minutesPerSession) min"
                )
                .font(.subheadline).foregroundStyle(Ink.text2)
                Text(m.rationale.headline).font(.callout.weight(.semibold)).foregroundStyle(Ink.text).fixedSize(horizontal: false, vertical: true)
                if showWhy {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(Array(m.rationale.reasons.enumerated()), id: \.offset) { _, reason in
                            Label(reason, systemImage: "circle.fill").labelStyle(BulletLabelStyle()).font(.subheadline).foregroundStyle(Ink.text2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        if let confidence = m.rationale.confidence {
                            Text(confidence).font(.footnote).foregroundStyle(Ink.text3).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.top, 2)
                }
            }
            .card()
            RowCard(title: "Each week") {
                ForEach(m.days) { day in dayRow(day, minutes: m.minutesPerSession) }
            }
        }
    }

    private func dayRow(_ stored: PlannedDay, minutes: Int) -> some View {
        // As its sessions will run, with the same time Plan's cards give it.
        let day = model.inSessionOrder(stored, minutes: minutes)
        return VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline) {
                Text(day.name).font(.callout.weight(.semibold)).foregroundStyle(Ink.text)
                Spacer(minLength: 8)
                Text("\(day.minutes) min\(Format.mobilityNote(day))").font(.caption.monospacedDigit()).foregroundStyle(Ink.text3)
            }
            Text(day.strengthSlots.map { model.catalog.resolve($0.exerciseID).name }.joined(separator: " · "))
                .font(.caption).foregroundStyle(Ink.text3).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private func replanTitle(_ target: ReplanTarget) -> String {
        switch target.offer {
        case .waiting: "The next block, rebuilt"
        case .startNext: "The next block"
        case .thisBlock: "This block, rebuilt"
        }
    }

    /// What a replan does to the plan: rebuilt for the waiting block's start, or from today (or
    /// tomorrow, after today's session), the block running now stopping there. In a deload, the
    /// next block from the coming Monday, the deload ending the day before.
    private func replanDetail(_ target: ReplanTarget) -> String {
        let basis = "from your settings and Stadig Macro's plan as they are now"
        let from = target.startsToday(model.today) ? "today" : Format.day(target.start, style: .dateTime.weekday(.wide))
        return switch target.effect {
        case .afterDeload: "Starting \(from), \(basis). The deload ends the day before, and what you've done in it stays in History."
        // The day a trip leaves it, as Plan has it. What's rebuilt keeps the day it was planned for.
        case .waiting: "Rebuilt for its start, \(Format.day(model.analysis?.shownStart(of: target) ?? target.start)), \(basis)."
        case .inPlace: "Rebuilt from today, \(basis)."
        case .cutShort: "Rebuilt from \(from), \(basis). The block running now stops there, and what you've done in it stays in History."
        }
    }

    private func build(_ decision: NextBlockDecision) {
        previewTarget = replanning
        preview = model.generate(kind: decision.kind, start: replanning?.start ?? model.nextBlockStart, phase: decision.phase, replanning: replanning)
    }

    private func accept(_ m: Mesocycle) {
        if let previewTarget {
            model.replan(previewTarget, with: m)
        } else {
            model.accept(nextBlock: m)
        }
        dismiss()
    }
}
