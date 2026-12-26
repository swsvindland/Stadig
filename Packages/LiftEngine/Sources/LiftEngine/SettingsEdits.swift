import SystemCore

/// A settings screen's copy of a stored record (the profile, the gym), with the record it started
/// from, so leaving saves only what changed in this visit (`SharedProfile.applying(_:from:)`,
/// `Gym.applying(_:from:)`). It catches up with the stored record whenever nothing here is waiting to
/// be saved: a pane of the Mac's Settings window stays alive between visits, and would otherwise go on
/// editing, and write back, the copy it first opened with.
public struct EditedCopy<Record: Equatable>: Equatable {
    public var value: Record
    public private(set) var original: Record

    public init(_ record: Record) {
        value = record
        original = record
    }

    /// A copy under way, from its two halves: Android's page holds them between calls.
    public init(value: Record, original: Record) {
        self.value = value
        self.original = original
    }

    /// Something changed here that isn't saved yet.
    public var isPending: Bool { value != original }

    /// The stored record as it is now, synced in or saved elsewhere: taken unless something here is
    /// waiting to be saved, which the save then puts onto it field by field.
    public mutating func catchUp(to latest: Record?) {
        guard !isPending, let latest else { return }
        value = latest
        original = latest
    }

    /// The stored record as it is now, for a copy that can be older than a save made from it: Android makes a page again from what it held
    /// as the system ended the app, and the save went in after that. It's taken as soon as it has everything that was changed here,
    /// which the record's `applying` says. Gone on with from the older one, a change taken back would count as none, and what was saved
    /// would stay.
    public mutating func catchUp(to latest: Record, applying: (_ edited: Record, _ original: Record) -> Record) {
        if applying(value, original) == latest { self = EditedCopy(latest) }
    }

    /// The record as just saved from here: the starting point for whatever changes next.
    public mutating func saved(_ record: Record) {
        value = record
        original = record
    }
}

extension EditedCopy: Sendable where Record: Sendable {}

extension SharedProfile {
    /// What a settings screen changed, from `original` (the copy it opened with) to `edited`, made on
    /// this profile, the latest copy, field by field: a field left alone there keeps whatever synced in
    /// meanwhile, here or from another app. The outside activities go as one list.
    public func applying(_ edited: SharedProfile, from original: SharedProfile) -> SharedProfile {
        var latest = self
        func take<T: Equatable>(_ field: WritableKeyPath<SharedProfile, T>) {
            if edited[keyPath: field] != original[keyPath: field] { latest[keyPath: field] = edited[keyPath: field] }
        }
        take(\.goals)
        take(\.schedule.daysPerWeek)
        take(\.schedule.minutesPerSession)
        take(\.schedule.preferredDays)
        take(\.experience)
        take(\.recurring)
        take(\.sex)
        take(\.birthYear)
        take(\.heightCm)
        take(\.units.weight)
        take(\.units.length)
        return latest
    }
}

extension LiftSettings {
    /// The proportion targets Settings shows: the chosen set, or the one for the person's standards.
    public func shownProportions(for sex: BiologicalSex) -> ProportionTargets { proportionTargets ?? .standard(for: sex) }
}
