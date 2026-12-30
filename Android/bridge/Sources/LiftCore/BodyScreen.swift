import Foundation
import LiftEngine
import SystemCore

// Body and the tape's sheet as Kotlin receives them: `BridgeJSON` of these values, decoded into `:lift:shared`'s `BodyContract.kt`, which
// mirrors them field for field. Internal, so jextract makes no Java for them; `body-screen.json`, `measurement-screen.json` and the rest in
// `Android/bridge/Contract` hold the two sides to one shape (ContractTests says how to change it).
//
// The facts are LiftEngine's (`BodyFacts`) and SystemCore's (`PhysiqueAnalysis`). Every length and weight on Body is in the person's units,
// unrounded: the page writes them to one decimal, as iOS does. A ratio's name, a finding and what to do about it cross as text; the sentences
// made of the rest are Kotlin's, as they are iOS's views'.

/// Body. Before onboarding there are the units and nothing else.
struct BodyScreen: Codable, Equatable {
    /// Nil with nothing measured.
    var lastCheckIn: LastCheckInView?
    /// "cm" or "inch", and "kg" or "lb".
    var lengthUnit: String
    var weightUnit: String
    /// Physique's score and how far it has moved since the look-back began; nil without a score. `fraction` is the score's own.
    var physique: StatLineView?
    var waistToHeight: WaistToHeightView?
    /// Nil until the waist has been measured twice.
    var waist: WaistTrendView?
    /// The last reading of each size there is one of, in Body's order.
    var tape: [TapeReadingView]
    var proportions: ProportionsView?
    /// How many progress photos there are.
    var photos: Int
    /// Every check-in, newest first.
    var checkIns: [CheckInRowView]
}

struct LastCheckInView: Codable, Equatable {
    /// "today", "thisWeek", which its weekday names, or "earlier".
    var kind: String
    var day: String
}

struct WaistToHeightView: Codable, Equatable {
    var ratio: Double
    var healthy: Bool
    /// Along a ruler from 0.40 to 0.60, 0 to 1.
    var fraction: Double
}

/// The waist from the first check-in to the last.
struct WaistTrendView: Codable, Equatable {
    /// Oldest first; at least two.
    var points: [WaistPointView]
    var weeks: Int
    /// Below zero is smaller.
    var change: Double
    /// Whichever way.
    var perWeek: Double
    /// What the chart covers, and the round values to draw lines at.
    var low: Double
    var high: Double
    var marks: [Double]
    /// Whether the last was today.
    var endsToday: Bool
}

struct WaistPointView: Codable, Equatable {
    var day: String
    var value: Double
}

struct TapeReadingView: Codable, Equatable {
    /// "chest", "waist", "hips", "arm" or "thigh".
    var field: String
    var value: Double
    /// Since the first time it was measured; nil when that was the only one.
    var change: Double?
    /// Whether the change is good news: a smaller waist is, and the rest just are.
    var good: Bool
}

/// Proportions, left against right and what the program does about them: the row on Body and the page it opens.
struct ProportionsView: Codable, Equatable {
    /// Whether the tape has been used at all. Without, the page says how to begin.
    var measured: Bool
    /// What the targets are called, "V-taper". Nil when they're off.
    var targets: String?
    var ratios: [RatioView]
    var bodyFat: BodyFatView?
    var ffmi: FFMIView?
    /// As last known, and how far it has moved since the first.
    var waist: Double?
    var waistChange: Double?
    /// Each limb measured on both sides.
    var sides: [SidesView]
    /// The sides that lag, without a title. Empty: even enough.
    var lagging: [AdviceLineView]
    /// The areas the program brings up, then the ratios that fat loss closes.
    var gaps: [AdviceLineView]
    /// How many of `gaps` are the program's.
    var toWorkOn: Int
    /// Whether the next block leaves them alone, by the person's own setting.
    var autoPrioritiseOff: Bool
}

struct RatioView: Codable, Equatable {
    var label: String
    var value: Double
    /// "fatLoss", "target" (with `target`) or "onTarget".
    var caption: String
    /// "0.72 or under".
    var target: String?
}

struct BodyFatView: Codable, Equatable {
    var percent: Double
    /// "health", "entered" or "tape", which is an estimate.
    var source: String
}

struct FFMIView: Codable, Equatable {
    var value: Double
    /// As it's said after a number: "some room to build".
    var band: String
    /// Made with an estimated body fat: about a point either way.
    var estimated: Bool
}

struct SidesView: Codable, Equatable {
    var limb: String
    var left: Double
    var right: Double
    var laggingLeft: Bool
    var laggingRight: Bool
}

struct AdviceLineView: Codable, Equatable {
    var title: String?
    var finding: String
    var action: String?
}

struct CheckInRowView: Codable, Equatable {
    var id: String
    var day: String
    var waist: Double?
    var shoulders: Double?
    var weight: Double?
}

// MARK: The tape's sheet

/// A check-in opened, a size typed, or a Save.
struct MeasurementRequest: Codable, Equatable {
    /// Save. A number that's still in its field goes ahead of it, in a request of its own, as the check-in's does: the first Save over one
    /// that was refused saves nothing (`LiftApp.Refusals`), and the next, once it has been said, saves what shows.
    var save: Bool
    /// To open one that's kept. Nil with no draft either: a new one.
    var id: String?
    /// The field `text` was typed in, by its name in the draft. Sent once for what was typed, ahead of the Save: sent along with each Save, a
    /// refused one is refused anew, and holds every one of them.
    var changed: String?
    /// As typed, read whole by `TypedNumber`; nothing typed clears it.
    var text: String?
    /// Nil to open the sheet, and only then.
    var draft: MeasurementDraftView?
}

/// The sheet's draft: Kotlin keeps it and sends it back.
struct MeasurementDraftView: Codable, Equatable {
    /// What it's saved under, made when the sheet opened, so that saving twice writes one row.
    var id: String
    /// The person's to pick. One picked ahead of today is held to it; one that was kept ahead, further east, stays.
    var day: String
    /// Each size as it's stored, in centimetres, kilograms and percent, by its name (`MeasurementField`). One that wasn't measured isn't
    /// there. Swift's to change, a typed one by `changed`.
    var values: [String: Double]
    /// What it was as the sheet opened on it, by which a Save knows what has been changed there. Nil for a new one.
    var opened: MeasurementOpenedView?
}

/// A kept check-in as its sheet opened on it.
struct MeasurementOpenedView: Codable, Equatable {
    var day: String
    /// As the draft's.
    var values: [String: Double]
}

struct MeasurementScreen: Codable, Equatable {
    var draft: MeasurementDraftView
    /// Whether it has never been saved: there's nothing to delete then.
    var isNew: Bool
    /// In the sheet's order. One from before both sides were measured is there only for a check-in that has it, emptied since or not.
    var fields: [MeasurementFieldView]
    /// Moves each time there is something to say of a refused one: it was refused, or held a Save.
    var refusedNews: Int
    /// "cm" or "inch", and "kg" or "lb".
    var lengthUnit: String
    var weightUnit: String
    /// The last day there is to pick: today.
    var latestDay: String
    /// Whether Health Connect gives the app a weight, or would.
    var weightFromHealth: Bool
    /// There's something in it.
    var canSave: Bool
    /// The status after a save: the sheet closes.
    var done: AppStatus?
}

struct MeasurementFieldView: Codable, Equatable {
    /// `MeasurementField`'s raw value, "waistCm".
    var field: String
    /// What it shows, in the person's unit to one decimal.
    var value: Double?
    /// What was typed for it was refused, until it's typed again. `value` is the one it was.
    var refused: Bool
}

// MARK: - From the records

extension BodyScreen {
    init(_ state: LiftApp.ReadState, photos: Int, today: Day) {
        let units = state.profile?.units ?? UnitPreference()
        let length = units.length.fromCentimetres
        let physique = state.analysis?.physique
        self.init(
            lastCheckIn: BodyFacts.lastCheckIn(state.measurements, today: today).map { LastCheckInView($0, today: today) },
            lengthUnit: units.length.rawValue, weightUnit: units.weight.rawValue,
            physique: physique?.score.flatMap { StatLineView(physique: $0, state.standings) },
            waistToHeight: physique.flatMap(BodyFacts.waistToHeight).map {
                WaistToHeightView(ratio: $0.ratio, healthy: $0.healthy, fraction: $0.fraction)
            },
            waist: BodyFacts.waistTrend(state.measurements, unit: units.length).map { WaistTrendView($0, today: today) },
            tape: BodyFacts.latestTape(state.measurements).map { reading in
                TapeReadingView(
                    field: reading.field.rawValue, value: length(reading.cm), change: reading.changeCm.map(length),
                    good: reading.field == .waist && (reading.changeCm ?? 0) < 0)
            },
            proportions: physique.map {
                ProportionsView($0, sex: state.profile?.sex ?? .unspecified, autoPrioritise: state.settings.autoPrioritise, length: length)
            },
            photos: photos,
            checkIns: state.measurements.reversed().map { m in
                CheckInRowView(
                    id: m.id.uuidString, day: m.day.iso, waist: m.waistCm.map(length), shoulders: m.shouldersCm.map(length),
                    weight: m.weightKg.map(units.weight.fromKilograms))
            })
    }
}

extension StatLineView {
    /// Physique as Body has it: its change is since the look-back began, not the month's that Progress shows.
    fileprivate init?(physique score: Double, _ standings: ScoreStandings?) {
        guard let standings, let line = standings.lines.first(where: { $0.stat == .physique }) else { return nil }
        self.init(line, change: standings.physiqueChange)
        self.score = Int(score.rounded())
        fraction = Self.fraction(score)
    }
}

extension LastCheckInView {
    init(_ last: BodyFacts.LastCheckIn, today: Day) {
        switch last {
        case .today: self.init(kind: "today", day: today.iso)
        case .thisWeek(let day): self.init(kind: "thisWeek", day: day.iso)
        case .earlier(let day): self.init(kind: "earlier", day: day.iso)
        }
    }
}

extension WaistTrendView {
    init(_ trend: BodyFacts.WaistTrend, today: Day) {
        self.init(
            points: trend.points.map { WaistPointView(day: $0.day.iso, value: $0.value) }, weeks: trend.weeks, change: trend.change,
            perWeek: trend.perWeek, low: trend.domain.lowerBound, high: trend.domain.upperBound, marks: trend.marks,
            endsToday: trend.points.last?.day == today)
    }
}

extension ProportionsView {
    init(_ physique: PhysiqueAnalysis, sex: BiologicalSex, autoPrioritise: Bool, length: (Double) -> Double) {
        let build = physique.gaps.map { AdviceLineView(title: $0.region.label, finding: $0.finding, action: $0.action) }
        // The nutrition phase closes these, not extra volume.
        let fat = physique.proportions.filter { $0.cause == .fat }.map {
            AdviceLineView(title: $0.rule.label, finding: $0.finding, action: $0.action)
        }
        self.init(
            measured: physique.latest != nil, targets: physique.targets == .off ? nil : physique.targets.label,
            ratios: physique.proportions.map { RatioView($0, sex: sex) },
            bodyFat: physique.bodyFatPercent.map { BodyFatView(percent: $0, source: (physique.bodyFatSource ?? .tape).rawValue) },
            ffmi: physique.normalizedFFMI.flatMap { value in
                physique.ffmiBand.map { FFMIView(value: value, band: $0.label.lowercased(), estimated: physique.bodyFatEstimated) }
            },
            waist: physique.latest?.waistCm.map(length), waistChange: physique.waistTrend.map(length),
            sides: BodyFacts.sides(physique).map { sides in
                SidesView(
                    limb: sides.limb.label, left: length(sides.leftCm), right: length(sides.rightCm), laggingLeft: sides.laggingLeft,
                    laggingRight: sides.laggingRight)
            },
            lagging: physique.asymmetries.map { AdviceLineView(title: nil, finding: $0.finding, action: $0.action) }, gaps: build + fat,
            toWorkOn: build.count, autoPrioritiseOff: !autoPrioritise)
    }
}

extension RatioView {
    init(_ reading: ProportionReading, sex: BiologicalSex) {
        let (caption, target): (String, String?) =
            switch BodyFacts.caption(reading, sex: sex) {
            case .fatLoss: ("fatLoss", nil)
            case .target(let target): ("target", target)
            case .onTarget: ("onTarget", nil)
            }
        self.init(label: reading.rule.label, value: reading.value, caption: caption, target: target)
    }
}

// MARK: From the draft, and back

extension MeasurementOpenedView {
    init(_ measurements: BodyMeasurements) { self.init(day: measurements.day.iso, values: MeasurementField.values(of: measurements)) }
}

extension MeasurementDraftView {
    init(_ measurements: BodyMeasurements, opened: MeasurementOpenedView?) {
        self.init(
            id: measurements.id.uuidString, day: measurements.day.iso, values: MeasurementField.values(of: measurements), opened: opened)
    }

    /// What the draft says over the one that's `stored`, if there is one: what the sheet has no field for (a note) stays as it is there.
    func measurements(over stored: BodyMeasurements?, id: UUID, today: Day) throws(LiftCoreError) -> BodyMeasurements {
        for (name, value) in Array(values) + Array(opened?.values ?? [:]) where MeasurementField(rawValue: name) == nil || !value.isFinite {
            throw .invalidRequest("Not a size of the tape's: '\(name)'")
        }
        let picked = try LiftApp.day(day, "check-in")
        // One kept further east can have tomorrow's day here. It's only a day that's picked now that can't be ahead.
        let day = picked == stored?.day || picked.iso == opened?.day ? picked : min(picked, today)
        var measurements = stored ?? BodyMeasurements(id: id, day: day)
        measurements.day = day
        for field in MeasurementField.allCases { measurements[keyPath: field.path] = values[field.rawValue] }
        return measurements
    }

    /// What a Save of what the sheet shows writes: its day and its sizes where they aren't what it opened on, a size that was emptied
    /// among them. The rest is as `stored` has it by now, which can have been changed on another device while the sheet was open.
    func changes(in shown: BodyMeasurements, over stored: BodyMeasurements?) -> BodyMeasurements {
        guard let opened, var changed = stored else { return shown }
        if shown.day.iso != opened.day { changed.day = shown.day }
        for field in MeasurementField.allCases where shown[keyPath: field.path] != opened.values[field.rawValue] {
            changed[keyPath: field.path] = shown[keyPath: field.path]
        }
        return changed
    }
}

extension MeasurementScreen {
    init(
        _ measurements: BodyMeasurements, opened: MeasurementOpenedView?, stored: BodyMeasurements?, refusals: LiftApp.Refusals,
        units: UnitPreference, today: Day, weightFromHealth: Bool, done: AppStatus?
    ) {
        self.init(
            draft: MeasurementDraftView(measurements, opened: opened), isNew: stored == nil,
            fields: MeasurementField.allCases.filter { $0.isOffered(in: measurements, over: stored) }.map { field in
                MeasurementFieldView(
                    field: field.rawValue, value: field.shown(in: measurements, units), refused: refusals.numbers.contains(RefusedNumber(field)))
            },
            refusedNews: refusals.news, lengthUnit: units.length.rawValue, weightUnit: units.weight.rawValue, latestDay: today.iso,
            weightFromHealth: weightFromHealth, canSave: !measurements.isEmpty, done: done)
    }
}
