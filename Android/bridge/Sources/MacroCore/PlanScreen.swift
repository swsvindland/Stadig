import Foundation
import NutritionEngine
import SystemCore

// Plan for Kotlin: NutritionEngine's facts (`PlanFacts.swift`), which iOS's Plan is drawn from too, as the contract's values.

extension MacroPlanScreen {
    /// Plan at the moment, from the `records` in memory, an `analysis` of them for the moment's own day and zone, and what's on offer
    /// from that analysis. Nothing is read or worked out here.
    init(records: MacroRecords, analysis: MacroAnalysis?, offers: PlansOnOffer, status: MacroAppStatus, moment: MacroApp.Moment) {
        let today = moment.today
        let plan = records.plan
        func card(_ offer: PlansOnOffer.Offer?) -> MacroOffer? { offer.map { MacroOffer($0, analysis, moment) } }
        self.init(
            revision: status.revision, analysis: status.analysis, place: MacroPlanPlace(analysis?.planPlace ?? .plan),
            canReplan: plan != nil, goals: PlanEdits.goalsChange(analysis, plan: plan, nextPlan: offers.plans.nextPlan)?.text,
            decision: plan.flatMap { plan in PlanEdits.decision(of: plan, today: today).map { MacroPlanDecision($0, of: plan) } },
            check: card(offers.check), next: card(offers.next), recommendation: card(offers.recommendation))
        check?.checkIn = CheckIns.newest(records.checkIns, today: today)?.id.uuidString
        guard let analysis, let units = records.profile?.units else { return }
        maintenance = MacroMaintenance(analysis.maintenance)
        finishLine = MacroFinishLine(records, analysis)
        life = MacroLifeModes.listed(records.lifeModes, today: today).map(MacroLifeRow.init)
        if let plan {
            phase = analysis.phase.map { phase in
                MacroPhaseCard(
                    PhaseFacts(phase, today: today, deliveredRate: analysis.deliveredRate), next: analysis.nextWeek,
                    progress: analysis.finishLineProgress(in: units.length))
            }
            year = MacroYear(YearFacts(plan, today: today), arc: plan.arc)
            nextCheckIn = MacroNextCheckIn(NextCheckInFacts(records.checkIns, today: today), keepsYours: analysis.own != nil)
        } else {
            assessment = analysis.assessment.map { MacroAssessment($0, own: analysis.own != nil) }
        }
        // Without a plan there are none but the person's own, which the assessment runs under all the same.
        if plan != nil || analysis.own != nil {
            targets = MacroTargetsCard(analysis, plan: plan, allMacros: records.settings.showAllMacros, unit: units.weight, today: today)
        }
    }
}

extension MacroPlanPlace {
    init(_ place: PlanPlace) {
        switch place {
        case .phase(let start, let end): self.init(kind: "phase", start: start.iso, end: end.iso)
        case .assessment(let day, let total): self.init(kind: "assessment", day: day, of: total)
        case .plan: self.init(kind: "plan")
        }
    }
}

extension MacroPlanDecision {
    init(_ decision: PlanDecision, of plan: PhasePlan) {
        self.init(plan: plan.id.uuidString, title: decision.title, detail: decision.detail, keepCutting: decision.offersKeepCutting)
    }
}

extension MacroOffer {
    /// An offer as its card says it, with the `analysis` it's from.
    init(_ offer: PlansOnOffer.Offer, _ analysis: MacroAnalysis?, _ moment: MacroApp.Moment) {
        let plan = offer.plan
        let isCheck = offer.kind == .check
        self.init(
            id: offer.id.uuidString, kind: offer.kind.rawValue, headline: plan.headline, goals: offer.kind == .replan ? plan.replanLine : nil,
            phases: (isCheck ? plan.phases(from: moment.today) : plan.phases).map(MacroPhaseChip.init), arc: isCheck ? nil : plan.arc,
            reasons: plan.reasons, confidence: plan.confidence,
            givesWay: analysis?.ownTargetsGiveWay(to: plan, fromPlanCheck: isCheck, today: moment.today) ?? false)
    }
}

extension MacroPhaseChip {
    init(_ phase: PlannedPhase) {
        self.init(
            label: phase.kind.label, weeks: phase.weeks, percent: phase.ratePerWeek == 0 ? nil : asPercent(phase.ratePerWeek),
            energy: phase.kind.energy.rawValue)
    }
}

extension MacroPhaseCard {
    init(_ facts: PhaseFacts, next: MacroAnalysis.NextWeek?, progress: String?) {
        self.init(
            label: facts.kind.label, week: facts.week, weeks: facts.weeks, percent: facts.pace.map(asPercent), filled: facts.filled,
            labels: facts.labels, sparse: facts.sparse,
            next: next.flatMap { next in next.phase.map { MacroNextPhase(label: $0.kind.label, day: next.day.iso) } }, progress: progress)
    }
}

extension MacroTargetsCard {
    /// `plan` is nil under the person's own targets in the assessment.
    init(_ analysis: MacroAnalysis, plan: PhasePlan?, allMacros: Bool, unit: WeightUnit, today: Day) {
        let targets = analysis.targets
        self.init(
            hasPlan: plan != nil, kcal: targets.kcal.map(whole), allMacros: allMacros, protein: targets.protein.map(whole),
            carbs: allMacros ? targets.carbs.map(whole) : nil, fat: allMacros ? targets.fat.map(whole) : nil,
            nextWeek: analysis.nextWeek.flatMap { MacroNextWeek($0, allMacros: allMacros) },
            own: analysis.own.map { MacroOwnLine(analysis.ownTargetsLine, since: $0.saidSince(on: today)) }, note: targets.noteOnPlan,
            trend: MacroTrend(analysis.trendLine, in: unit), reasons: plan?.reasons ?? [], confidence: plan?.confidence)
    }
}

extension MacroNextWeek {
    /// Nil without a number to say.
    init?(_ next: MacroAnalysis.NextWeek, allMacros: Bool) {
        guard let shown = next.shown(allMacros: allMacros) else { return nil }
        self.init(
            day: next.day.iso, kcal: shown.kcal.map(whole), protein: shown.protein.map(whole), carbs: shown.carbs.map(whole),
            fat: shown.fat.map(whole))
    }
}

extension MacroOwnLine {
    /// `since` is nil when they're from today.
    init(_ line: OwnTargetsLine, since: Day?) {
        switch line {
        case .plan(let kcal, let protein): self.init(since: since?.iso, source: "plan", kcal: whole(kcal), protein: whole(protein))
        case .maintenance(let kcal): self.init(since: since?.iso, source: "maintenance", kcal: whole(kcal))
        }
    }
}

extension MacroTrend {
    init(_ line: TrendLine, in unit: WeightUnit) {
        switch line {
        case .none: self.init(kind: "none")
        case .change(let change, let verdict, let own):
            self.init(
                kind: "change", change: MacroWeight(weekly: change, in: unit), verdict: verdict?.rawValue,
                words: verdict.map { own ? $0.ownLabel : $0.label })
        case .aims(let change, let aim):
            self.init(
                kind: "aims", change: MacroWeight(weekly: change, in: unit), aim: aim == 0 ? nil : MacroWeight(weekly: aim, in: unit))
        }
    }
}

extension MacroWeight {
    /// A week's change, `kg` in the person's unit: two decimals with its sign, and none on one that comes to nothing.
    init(weekly kg: Double, in unit: WeightUnit) {
        let value = unit.fromKilograms(kg)
        let sign =
            switch TrendLine.sign(of: value) {
            case .plus: "+"
            case .minus: "-"
            case nil: ""
            }
        self.init(text: sign + rounded(abs(value), decimals: 2...2), unit: unit.symbol)
    }
}

extension MacroYear {
    init(_ facts: YearFacts, arc: String) { self.init(until: facts.until?.iso, parts: facts.parts.map(MacroYearPart.init), arc: arc) }
}

extension MacroYearPart {
    init(_ part: YearFacts.Part) {
        self.init(label: part.kind.label, now: part.now, weeks: part.weeks, weight: part.weight, start: part.start.iso, near: part.near)
    }
}

extension MacroNextCheckIn {
    init(_ facts: NextCheckInFacts, keepsYours: Bool) { self.init(day: facts.day.iso, when: facts.when.rawValue, keepsYours: keepsYours) }
}

extension MacroAssessment {
    init(_ assessment: AssessmentProgress, own: Bool) {
        self.init(day: assessment.day, of: assessment.totalDays, fraction: assessment.progress, learned: assessment.learned, own: own)
    }
}

extension MacroCheckInsScreen {
    init(records: MacroRecords, analysis: MacroAnalysis?, status: MacroAppStatus, today: Day) {
        let history = CheckInHistoryFacts(records.checkIns)
        let answerable = CheckIns.answerable(records.checkIns, asksHowItFelt: analysis?.asksHowItFelt == true, today: today)?.id
        self.init(
            revision: status.revision, analysis: status.analysis, maintenance: (analysis?.maintenance).map(MacroMaintenance.init),
            rows: history.rows.map { MacroCheckInRow($0, isAnswerable: $0.id == answerable) }, more: history.more)
    }
}

extension MacroCheckInRow {
    init(_ checkIn: CheckIn, isAnswerable: Bool) {
        self.init(
            id: checkIn.id.uuidString, day: checkIn.day.iso, own: checkIn.isOwn, kcal: whole(checkIn.kcal), reason: checkIn.reason,
            said: isAnswerable ? nil : WeekQuestion.said(checkIn.answers), questions: isAnswerable ? MacroWeekQuestions(on: checkIn) : nil)
    }
}

extension MacroWeekQuestions {
    init(on checkIn: CheckIn) {
        self.init(
            checkIn: checkIn.id.uuidString,
            questions: WeekQuestion.all(checkIn.answers ?? WeekAnswers()).map { question in
                MacroWeekQuestion(
                    id: question.id, text: question.text, spoken: question.spoken,
                    choices: question.choices.map { MacroChoice(id: $0.id, label: $0.label) }, chosen: question.choices.first(where: \.isOn)?.id)
            })
    }
}

extension MacroMaintenance {
    init(_ estimate: MaintenanceEstimate) {
        let bar = estimate.bar
        self.init(
            kcal: whole(estimate.kcal), low: whole(estimate.low), high: whole(estimate.high), label: estimate.label,
            sureness: estimate.sureness.rawValue, basis: estimate.basis.rawValue, days: estimate.days,
            bar: MacroRangeBar(low: bar.low, high: bar.high, value: bar.value, formula: bar.formula))
    }
}

extension MacroChooserScreen {
    init(over offer: PlansOnOffer.Offer, records: MacroRecords, analysis: MacroAnalysis?, moment: MacroApp.Moment) {
        let lengths = records.miniCutLengths(today: moment.today)
        let chosen = MiniCutChoice.standard(in: lengths)
        self.init(
            over: offer.id.uuidString, own: analysis?.own != nil,
            kinds: PhaseChoice.all(over: offer.plan).map {
                MacroPhaseKind(id: $0.kind.rawValue, label: $0.kind.label, recommended: $0.isRecommended, asksLength: $0.asksLength)
            },
            lengths: lengths.map {
                MacroCutLength(id: $0.id, label: $0.label, end: $0.range.end.iso, trip: $0.isTrip, chosen: $0.id == chosen?.id)
            })
    }
}

extension MacroRecords {
    /// How long a mini-cut started today can run.
    func miniCutLengths(today: Day) -> [MiniCutChoice] { MiniCutChoice.all(today: today, trip: MiniCuts.trip(lifeModes, today: today)) }
}

/// A number as a person reads it.
private func whole(_ value: Double) -> Int { Int(whole: value) }

/// `value` with a point for its mark, rounded by the formatter iOS's pages use: it takes a tie (0.175) to the even digit, where
/// arithmetic on what the double holds takes it either way.
func rounded(_ value: Double, decimals: ClosedRange<Int>) -> String {
    value.formatted(.number.precision(.fractionLength(decimals)).grouping(.never).locale(Locale(identifier: "en_US_POSIX")))
}

/// A share of body weight as a percent, to two decimals.
private func asPercent(_ share: Double) -> Double {
    let size = Double(rounded(abs(share * 100), decimals: 0...2)) ?? 0
    // A loss that comes to nothing would be -0, which JSON carries as "-0".
    return share < 0 && size > 0 ? -size : size
}
