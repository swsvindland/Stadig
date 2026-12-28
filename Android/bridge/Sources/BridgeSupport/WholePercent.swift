import SystemCore

extension Int {
    /// `share` as a whole percent, a half going to the even one, as iOS's `Format.percent` writes it in both apps. The product of a share and
    /// 100 can fall just short of the half it is (0.575), so what's past the ninth decimal is taken for noise first.
    package init(percent share: Double) { self.init(whole: ((share * 1e9).rounded() / 1e7).rounded(.toNearestOrEven)) }
}
