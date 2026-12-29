import SystemCore

extension Int {
    /// `share` as a whole percent, a half going to the even one, as iOS's `Format.percent` does in both apps. The product of a share and 100
    /// can fall just short of the half it is (0.575), so what's past the ninth decimal is taken for noise first.
    ///
    /// The iPhone's can be one off from it where the share itself comes out a hair from a half: 5.225 µg of 55 is 9.5%, which is 10 here, and
    /// there, as 0.09499999999999999, 9.
    package init(percent share: Double) { self.init(whole: ((share * 1e9).rounded() / 1e7).rounded(.toNearestOrEven)) }
}
