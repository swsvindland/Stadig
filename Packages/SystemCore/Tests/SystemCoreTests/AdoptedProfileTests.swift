import Foundation
import SystemCore
import Testing

/// When an app takes up the profile the other one shared, and which of the two an edit is made from.
struct AdoptedProfileTests {
    private let t = Date(timeIntervalSince1970: 1_780_000_000)

    private func profile(_ height: Double, at updated: Date) -> SharedProfile {
        SharedProfile(heightCm: height, createdBy: .liftTrack, createdAt: t, updatedAt: updated)
    }

    @Test func onlyOnceSetUp() {
        let shared = profile(183, at: t + 60)
        #expect(shared.adopted(over: profile(180, at: t), onboarded: true) == shared)
        #expect(shared.adopted(over: profile(180, at: t), onboarded: false) == nil)
        #expect(shared.adopted(over: nil, onboarded: true) == nil, "setup reads it itself")
    }

    @Test func onlyANewerOne() {
        let own = profile(180, at: t)
        #expect(profile(183, at: t).adopted(over: own, onboarded: true) == nil)
        #expect(profile(183, at: t - 60).adopted(over: own, onboarded: true) == nil)
    }

    /// The store and the file keep whole milliseconds, so a part of one is the same edit read back.
    @Test func comparedToTheMillisecond() {
        let own = profile(180, at: t)
        #expect(profile(183, at: t + 0.0004).adopted(over: own, onboarded: true) == nil)
        #expect(profile(183, at: t + 0.001).adopted(over: own, onboarded: true)?.heightCm == 183)
    }

    @Test func anEditIsMadeFromTheNewer() {
        let own = profile(180, at: t)
        #expect(SharedProfile.newest(own, shared: profile(183, at: t + 1)).heightCm == 183)
        #expect(SharedProfile.newest(own, shared: profile(183, at: t - 1)).heightCm == 180)
        #expect(SharedProfile.newest(own, shared: profile(183, at: t)).heightCm == 180, "its own on a tie")
        #expect(SharedProfile.newest(own, shared: nil).heightCm == 180)
    }
}
