import Foundation
import SystemCore
import Testing

@testable import SystemRecords

/// Stadig Lift and Stadig Macro on one Android phone, each with a folder and a store of its own, over many made-up histories: edits in
/// both, readings that fail or are cut off, both reading at once, and a clock that jumps back.
struct TwoFoldersTests {
    /// What else goes wrong in a history.
    enum Trouble: CaseIterable {
        case nothingElse
        /// Clocks jump ahead as well as back, by up to a year.
        case clocksAhead
        /// Files are damaged on disk.
        case damage
        /// One app is updated before the other, and writes schemas that one doesn't know.
        case versionsApart
    }

    /// One of the two apps, as far as what they share goes.
    private struct App {
        let id: AppID
        let files = temporarySharedFiles()
        /// The life modes in its own store.
        var periods: [UUID: LifeModePeriod] = [:]
        var profile: SharedProfile
        /// How far its clock is off.
        var clock: Int64 = 0
        /// How much it has published, which its summary says.
        var published = 0
        var saves = 0

        init(_ id: AppID, heightCm: Double) throws {
            self.id = id
            profile = SharedProfile(heightCm: heightCm, createdBy: id, createdAt: t, updatedAt: t)
            try files.write(profile, to: .profile, by: id, now: t, pastTheCopy: true)
        }

        /// The store keeps the newest, and a copy of the same moment replaces it, as `RecordRules.save` has it.
        mutating func save(_ period: LifeModePeriod) {
            if let stored = periods[period.id], period.updatedAt.wholeMilliseconds < stored.updatedAt.wholeMilliseconds { return }
            periods[period.id] = period
            saves += 1
        }

        /// Both iOS apps' `syncLifeModes` and what each does with the profile, then what it publishes.
        mutating func readShared(_ now: Date) throws {
            let sync = LifeModePeriod.synced(file: files.read(.lifeModes) ?? [], own: Array(periods.values))
            for period in sync.arrived { save(period) }
            if sync.fileIsBehind { try files.write(sync.merged, to: .lifeModes, by: id, now: now, pastTheCopy: true) }

            let shared = files.envelope(.profile)
            if id == .macroTrack, let newer = shared?.payload.adopted(over: profile, onboarded: true) {
                profile = newer
                saves += 1
            }
            if id == .liftTrack, let mended = profile.sharing(over: shared?.payload, writtenBy: shared?.writtenBy, now: now) {
                try files.write(mended, to: .profile, by: id, now: now, pastTheCopy: true)
            }
            try files.writeIfChanged(
                AppSummary(
                    app: id, updated: .distantPast,
                    stats: [StatReading(stat: .discipline, score: Double(published), label: "Good", trend: .onPace, updated: t)]),
                to: .summary(id), by: id, stamp: \.updated, now: now, pastTheCopy: true)
        }
    }

    /// The two, the time, and every edit of a life mode either made.
    private struct Phone {
        var apps: [App]
        var now = t
        var edits: [UUID: [LifeModePeriod]] = [:]
        /// The app that was updated first, until the other is too. Its files say one schema more than the other knows.
        var updated: Int?
        /// Whether any clock has been wrong yet.
        var clocksJumped = false

        init() throws { apps = [try App(.liftTrack, heightCm: 180), try App(.macroTrack, heightCm: 181)] }

        func moment(_ app: Int) -> Date { ms(now, apps[app].clock) }

        /// What an app hands to the other: its files as they are on disk, in the schema of its version.
        func served(by app: Int) throws -> [(path: String, file: Data)] {
            try SharedExchange.served(by: apps[app].id).compactMap { path in
                guard let file = apps[app].files.data(at: path) else { return nil }
                return (path, app == updated && wrote(app, file) ? try TwoFoldersTests.relabelled(file, by: 1) : file)
            }
        }

        private func wrote(_ app: Int, _ file: Data) -> Bool {
            String(decoding: file, as: UTF8.self).contains(#""writtenBy":"\#(apps[app].id.rawValue)""#)
        }

        /// The other app is updated too. What it took of the first one's newer files meanwhile is as good as any now.
        mutating func updateTheOther() throws {
            guard let updated else { return }
            self.updated = nil
            let (path, older) = (SharedKey.summary(apps[updated].id).path, apps[1 - updated].files)
            guard let file = older.data(at: path), let header = EnvelopeHeader.read(file),
                header.schemaVersion > SharedKey.summary(apps[updated].id).schemaVersion
            else { return }
            try older.put(TwoFoldersTests.relabelled(file, by: -1), at: path)
        }

        /// Spoils a file in an app's folder: what's in its envelope, which still says when it was written, or all of it when `whole`.
        ///
        /// Without its envelope an app dates the next one by its clock alone. So that isn't tried once a clock has jumped: a file dated
        /// before the other's copy of the last one waits until the clock is past it, which is known and stands. For the same reason the
        /// app comes to the front right after, while its clock is right.
        mutating func damage(_ app: Int, _ path: String, whole: Bool) throws {
            guard let file = apps[app].files.data(at: path), let header = EnvelopeHeader.read(file) else { return }
            let nonsense = #"{"schemaVersion":\#(header.schemaVersion),"writtenAt":\#(header.writtenAt.wholeMilliseconds),"payload":{"no":"sense"}}"#
            try apps[app].files.put(whole && !clocksJumped ? Data(file.prefix(file.count / 2)) : Data(nonsense.utf8), at: path)
            guard whole, !clocksJumped else { return }
            now = ms(now, 1_000)
            try apps[app].readShared(moment(app))
        }

        /// One app comes to the front: it takes what the other serves, of which `lost` weren't read, and unless it's `cut` off then
        /// reads them. `served` is what the other had when it was asked.
        mutating func read(_ app: Int, served: [(path: String, file: Data)]? = nil, lost: Set<String> = [], cutAfter: Int? = nil) throws {
            for (count, (path, file)) in try (served ?? self.served(by: 1 - app)).enumerated() where !lost.contains(path) {
                if let cutAfter, count >= cutAfter { return }
                _ = try SharedExchange.take(file, at: path, from: apps[1 - app].id, into: apps[app].files, by: apps[app].id, now: moment(app))
            }
            try apps[app].readShared(moment(app))
        }

        /// A life mode made, changed or deleted, stamped past the copy it was changed from.
        mutating func edit(_ app: Int, _ id: UUID, at stamp: Date? = nil, end: Int, delete: Bool = false) throws {
            let copy = apps[app].periods[id]
            let updated = RecordRules.changeStamp(now: stamp ?? moment(app), after: copy?.updatedAt).roundedToMilliseconds
            let start = Day(t, timeZone: .gmt)
            let period = LifeModePeriod(
                id: id, kind: .vacation, start: start, end: start.adding(days: end), createdBy: copy?.createdBy ?? apps[app].id, updatedAt: updated,
                deletedAt: delete ? updated : nil)
            edits[id, default: []].append(period)
            apps[app].save(period)
            try apps[app].readShared(moment(app))
        }

        mutating func editProfile(_ app: Int, _ number: Int) throws {
            // Macro edits the newer of its own and the shared one; Lift its own.
            var profile = apps[app].profile
            if app == 1, let shared = apps[app].files.read(.profile), shared.updatedAt > profile.updatedAt { profile = shared }
            if app == 0 { profile.schedule.minutesPerSession = 30 + number } else { profile.heightCm = Double(150 + number) }
            profile.updatedAt = RecordRules.changeStamp(now: moment(app), after: profile.updatedAt).roundedToMilliseconds
            apps[app].profile = profile
            try apps[app].files.write(profile, to: .profile, by: apps[app].id, now: moment(app), pastTheCopy: true)
        }

        /// Both come to the front in turn, `first` first, with nothing edited.
        mutating func settle(first: Int, times: Int) throws {
            for _ in 0..<times {
                for app in [first, 1 - first] {
                    now = ms(now, 1_000)
                    try read(app)
                }
            }
        }

        func clean() { for app in apps { try? FileManager.default.removeItem(at: app.files.directory) } }
    }

    private static let shared = ["core/profile.json", "core/life-modes.json"]

    /// A file in another schema than it was written in, with the same in it.
    private static func relabelled(_ file: Data, by versions: Int) throws -> Data {
        let schema = try #require(EnvelopeHeader.read(file)).schemaVersion
        let words = String(decoding: file, as: UTF8.self)
        let relabelled = words.replacing(#""schemaVersion":\#(schema)"#, with: #""schemaVersion":\#(schema + versions)"#)
        try #require(relabelled != words)
        return Data(relabelled.utf8)
    }

    @Test(.timeLimit(.minutes(5)), arguments: Trouble.allCases) func anyOrderOfEditsSettles(_ trouble: Trouble) throws {
        var (simultaneous, troubles) = (0, 0)
        let year: Int64 = 31_536_000_000
        for seed in 0..<(trouble == .nothingElse ? 500 : 250) {
            var random = Seeded(state: UInt64(seed))
            var phone = try Phone()
            defer { phone.clean() }
            let ids = (0..<4).map { _ in random.uuid() }
            for step in 0..<Int.random(in: 6...24, using: &random) {
                phone.now = ms(phone.now, Int64.random(in: 0...90_000, using: &random))
                let app = Int.random(in: 0...1, using: &random)
                let id = ids[Int.random(in: 0..<ids.count, using: &random)]
                switch Int.random(in: 0..<(trouble == .damage || trouble == .versionsApart ? 15 : 12), using: &random) {
                case 0...2:
                    try phone.edit(app, id, end: step)
                case 3:
                    if phone.apps[app].periods[id] != nil { try phone.edit(app, id, end: step, delete: true) }
                case 4:
                    // The same period in both, in the same millisecond, before either has read the other.
                    simultaneous += 1
                    let stamp = ms(phone.now, 1_000_000_000)
                    try phone.edit(app, id, at: stamp, end: step)
                    try phone.edit(1 - app, id, at: stamp, end: step + 40)
                case 5:
                    try phone.editProfile(app, step)
                case 6:
                    phone.apps[app].published += 1
                    try phone.apps[app].readShared(phone.moment(app))
                case 7:
                    phone.clocksJumped = true
                    phone.apps[app].clock =
                        trouble == .clocksAhead ? .random(in: -year...year, using: &random) : -.random(in: 0...year, using: &random)
                    if phone.apps[app].clock > 86_400_000 { troubles += 1 }
                case 8:
                    // Both at once: each has what the other served before it took anything.
                    let served = [try phone.served(by: 0), try phone.served(by: 1)]
                    try phone.read(app, served: served[1 - app])
                    try phone.read(1 - app, served: served[app])
                case 9:
                    let lost = Set(SharedExchange.served(by: phone.apps[1 - app].id).filter { _ in Bool.random(using: &random) })
                    try phone.read(app, lost: lost)
                case 10:
                    try phone.read(app, cutAfter: Int.random(in: 0...4, using: &random))
                case 12... where trouble == .damage:
                    troubles += 1
                    let paths = phone.apps[app].files.allFiles().keys.sorted()
                    let path = paths[Int.random(in: 0..<paths.count, using: &random)]
                    try phone.damage(app, path, whole: Bool.random(using: &random))
                case 12...:
                    troubles += 1
                    if phone.updated == nil { phone.updated = app } else { try phone.updateTheOther() }
                default:
                    try phone.read(app)
                }
            }

            let first = Int.random(in: 0...1, using: &random)
            if let updated = phone.updated {
                try phone.settle(first: first, times: 2)
                try whileApart(phone, updated, "seed \(seed)")
                let before = phone.apps.map { $0.files.allFiles() }
                try phone.settle(first: first, times: 1)
                #expect(phone.apps.map { $0.files.allFiles() } == before, "apart, seed \(seed)")
                try phone.updateTheOther()
            }
            try phone.settle(first: first, times: 2)
            let folders = phone.apps.map { $0.files.allFiles() }
            for path in Self.shared { #expect(folders[0][path] == folders[1][path], "\(path), seed \(seed)") }
            for app in phone.apps {
                #expect(folders[0]["apps/\(app.id.rawValue)/summary.json"] == folders[1]["apps/\(app.id.rawValue)/summary.json"], "seed \(seed)")
            }

            // Every period is as its last edit left it, in the file and in both stores: none lost, and none back that was deleted.
            let file = Dictionary(uniqueKeysWithValues: (phone.apps[0].files.read(.lifeModes) ?? []).map { ($0.id, $0) })
            #expect(Set(file.keys) == Set(phone.edits.keys), "seed \(seed)")
            for (id, edits) in phone.edits {
                let last = try #require(edits.map(\.updatedAt).max())
                let candidates = edits.filter { $0.updatedAt == last }
                let deleted = candidates.contains(where: \.isDeleted)
                #expect(candidates.contains { $0 == file[id] && $0.isDeleted == deleted }, "seed \(seed)")
                for app in phone.apps { #expect(app.periods[id] == file[id], "\(app.id), seed \(seed)") }
            }
            #expect(phone.apps[0].files.read(.profile)?.schedule == phone.apps[0].profile.schedule, "Lift's training days stand, seed \(seed)")

            // A third time writes nothing, in a folder or in a store.
            let saves = phone.apps.map(\.saves)
            try phone.settle(first: first, times: 1)
            #expect(phone.apps.map { $0.files.allFiles() } == folders, "seed \(seed)")
            #expect(phone.apps.map(\.saves) == saves, "seed \(seed)")
        }
        #expect(simultaneous > 100, "or the hardest case wasn't tried")
        #expect(trouble == .nothingElse || troubles > 100, "nor what this is about: \(troubles)")
    }

    /// While one app is the newer, the two may differ over what both write. It has every edit that either made, and each
    /// has the other's summary, which the older can't read.
    private func whileApart(_ phone: Phone, _ updated: Int, _ seed: Comment) throws {
        let (newer, older) = (phone.apps[updated], phone.apps[1 - updated])
        let periods = Dictionary(uniqueKeysWithValues: (newer.files.read(.lifeModes) ?? []).map { ($0.id, $0.updatedAt) })
        #expect(periods == phone.edits.compactMapValues { $0.map(\.updatedAt).max() }, seed)
        for (app, other) in [(updated, older), (1 - updated, newer)] {
            let path = SharedKey.summary(phone.apps[app].id).path
            let served = try phone.served(by: app).first { $0.path == path }?.file
            #expect(served == other.files.data(at: path), seed)
        }
        #expect(older.files.read(.summary(newer.id)) == nil, seed)
    }

    /// The same histories every time, on every platform.
    private struct Seeded: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
        mutating func uuid() -> UUID {
            var bytes = UUID().uuid
            withUnsafeMutableBytes(of: &bytes) { for index in $0.indices { $0[index] = UInt8.random(in: 0...255, using: &self) } }
            return UUID(uuid: bytes)
        }
    }
}
