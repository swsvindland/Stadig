import SystemCore

/// Which set this is, counted apart for warm-ups and for the rest, as the Watch numbers them.
public struct SetPosition: Equatable, Sendable {
    public var isWarmup: Bool
    /// 1-based within its group.
    public var number: Int
    public var count: Int

    public init(isWarmup: Bool, number: Int, count: Int) {
        self.isWarmup = isWarmup
        self.number = number
        self.count = count
    }

    /// Every kind but a warm-up counts as work.
    public init(_ index: Int, in sets: [LiveSet]) {
        let warmup = sets[index].prescription.kind == .warmup
        let group = sets.indices.filter { (sets[$0].prescription.kind == .warmup) == warmup }
        self.init(isWarmup: warmup, number: (group.firstIndex(of: index) ?? 0) + 1, count: group.count)
    }
}
