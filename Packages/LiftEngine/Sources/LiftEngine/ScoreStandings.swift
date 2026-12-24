import SystemCore

/// The six scores as Your shape shows them and how far each has moved, worked out once for the lines it's
/// made from: what Today, Progress and Body read.
public struct ScoreStandings: Hashable, Sendable {
    /// This app's scores, fresh, with Stadig Macro's once it's set up too (`StatsBoard`), so both apps give
    /// the same numbers.
    public private(set) var lines: [StatLine]
    /// Your shape as it stood when the look-back began (`StatsBoard.earlier`), for its dashed outline.
    public private(set) var earlier: EarlierShape?
    /// How far Physique has moved over the look-back ("+3 since August"), for Body.
    public private(set) var physiqueChange: ScoreChange?
    /// How far each score has moved over the year ("+12 this year", or since the readings began),
    /// for Progress's Year. The month's is each line's own `change`.
    private var yearChanges: [StatKind: ScoreChange]

    public init(lines: [StatLine], today: Day) {
        self.lines = lines
        earlier = StatsBoard.earlier(lines, today: today)
        physiqueChange = lines.first { $0.stat == .physique }?.change(over: StatsBoard.lookBack(today: today), today: today)
        yearChanges = Self.changes(lines) { $0.change(over: .year, today: today) }
    }

    /// How far each score has moved over Progress's range, by stat: nothing for one with nothing to
    /// measure from.
    public func changes(over range: ProgressRange) -> [StatKind: ScoreChange] {
        switch range {
        case .month: Self.changes(lines) { $0.change }
        case .year: yearChanges
        }
    }

    private static func changes(_ lines: [StatLine], _ change: (StatLine) -> ScoreChange?) -> [StatKind: ScoreChange] {
        Dictionary(lines.compactMap { line in change(line).map { (line.stat, $0) } }, uniquingKeysWith: { first, _ in first })
    }
}
