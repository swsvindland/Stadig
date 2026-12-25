import Foundation
import SystemCore
import Testing

@testable import SystemRecords

/// Stadig Lift and Stadig Macro on one Android phone, each with a folder and a store of its own, over many made-up histories: edits in
/// both, readings that fail or are cut off, both reading at once, and a clock that jumps back.
struct TwoFoldersTests {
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

        /// What it hands to the other: its files as they are on disk.
        var served: [(path: String, file: Data)] { SharedExchange.served(by: id).compactMap { path in files.data(at: path).map { (path, $0) } } }

        /// The store keeps the newest, and a copy of the same moment replaces it, as `RecordRules.save` has it.
        mutating func save(_ period: LifeModePeriod) {
            if let stored = periods[period.id], period.updatedAt.wholeMilliseconds < stored.updatedAt.wholeMilliseconds { return }
            periods[period.id] = period
            saves += 1
        }

        /// Both iOS apps' `syncLifeModes` and what each does with the profile, then what it publishes.
        mutating func readShared(_ now: Date) throws {
            let own = Array(periods.values)
            let file = files.read(.lifeModes) ?? []
            let merged = LifeModePeriod.merge([file, own])
            for period in merged where periods[period.id] != period { save(period) }
            if merged != file { try files.write(merged, to: .lifeModes, by: id, now: now, pastTheCopy: true) }

            let shared = files.envelope(.profile)
            if id == .macroTrack, let newer = shared?.payload, newer.updatedAt.wholeMilliseconds > profile.updatedAt.wholeMilliseconds {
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

        init() throws { apps = [try App(.liftTrack, heightCm: 180), try App(.macroTrack, heightCm: 181)] }

        func moment(_ app: Int) -> Date { ms(now, apps[app].clock) }

        /// One app comes to the front: it takes what the other serves, of which `lost` weren't read, and unless it's `cut` off then
        /// reads them. `served` is what the other had when it was asked.
        mutating func read(_ app: Int, served: [(path: String, file: Data)]? = nil, lost: Set<String> = [], cutAfter: Int? = nil) throws {
            let other = apps[1 - app]
            for (count, (path, file)) in (served ?? other.served).enumerated() where !lost.contains(path) {
                if let cutAfter, count >= cutAfter { return }
                _ = try SharedExchange.take(file, at: path, from: other.id, into: apps[app].files, by: apps[app].id, now: moment(app))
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

        func clean() { for app in apps { try? FileManager.default.removeItem(at: app.files.directory) } }
    }

    private static let shared = ["core/profile.json", "core/life-modes.json"]

    @Test(.timeLimit(.minutes(5))) func anyOrderOfEditsSettles() throws {
        var simultaneous = 0
        for seed in 0..<500 {
            var random = Seeded(state: UInt64(seed))
            var phone = try Phone()
            defer { phone.clean() }
            let ids = (0..<4).map { _ in random.uuid() }
            for step in 0..<Int.random(in: 6...24, using: &random) {
                phone.now = ms(phone.now, Int64.random(in: 0...90_000, using: &random))
                let app = Int.random(in: 0...1, using: &random)
                let id = ids[Int.random(in: 0..<ids.count, using: &random)]
                switch Int.random(in: 0..<12, using: &random) {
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
                    phone.apps[app].clock = -Int64.random(in: 0...31_536_000_000, using: &random)
                case 8:
                    // Both at once: each has what the other served before it took anything.
                    let served = phone.apps.map(\.served)
                    try phone.read(app, served: served[1 - app])
                    try phone.read(1 - app, served: served[app])
                case 9:
                    let lost = Set(SharedExchange.served(by: phone.apps[1 - app].id).filter { _ in Bool.random(using: &random) })
                    try phone.read(app, lost: lost)
                case 10:
                    try phone.read(app, cutAfter: Int.random(in: 0...4, using: &random))
                default:
                    try phone.read(app)
                }
            }

            // Both come to the front twice, with nothing edited.
            let first = Int.random(in: 0...1, using: &random)
            for app in [first, 1 - first, first, 1 - first] {
                phone.now = ms(phone.now, 1_000)
                try phone.read(app)
            }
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
            for app in [first, 1 - first] {
                phone.now = ms(phone.now, 1_000)
                try phone.read(app)
            }
            #expect(phone.apps.map { $0.files.allFiles() } == folders, "seed \(seed)")
            #expect(phone.apps.map(\.saves) == saves, "seed \(seed)")
        }
        #expect(simultaneous > 100, "or the hardest case wasn't tried")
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
