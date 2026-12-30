import Foundation

// Your shape as Kotlin receives it: the mirror of `:macro:shared`'s `ShapeContract.kt`, held to it as `MacroContract.swift` is, by the same
// rules. The scores are SystemCore's board (`StatsBoard`) and what's said of them `ShapeFacts`, as on iOS. Stadig Lift's four are nobody's
// until the Android apps share what they publish.

/// Your shape where it's small: the figure, and the first scores there are.
struct MacroShapeRow: Codable, Equatable {
    /// The figure's corners, clockwise from the top. None has an `earlier`.
    var axes: [MacroShapeAxis]
    /// Three at most.
    var known: [MacroShapeScore]
}

/// A corner of the figure.
struct MacroShapeAxis: Codable, Equatable {
    /// A `StatKind`: "vitality".
    var stat: String
    /// "Vitality".
    var label: String
    /// Nil when it isn't measured.
    var score: Int?
    /// The score when the outline behind the figure is from.
    var earlier: Int?
    /// Which app measures it: "macro" or "lift".
    var app: String
}

struct MacroShapeScore: Codable, Equatable {
    var label: String
    var score: Int
}

/// Your shape, a page.
struct MacroShapeScreen: Codable, Equatable {
    /// What the store's writes and the finished analyses had come to (`MacroAppStatus`) when this was made.
    var revision: Int
    var analysis: Int
    var today: String
    /// How many scores come from the food, for the line over the figure. Nil once all six are known, when it says what the figure is.
    var known: Int?
    var axes: [MacroShapeAxis]
    /// Those that are measured first.
    var rows: [MacroShapeLine]
    /// When the outline behind the figure is from; nil without one.
    var earlier: MacroSince?
}

/// A score's row.
struct MacroShapeLine: Codable, Equatable {
    var stat: String
    var label: String
    var score: Int?
    /// "macro" or "lift".
    var app: String
    /// Only Stadig Lift can give it, and the row says so in place of `says`.
    var lifts: Bool
    /// SystemCore's words for what it's made of: "Logged 96% of days".
    var says: String
    var change: MacroScoreChange?
}

/// How far a score has moved, in whole points; 0 is steady.
struct MacroScoreChange: Codable, Equatable {
    var points: Int
    /// "thisMonth", or "since" with the month.
    var period: String
    var since: MacroSince?
}

/// A month: its first day, and whether its year is said, as it is a year or more back.
struct MacroSince: Codable, Equatable {
    var month: String
    var withYear: Bool
}
