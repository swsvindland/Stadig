import Foundation

// The Progress tab as Kotlin receives it: the mirror of `:macro:shared`'s `ProgressContract.kt`, held to it as `MacroContract.swift` is, by
// the same rules. What's on it is NutritionEngine's (`ProgressFacts.swift`), which iOS's tab is drawn from too. A place on a chart is a
// share of it, from 0 at its left and its foot to 1 at its right and its top. A day is `Day.iso`.

/// Progress over a range of days back.
struct MacroProgressRequest: Codable, Equatable {
    /// 30, 60, 182 or 365.
    var range: Int
}

/// The Progress tab. Without a profile there's no more than its place and an empty shape.
struct MacroProgressScreen: Codable, Equatable {
    /// What the store's writes and the finished analyses had come to (`MacroAppStatus`) when this was made.
    var revision: Int
    var analysis: Int
    var today: String
    /// The range it was asked for: the one before it stays on the page until another is answered, and after one that couldn't be.
    var range: Int
    var place: MacroProgressPlace
    var shape: MacroShapeRow
    var weight: MacroWeightCard?
    var calories: MacroCaloriesCard?
    var discipline: MacroDisciplineCard?
    var quality: MacroQualityCard?
    /// Nil while meal timing is off.
    var mealTiming: MacroMealTimingCard?
    var nutrients: MacroNutrientsCard?
}

/// What the line over the page's title says.
struct MacroProgressPlace: Codable, Equatable {
    /// "phase" (its `label`, and the week `n` of `of`), "assessment" (the day `n` of `of`) or "trend".
    var kind: String
    var label: String?
    var n: Int?
    var of: Int?
}

/// The trend's weight, how fast it moves and what that means.
struct MacroWeightCard: Codable, Equatable {
    /// The trend's, not the scale's.
    var latest: MacroWeight?
    /// A week's change, with its sign: "-0.40".
    var weekly: MacroWeight?
    /// "onPace", "faster", "slower" or "offCourse".
    var verdict: String?
    var sentence: MacroPaceSentence?
    /// Nil until there are two days to draw a line between.
    var chart: MacroWeightChart?
    /// Readings left out as likely misreads, over the whole trend.
    var misreads: Int
}

/// The sentence under the weight, with what it names.
struct MacroPaceSentence: Codable, Equatable {
    /// A `PaceSentence.Kind`.
    var kind: String
    /// Where the phase takes the trend by its last day, `day`.
    var target: MacroWeight?
    var day: String?
    /// The phase in lower case, "cut", in the one sentence that names it.
    var phase: String?
    /// The weekly change the person's own targets aim for.
    var rate: MacroWeight?
}

/// The scale's readings as dots and the trend as a line, from a little under the lowest of them to a little over the highest.
struct MacroWeightChart: Codable, Equatable {
    /// Oldest first.
    var points: [MacroWeightPoint]
    /// The round numbers inside that, from the lowest up: two to five.
    var marks: [MacroChartMark]
    /// The days under it: the first point's, and the one halfway to today, which is its right edge.
    var first: String
    var middle: String
    /// The trend's ends, for a screen reader.
    var from: MacroWeight
    var to: MacroWeight
}

struct MacroWeightPoint: Codable, Equatable {
    var x: Double
    var trend: Double
    /// Nil on a day with no reading.
    var scale: Double?
}

/// A line across a chart and its number, with a point for its mark.
struct MacroChartMark: Codable, Equatable {
    var y: Double
    var text: String
}

/// The last four weeks of calories, a bar a day, against maintenance and the target.
struct MacroCaloriesCard: Codable, Equatable {
    /// Oldest first, today last.
    var days: [MacroCalorieDay]
    /// How many of them have a bar and are logged in full, and how many in part.
    var full: Int
    var partial: Int
    var maintenance: Int
    var maintenanceY: Double
    /// Nil on a day with no calorie target.
    var target: Int?
    var targetY: Double?
    /// The phase that began among them.
    var began: MacroPhaseBegan?
}

struct MacroCalorieDay: Codable, Equatable {
    /// Its bar's height. Nil with nothing logged, which has no bar.
    var share: Double?
    /// Logged in full. A day of fasting is too, with no bar.
    var full: Bool
}

struct MacroPhaseBegan: Codable, Equatable {
    /// "Cut".
    var phase: String
    /// How the day is said: "today", "yesterday", "weekday" or "date".
    var kind: String
    var day: String
}

/// How much of the plan was kept on the days that were logged.
struct MacroDisciplineCard: Codable, Equatable {
    /// Nil with nothing planned.
    var percent: Int?
    /// The ruler's, with a mark where the zone begins.
    var share: Double
    var mark: Double
    var below: Bool
    /// "In the zone", and what it means: SystemCore's own words.
    var band: String?
    var note: String
    /// The percent of days that were logged at all.
    var logged: Int?
}

/// When the last seven days' meals were, of the days before today whose log counts, and the last fasts.
struct MacroMealTimingCard: Codable, Equatable {
    /// Whether three of the days count. Under that there are only the fasts.
    var ready: Bool
    /// Each band that had a gap between two meals, the shortest first.
    var bands: [MacroGapCount]
    /// "3.4", with a point.
    var mealsADay: String?
    /// The middle one of the gaps, the nights, the days' eating and the times from the last meal to bed.
    var gap: MacroDuration?
    var overnight: MacroDuration?
    var window: MacroDuration?
    /// How long before bedtime the last meal was, or after it with `isAfterBed`.
    var toBed: MacroDuration?
    var isAfterBed: Bool
    /// While building muscle: the protein that makes a meal count for it, and how many a day did ("2.6", with a point).
    var proteinGrams: Int?
    var proteinMeals: String?
    /// The one thing worth changing.
    var advice: MacroTimingAdvice?
    /// The last three that are over, the latest first.
    var fasts: [MacroPastFast]
}

/// How many of the gaps were in a band.
struct MacroGapCount: Codable, Equatable {
    /// A `GapBand`.
    var band: String
    var label: String
    var count: Int
    /// Of all the gaps, from 0 to 1.
    var share: Double
}

/// NutritionEngine's words about when meals are, their numbers written with a point.
struct MacroTimingAdvice: Codable, Equatable {
    /// "grazing", "proteinMeals", "shortOvernight" or "lateLastMeal".
    var kind: String
    var title: String
    var detail: String
}
