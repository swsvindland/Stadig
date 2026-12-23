import SystemCore

/// Which set this is, counted apart for warm-ups, for the work and for fast sets, as the Watch numbers them.
public struct SetPosition: Equatable, Sendable {
    public var isWarmup: Bool
    /// A strength block's fast set (`SetKind.fast`), which is neither.
    public var isFast: Bool
    /// 1-based within its group.
    public var number: Int
    public var count: Int

    public init(isWarmup: Bool, isFast: Bool = false, number: Int, count: Int) {
        self.isWarmup = isWarmup
        self.isFast = isFast
        self.number = number
        self.count = count
    }

    /// "Warm-up 1 of 2", "Set 2 of 3", "Fast 1 of 2".
    public var title: String { "\(isWarmup ? "Warm-up" : isFast ? "Fast" : "Set") \(number) of \(count)" }

    /// The set's badge in a list: "W1", "2", "F1".
    public var badge: String { "\(isWarmup ? "W" : isFast ? "F" : "")\(number)" }

    /// Every kind but a warm-up and a fast set counts as work.
    public init(_ index: Int, in sets: [LiveSet]) {
        let kind = sets[index].prescription.kind
        let group = Self.group(of: index, in: sets)
        self.init(isWarmup: kind == .warmup, isFast: kind == .fast, number: (group.firstIndex(of: index) ?? 0) + 1, count: group.count)
    }

    /// The sets counted with this one: the warm-ups, the work or the fast sets.
    public static func group(of index: Int, in sets: [LiveSet]) -> [Int] {
        sets.indices.filter { sets[$0].prescription.kind.isNumbered(with: sets[index].prescription.kind) }
    }
}

extension SetKind {
    /// Whether two sets share a count: every kind of work does, and warm-ups and fast sets each have their own.
    func isNumbered(with other: SetKind) -> Bool { countsAsWork ? other.countsAsWork : self == other }
}
