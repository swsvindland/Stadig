import NutritionEngine
import SwiftUI
import SystemCore

/// What's left today: calories as the hero numeral over a tall ruler, what's eaten and the target
/// under it, then protein (and carbs and fat, while they're shown) in grams over thin rulers in
/// their colours. It counts all the day's food, what's logged for later included, and says how much
/// of that is still to come under the ruler. Without a calorie target (the assessment, eating as
/// usual) the numeral is what's eaten. While the targets aren't the phase's (a diet break, a deload,
/// illness, vacation, the person's own), their note is a line under the ruler.
struct TodayHero: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let targets: DailyTargets?
    let intake: DayIntake
    let showAllMacros: Bool
    /// The targets' note, where it has something to say.
    var note: String?

    /// What the board's line, 0.9 of the numeral's size, leaves off each end of the system's taller
    /// one. Digits have no descenders and nothing goes over them, so it's only empty room.
    /// It grows with the numeral, which stops at half again its size.
    @ScaledMetric(relativeTo: .largeTitle) private var lineTrim = Self.numeralSize * 0.14

    private var counted: Nutrients { intake.counted }

    /// The board's hero size. At 70, and on the system's line, the second row of tiles went under
    /// the composer's fade on a 6.1-inch phone.
    static let numeralSize: CGFloat = 64

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            calories
            if let kcal = targets?.kcal, kcal > 0 {
                VStack(spacing: 5) {
                    Ruler(value: counted.kcal / kcal, height: 28).accessibilityLabel("Calories logged")
                    HStack {
                        Text(Self.eatenAndPlanned(intake)).eyebrow()
                        Spacer()
                        Text("\(Format.whole(kcal)) target").eyebrow()
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("today.eatenOfTarget")
                }
            }
            if let note, !note.isEmpty {
                Text(note).font(.caption).foregroundStyle(Ink.text2).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("today.targetsNote")
            }
            // One under the other at the accessibility sizes: three across, their names broke
            // mid-word and their grams were cut.
            let large = typeSize.isAccessibilitySize
            (large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(alignment: .top, spacing: 14))) {
                MacroLeft(macro: .protein, counted: counted.protein, target: targets?.protein)
                if showAllMacros {
                    MacroLeft(macro: .carbs, counted: counted.carbs, target: targets?.carbs)
                    MacroLeft(macro: .fat, counted: counted.fat, target: targets?.fat)
                } else if !large {
                    Spacer()
                    Spacer()
                }
            }
        }
    }

    /// The targets' note under the ruler, while the targets aren't the phase's own: the phase's say
    /// nothing the eyebrow doesn't.
    static func note(_ targets: DailyTargets?) -> String? {
        guard let targets, targets.mode != .phase, !targets.note.isEmpty else { return nil }
        return targets.note
    }

    /// "1,240 eaten", or "1,240 eaten · 624 planned" with food logged for later: the ruler's parts.
    static func eatenAndPlanned(_ intake: DayIntake) -> String {
        let eaten = "\(Format.whole(intake.eaten.kcal)) eaten"
        return intake.later.kcal >= 0.5 ? "\(eaten) · \(Format.whole(intake.later.kcal)) planned" : eaten
    }

    /// The day's calories where there's no calorie target: eaten, or logged once some are for later.
    static func unit(_ intake: DayIntake) -> String { intake.later.kcal >= 0.5 ? "kcal logged" : "kcal eaten" }

    var calories: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            if let kcal = targets?.kcal {
                let left = kcal - counted.kcal
                Text(Format.whole(abs(left))).numeral(Self.numeralSize, weight: .heavy).foregroundStyle(Ink.text).contentTransition(.numericText())
                Text(left >= 0 ? "kcal left" : "kcal over").font(.title3.weight(.semibold)).foregroundStyle(Ink.text2)
            } else {
                Text(Format.whole(counted.kcal)).numeral(Self.numeralSize, weight: .heavy).foregroundStyle(Ink.text).contentTransition(.numericText())
                Text(Self.unit(intake)).font(.title3.weight(.semibold)).foregroundStyle(Ink.text2)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, -min(lineTrim, Self.numeralSize * 1.5 * 0.14))
        .animation(.snappy, value: counted.kcal)
        // One phrase, "1,601 kcal left", not the numeral and its unit read apart.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenCalories)
        .accessibilityIdentifier("today.calories")
    }

    private var spokenCalories: String {
        let left = targets?.kcal.map { $0 - counted.kcal }
        return left.map { "\(Format.whole(abs($0))) kcal \($0 >= 0 ? "left" : "over")" } ?? "\(Format.whole(counted.kcal)) \(Self.unit(intake))"
    }
}

/// One macro's grams left over a thin ruler in its colour.
private struct MacroLeft: View {
    let macro: Macro
    /// The day's grams, what's logged for later included.
    let counted: Double
    let target: Double?

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(macro.label).font(.caption).foregroundStyle(Ink.text3)
            if let target, target > 0 {
                let left = target - counted
                Measure(value: Format.whole(abs(left)), unit: left >= 0 ? "g left" : "g over", size: 20)
                Ruler.thin(counted / target, color: macro.color)
            } else {
                Measure(value: Format.whole(counted), unit: "g", size: 20)
                Ruler.thin(0, color: macro.color)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(macro.label)
        .accessibilityValue(target.map { "\(Format.grams(max(0, $0 - counted))) left of \(Format.grams($0))" } ?? "\(Format.grams(counted)) logged")
    }
}
