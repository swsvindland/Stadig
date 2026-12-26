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
        #expect(profile(183, at: t - 60).adopted(over: own, onboarded: true) == nil)
        #expect(profile(183, at: t - 0.001).adopted(over: own, onboarded: true) == nil)
    }

    /// Two edits of the same millisecond: each app keeping its own would leave them apart until the next one. The file is the one thing
    /// both have, and once it's taken up there's no more to take.
    @Test func ofTwoFromTheSameMomentTheFilesIsTaken() throws {
        let own = profile(180, at: t)
        let taken = try #require(profile(183, at: t).adopted(over: own, onboarded: true))
        #expect(taken.heightCm == 183)
        #expect(profile(183, at: t).adopted(over: taken, onboarded: true) == nil)
        #expect(profile(183, at: t).adopted(over: own, onboarded: false) == nil)
    }

    /// An app asks at every read, and saves what it takes up.
    @Test func itsOwnWithADateRoundedIsNoOther() {
        var own = profile(180, at: t + 0.0004)
        own.createdAt = t - 0.0003
        #expect(profile(180, at: t).adopted(over: own, onboarded: true) == nil)
        #expect(own.adopted(over: profile(180, at: t), onboarded: true) == nil)
    }

    /// The store and the file keep whole milliseconds, so a part of one is the same edit read back.
    @Test func comparedToTheMillisecond() {
        let own = profile(180, at: t + 0.0004)
        #expect(profile(180, at: t).adopted(over: own, onboarded: true) == nil)
        #expect(profile(183, at: t + 0.001).adopted(over: own, onboarded: true)?.heightCm == 183)
        #expect(profile(183, at: t - 0.001).adopted(over: own, onboarded: true) == nil)
    }

    @Test func anEditIsMadeFromTheNewer() {
        let own = profile(180, at: t)
        #expect(SharedProfile.newest(own, shared: profile(183, at: t + 1)).heightCm == 183)
        #expect(SharedProfile.newest(own, shared: profile(183, at: t - 1)).heightCm == 180)
        #expect(SharedProfile.newest(own, shared: profile(183, at: t)).heightCm == 180, "its own on a tie")
        #expect(SharedProfile.newest(own, shared: nil).heightCm == 180)
    }
}
