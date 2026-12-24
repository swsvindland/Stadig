import NutritionEngine
import SwiftUI
import SystemCore

/// What's left today: calories as the hero numeral over a tall ruler, what's eaten and the target
/// under it, then protein (and carbs and fat, while they're shown) in grams over thin rulers in
/// their colours. It counts all the day's food, what's logged for later included, and says how much
/// of that is still to come under the ruler. Without a calorie target (the assessment, eating as
/// usual) the numeral is what's eaten. While the targets aren't the phase's (a diet break, a deload,
/// illness, vacation, the person's own), their note is a line under the ruler. The numbers and which
/// of these it is are NutritionEngine's (`TodayHeroFacts`); the words and the drawing are here.
struct TodayHero: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let facts: TodayHeroFacts
    /// The day's calories before they're rounded: any change to them moves the numeral.
    private let counted: Double

    /// What the board's line, 0.9 of the numeral's size, leaves off each end of the system's taller
    /// one. Digits have no descenders and nothing goes over them, so it's only empty room.
    /// It grows with the numeral, which stops at half again its size.
    @ScaledMetric(relativeTo: .largeTitle) private var lineTrim = Self.numeralSize * 0.14

    /// The board's hero size. At 70, and on the system's line, the second row of tiles went under
    /// the composer's fade on a 6.1-inch phone.
    static let numeralSize: CGFloat = 64

    init(targets: DailyTargets?, intake: DayIntake, showAllMacros: Bool) {
        facts = TodayHeroFacts(targets: targets, intake: intake, showAllMacros: showAllMacros)
        counted = intake.counted.kcal
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            calories
            if let target = facts.target, let fraction = facts.fraction {
                VStack(spacing: 5) {
                    Ruler(value: fraction, height: 28).accessibilityLabel("Calories logged")
                    HStack {
                        Text(Self.eatenAndPlanned(facts)).eyebrow()
                        Spacer()
                        Text("\(target.formatted()) target").eyebrow()
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("today.eatenOfTarget")
                }
            }
            if let note = facts.note {
                Text(note).font(.caption).foregroundStyle(Ink.text2).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("today.targetsNote")
            }
            // One under the other at the accessibility sizes: three across, their names broke
            // mid-word and their grams were cut.
            let large = typeSize.isAccessibilitySize
            (large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(alignment: .top, spacing: 14))) {
                ForEach(facts.macros, id: \.kind) { MacroLeft(facts: $0) }
                // Protein alone keeps a third of the width.
                if facts.macros.count == 1, !large {
                    Spacer()
                    Spacer()
                }
            }
        }
    }

    /// "1,240 eaten", or "1,240 eaten · 624 planned" with food logged for later: the ruler's parts.
    static func eatenAndPlanned(_ facts: TodayHeroFacts) -> String {
        let eaten = "\(facts.eaten.formatted()) eaten"
        return facts.planned.map { "\(eaten) · \($0.formatted()) planned" } ?? eaten
    }

    /// The same for a day's food with no hero over it: the menu bar's.
    static func eatenAndPlanned(_ intake: DayIntake) -> String { eatenAndPlanned(untargeted(intake)) }

    /// The day's calories where there's no calorie target: eaten, or logged once some are for later.
    static func unit(_ intake: DayIntake) -> String { unit(untargeted(intake).reading) }

    static func unit(_ reading: TodayHeroFacts.Reading) -> String {
        switch reading {
        case .left: "kcal left"
        case .over: "kcal over"
        case .eaten: "kcal eaten"
        case .logged: "kcal logged"
        }
    }

    private static func untargeted(_ intake: DayIntake) -> TodayHeroFacts {
        TodayHeroFacts(targets: nil, intake: intake, showAllMacros: false)
    }

    var calories: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Group {
                Text(facts.calories.formatted()).numeral(Self.numeralSize, weight: .heavy).foregroundStyle(Ink.text)
                    .contentTransition(.numericText())
                Text(Self.unit(facts.reading)).font(.title3.weight(.semibold)).foregroundStyle(Ink.text2)
            }
            // What's left and what's eaten are two numbers: neither counts over into the other.
            .id(facts.reading == .left || facts.reading == .over)
            Spacer(minLength: 0)
        }
        .padding(.vertical, -min(lineTrim, Self.numeralSize * 1.5 * 0.14))
        .animation(.snappy, value: counted)
        // One phrase, "1,601 kcal left", not the numeral and its unit read apart.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenCalories)
        .accessibilityIdentifier("today.calories")
    }

    var spokenCalories: String { "\(facts.calories.formatted()) \(Self.unit(facts.reading))" }
}

/// One macro's grams left over a thin ruler in its colour.
struct MacroLeft: View {
    let facts: TodayHeroFacts.MacroGrams

    private var macro: Macro {
        switch facts.kind {
        case .protein: .protein
        case .carbs: .carbs
        case .fat: .fat
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(macro.label).font(.caption).foregroundStyle(Ink.text3)
            // With a target and without are two views: a target just worked out shows at once, where one
            // ruler would fill up to it from nothing at each launch.
            if facts.reading == .logged {
                Measure(value: reading.value, unit: reading.unit, size: 20)
                Ruler.thin(0, color: macro.color)
            } else {
                Measure(value: reading.value, unit: reading.unit, size: 20)
                Ruler.thin(facts.fraction, color: macro.color)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(macro.label)
        .accessibilityValue(spoken)
    }

    /// The number and its unit as they're shown: "40" and "g left", or without a target "130" and "g".
    var reading: (value: String, unit: String) {
        let unit =
            switch facts.reading {
            case .left: "g left"
            case .over: "g over"
            case .eaten, .logged: "g"
            }
        return (facts.grams.formatted(), unit)
    }

    /// "40 g left of 180 g", never less than none left; "130 g logged" without a target.
    var spoken: String {
        guard let left = facts.leftToSay, let target = facts.target else { return "\(facts.grams) g logged" }
        return "\(left) g left of \(target) g"
    }
}
