import Foundation
import SystemCore
import Testing

@testable import SystemStore

/// Two devices: each its own shared container, both mirroring one family database (CloudKit's, as
/// far as each device can tell).
@MainActor
struct FamilySyncTests {
    let family = memoryStore()

    func device() -> FamilySync {
        FamilySync(shared: temporarySharedContainer(), store: family)
    }

    func profile(goals: [OutcomeGoal], at date: Date) -> SharedProfile {
        SharedProfile(goals: goals, createdBy: .liftTrack, createdAt: t0, updatedAt: date)
    }

    /// Writes a file as an app would, with the envelope's `writtenAt` set to `date`.
    func write<T>(_ value: T, to key: SharedKey<T>, by app: AppID, at date: Date, in shared: SharedContainer) throws {
        let envelope = SharedEnvelope(schemaVersion: key.schemaVersion, writtenBy: app, writtenAt: date, payload: value)
        let url = shared.directory.appending(path: key.path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try SystemJSON.encoder().encode(envelope).write(to: url)
    }

    @Test func aFileWrittenOnOneDeviceReachesAnother() throws {
        let phone = device()
        let mac = device()
        try phone.shared.write(profile(goals: [.stronger], at: t0), to: .profile, by: .liftTrack)
        #expect(phone.push() == 1)
        #expect(mac.pull() == 1)
        #expect(mac.shared.read(.profile) == phone.shared.read(.profile))
        #expect(mac.shared.allFiles() == phone.shared.allFiles())
        // The copy that came down is already the database's: nothing goes back up.
        #expect(mac.push() == 0)
    }

    @Test func theNewerCopyWinsInBothDirections() throws {
        let phone = device()
        let mac = device()
        try write(profile(goals: [.stronger], at: t0), to: .profile, by: .liftTrack, at: t0, in: phone.shared)
        phone.push()
        // The Mac's own copy is newer: it stays, and it's the one that goes up.
        try write(profile(goals: [.leaner], at: t0), to: .profile, by: .macroTrack, at: t0 + 60, in: mac.shared)
        #expect(mac.pull() == 0)
        #expect(mac.shared.read(.profile)?.goals == [.leaner])
        #expect(mac.push() == 1)
        #expect(phone.pull() == 1)
        #expect(phone.shared.read(.profile)?.goals == [.leaner])
        // An older copy on the phone doesn't go up over it.
        try write(profile(goals: [.healthier], at: t0), to: .profile, by: .liftTrack, at: t0 + 30, in: phone.shared)
        #expect(phone.push() == 0)
        #expect(phone.pull() == 1)
        #expect(phone.shared.read(.profile)?.goals == [.leaner])
    }

    /// `write`, for a stamp the app can't write: milliseconds no date can be, which only a damaged or hand-edited file says.
    private func write(_ goals: [OutcomeGoal], damagedAt milliseconds: Double, in shared: SharedContainer) throws {
        try write(profile(goals: goals, at: t0), to: .profile, by: .liftTrack, at: t0, in: shared)
        let url = shared.directory.appending(path: SharedKey<SharedProfile>.profile.path)
        let text = try String(contentsOf: url, encoding: .utf8)
        let stamp = "\"writtenAt\":\(t0.wholeMilliseconds)"
        #expect(text.contains(stamp))
        try Data(text.replacingOccurrences(of: stamp, with: "\"writtenAt\":\(milliseconds)").utf8).write(to: url)
    }

    @Test(arguments: [1e300, -1e300]) func aFileWithADamagedDateIsReplacedByAnotherDevicesRealOne(milliseconds: Double) throws {
        let phone = device()
        let mac = device()
        try write([.stronger], damagedAt: milliseconds, in: phone.shared)
        #expect(phone.push() == 1, "it's all the family has")
        #expect(phone.push() == 0, "and it goes up once")
        // The Mac's own copy stays, goes up over it, and comes down to the phone.
        try write(profile(goals: [.leaner], at: t0), to: .profile, by: .macroTrack, at: t0, in: mac.shared)
        #expect(mac.pull() == 0)
        #expect(mac.shared.read(.profile)?.goals == [.leaner])
        #expect(mac.push() == 1)
        #expect(phone.push() == 0)
        #expect(phone.pull() == 1)
        #expect(phone.shared.read(.profile)?.goals == [.leaner])
    }

    @Test func twoFilesWithDamagedDatesEndTheSameOnBothDevices() throws {
        for order in [[0, 1], [1, 0]] {
            let family = memoryStore()
            let devices = (0..<2).map { _ in FamilySync(shared: temporarySharedContainer(), store: family) }
            for (device, (goal, stamp)) in zip(devices, [(OutcomeGoal.stronger, 1e300), (.leaner, -1e300)]) {
                try write([goal], damagedAt: stamp, in: device.shared)
            }
            // Each uploaded its own before hearing of the other's, so the database has a row from each.
            for index in order {
                let shared = devices[index].shared
                let record = SharedFileRecord(
                    path: "core/profile.json", contents: try #require(shared.allFiles()["core/profile.json"]),
                    updatedAt: Date(timeIntervalSince1970: 0))
                family.insertRawRow(
                    kind: SharedFileRecord.kind, uuid: record.id, updatedAt: record.updatedAt, schemaVersion: SharedFileRecord.schemaVersion,
                    payload: try SystemJSON.encoder().encode(record))
            }
            #expect(devices.map { $0.pull() }.reduce(0, +) == 1, "one takes the other's")
            let files = devices.map { $0.shared.allFiles() }
            #expect(files[0] == files[1] && files[0].count == 1)
            #expect(devices.allSatisfy { $0.push() == 0 && $0.pull() == 0 }, "and there it stays")
        }
    }

    @Test func aFileAtANewerSchemaIsNeverReplaced() throws {
        let phone = device()
        let mac = device()
        try write(profile(goals: [.stronger], at: t0), to: .profile, by: .liftTrack, at: t0 + 60, in: phone.shared)
        phone.push()
        // The Mac runs a newer app version that wrote the profile at a schema this one doesn't know.
        let newer = SharedKey<SharedProfile>(path: "core/profile.json", schemaVersion: SharedProfile.schemaVersion + 1)
        try write(profile(goals: [.leaner], at: t0), to: newer, by: .macroTrack, at: t0, in: mac.shared)
        #expect(mac.pull() == 0)
        #expect(mac.shared.envelope(newer)?.schemaVersion == SharedProfile.schemaVersion + 1)
    }

    @Test func aBadPathFromTheDatabaseIsSkippedAndTheRestStillComeDown() throws {
        let mac = device()
        let good = try SystemJSON.encoder().encode(
            SharedEnvelope(
                schemaVersion: 1, writtenBy: .liftTrack, writtenAt: t0,
                payload: SystemCalendar(currentBlock: nil, deloads: [], checkIns: [], updated: t0, publishedBy: .liftTrack)))
        family.save([
            SharedFileRecord(path: "../outside.json", contents: good, updatedAt: t0),
            SharedFileRecord(path: "core/calendar.json", contents: good, updatedAt: t0),
        ])
        #expect(mac.pull() == 1)
        #expect(Set(mac.shared.allFiles().keys) == ["core/calendar.json"])
    }

    @Test func onlyEnvelopesGoUp() throws {
        let phone = device()
        let stray = phone.shared.directory.appending(path: "notes/readme.txt")
        try FileManager.default.createDirectory(at: stray.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("not an envelope".utf8).write(to: stray)
        #expect(phone.push() == 0)
        #expect(family.all(SharedFileRecord.self).isEmpty)
    }

    @Test func eachPathIsOneRecordWhoeverUploadsIt() throws {
        let lift = device()
        let macro = device()
        try write(profile(goals: [.stronger], at: t0), to: .profile, by: .liftTrack, at: t0, in: lift.shared)
        try write(profile(goals: [.stronger], at: t0), to: .profile, by: .macroTrack, at: t0 + 1, in: macro.shared)
        lift.push()
        macro.push()
        #expect(family.all(SharedFileRecord.self).count == 1)
        // As the family's database has them: another word or another id, and every file would be there twice.
        #expect(SharedFileRecord.kind == "shared-file")
        #expect(SharedFileRecord.id(for: "core/profile.json").uuidString == "9946A8CD-1300-5FFC-8CA3-D5F92A0CE78A")
        #expect(SharedFileRecord.id(for: "core/calendar.json").uuidString == "7C1F11ED-94A7-52BF-B98C-03DBCB9111D3")
    }

    @Test func startingUpBringsDownWhatsThereAndSendsUpWhatsNew() throws {
        let phone = device()
        try phone.shared.write(
            SystemCalendar(currentBlock: nil, deloads: [], checkIns: [], updated: t0, publishedBy: .liftTrack), to: .calendar, by: .liftTrack)
        phone.push()
        // A device whose disk has a file the database lacks, starting after the phone's upload.
        let shared = temporarySharedContainer()
        try shared.write(profile(goals: [.leaner], at: t0), to: .profile, by: .macroTrack)
        let ipad = FamilySync(shared: shared, store: family)
        #expect(Set(ipad.shared.allFiles().keys) == ["core/calendar.json", "core/profile.json"])
        #expect(Set(family.all(SharedFileRecord.self).map(\.path)) == ["core/calendar.json", "core/profile.json"])
    }
}
