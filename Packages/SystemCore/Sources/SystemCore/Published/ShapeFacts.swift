/// What Your shape says in Stadig Macro, over the board's lines: the order of its rows, its summary, and the line under its name
/// where the figure is small.
public struct ShapeFacts: Hashable, Sendable {
    public enum Summary: Hashable, Sendable {
        /// Every score is known, or none has been read yet: what the figure is.
        case whole
        /// Both apps publish, and this many scores are known so far.
        case both(known: Int)
        /// Only Stadig Macro publishes: this many scores come from the food.
        case food(known: Int)
    }

    /// The figure's corners, clockwise from the top, wherever it's drawn: they keep their places whatever is measured, or the same person
    /// would have another shape every week.
    public static let corners: [StatKind] = [.strength, .endurance, .agility, .vitality, .discipline, .physique]

    /// Measured scores first, each group in the board's order; the figure keeps its `corners`.
    public var rows: [StatLine]
    public var summary: Summary
    /// The first scores known, three at most. Empty with none.
    public var headline: [StatLine]

    public init(_ lines: [StatLine], bothApps: Bool) {
        let known = lines.filter { $0.score != nil }
        rows = known + lines.filter { $0.score == nil }
        headline = Array(known.prefix(3))
        if known.count == lines.count || lines.isEmpty {
            summary = .whole
        } else if bothApps {
            summary = .both(known: known.count)
        } else {
            summary = .food(known: known.count)
        }
    }

    /// A score only Stadig Lift can give, with nothing from it: the row says who measures it.
    public static func isLifts(_ line: StatLine, bothApps: Bool) -> Bool { line.sources.isEmpty && line.app == .liftTrack && !bothApps }
}
