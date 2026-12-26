import Foundation
import SystemCore
import Testing

@testable import SystemRecords

/// The shared files in a folder with no App Group and no file coordination: what Android's apps have. `SharedContainerTests` in
/// SystemStore holds the same rules through the container.
struct SharedFilesTests {
    struct Note: Codable, Equatable, Sendable { var text: String }

    static let note = SharedKey<Note>(path: "test/note.json", schemaVersion: 2)

    /// The problems a folder's owner heard of, in order.
    final class Heard: @unchecked Sendable {
        private let lock = NSLock()
        private var all: [SharedFileProblem] = []
        func hear(_ problem: SharedFileProblem) { lock.withLock { all.append(problem) } }
        var problems: [SharedFileProblem] { lock.withLock { all } }
    }

    /// What was done to a file, in order.
    final class Steps: @unchecked Sendable {
        private let lock = NSLock()
        private var steps: [String] = []
        func add(_ step: String) { lock.withLock { steps.append(step) } }
        var all: [String] { lock.withLock { steps } }
    }

    private func folder(_ heard: Heard = Heard()) -> SharedFiles { temporarySharedFiles { heard.hear($0) } }

    private func bytes(_ files: SharedFiles, _ path: String) -> Data? { files.allFiles()[path] }

    @Test func readsWhatItWrote() throws {
        let files = folder()
        defer { try? FileManager.default.removeItem(at: files.directory) }
        #expect(files.read(.profile) == nil)
        #expect(files.allFiles().isEmpty)
        let profile = SharedProfile(createdBy: .liftTrack, createdAt: t, updatedAt: t)
        try files.write(profile, to: .profile, by: .liftTrack, now: t, pastTheCopy: true)
        try files.write(Note(text: "Rest"), to: Self.note, by: .macroTrack, now: ms(t, 5), pastTheCopy: true)
        #expect(files.read(.profile) == profile)
        let envelope = try #require(files.envelope(Self.note))
        #expect(envelope.payload == Note(text: "Rest"))
        #expect(envelope.schemaVersion == 2 && envelope.writtenBy == .macroTrack && envelope.writtenAt == ms(t, 5))
        #expect(Set(files.allFiles().keys) == ["core/profile.json", "test/note.json"])
        #expect(try files.remove(Self.note))
        #expect(try !files.remove(Self.note))
        #expect(files.read(Self.note) == nil)
    }

    @Test func aNewerSchemaIsNeitherReadNorWrittenOver() throws {
        let heard = Heard()
        let files = folder(heard)
        defer { try? FileManager.default.removeItem(at: files.directory) }
        let newer = SharedKey<Note>(path: Self.note.path, schemaVersion: 3)
        try files.write(Note(text: "From the future"), to: newer, by: .macroTrack, now: t, pastTheCopy: false)
        let before = bytes(files, Self.note.path)
        #expect(files.read(Self.note) == nil)
        #expect(heard.problems == [.newerSchema(path: "test/note.json", onDisk: 3, known: 2)])
        for pastTheCopy in [true, false] {
            #expect(throws: SystemStoreError.newerSharedSchema(path: "test/note.json", onDisk: 3, known: 2)) {
                try files.write(Note(text: "Mine"), to: Self.note, by: .liftTrack, now: ms(t, 60_000), pastTheCopy: pastTheCopy)
            }
        }
        #expect(bytes(files, Self.note.path) == before)
    }

    /// The owner of the folder logs what it hears, and a log has nothing of what a file holds.
    @Test func whatDoesntDecodeIsSaidWithoutQuotingIt() throws {
        let heard = Heard()
        let files = folder(heard)
        defer { try? FileManager.default.removeItem(at: files.directory) }
        let file = #"{"schemaVersion": 2, "writtenBy": "macroTrack", "writtenAt": 0, "payload": {"text": 71.4}}"#
        #expect(try files.merge([Self.note.path: Data(file.utf8)]) == 1)
        #expect(files.read(Self.note) == nil)
        #expect(heard.problems == [.unreadable(path: "test/note.json", kind: "typeMismatch(String) at payload.text")])
    }

    @Test func anUnchangedValueIsntWritten() throws {
        let files = folder()
        defer { try? FileManager.default.removeItem(at: files.directory) }
        func publish(_ stats: [StatReading], at now: Date) throws -> Bool {
            try files.writeIfChanged(
                AppSummary(app: .liftTrack, updated: .distantPast, stats: stats), to: .summary(.liftTrack), by: .liftTrack, stamp: \.updated,
                now: now,
                pastTheCopy: true)
        }
        let strength = StatReading(stat: .strength, score: 50, label: "Intermediate", trend: .onPace, updated: t)
        #expect(try publish([strength], at: t))
        let first = bytes(files, "apps/liftTrack/summary.json")
        #expect(try !publish([strength], at: ms(t, 60_000)))
        #expect(bytes(files, "apps/liftTrack/summary.json") == first)
        #expect(files.read(.summary(.liftTrack))?.updated == t)
        #expect(try publish([], at: ms(t, 120_000)))
        #expect(files.read(.summary(.liftTrack))?.updated == ms(t, 120_000))
    }

    /// Between a person's devices the later file wins, so it's dated when it's written and not when its app began to look at what's there.
    @Test func theClockIsReadAtTheWrite() throws {
        let steps = Steps()
        let access = SharedFileAccess(
            read: { url in
                steps.add("read")
                return try? Data(contentsOf: url)
            },
            change: { url, _, body in
                steps.add("write")
                try body(url)
            })
        let files = SharedFiles(directory: folder().directory, access: access) { _ in }
        defer { try? FileManager.default.removeItem(at: files.directory) }
        func publish(_ text: String) throws -> Bool {
            try files.writeIfChanged(
                Note(text: text), to: Self.note, by: .liftTrack, now: t,
                writtenAt: {
                    steps.add("clock")
                    return ms(t, 5)
                }, pastTheCopy: false, carryOver: { _, _ in }, stamp: { _, _ in })
        }
        #expect(try publish("Rest"))
        #expect(steps.all == ["read", "clock", "write"])
        #expect(files.envelope(Self.note)?.writtenAt == ms(t, 5))
        #expect(try !publish("Rest"))
        #expect(steps.all == ["read", "clock", "write", "read", "read"], "nothing was written, so nothing was dated")
    }

    /// Where each app has a folder of its own the later date decides, so a clock that was wrong mustn't.
    @Test func aStampGoesPastTheCopy() throws {
        let files = folder()
        defer { try? FileManager.default.removeItem(at: files.directory) }
        func write(_ text: String, at now: Date, pastTheCopy: Bool = true) throws -> Date? {
            try files.write(Note(text: text), to: Self.note, by: .liftTrack, now: now, pastTheCopy: pastTheCopy)
            return files.envelope(Self.note)?.writtenAt
        }
        #expect(try write("Now", at: t) == t, "nothing to go past")
        #expect(try write("A year back", at: ms(t, -31_536_000_000)) == ms(t, 1))
        #expect(try write("The same moment", at: ms(t, 1)) == ms(t, 2))
        #expect(try write("Later", at: ms(t, 60_000)) == ms(t, 60_000), "no further than now where that's later")

        let year2200 = Date(wholeMilliseconds: 7_258_118_400_000)
        #expect(try write("A clock far ahead", at: year2200) == year2200)
        #expect(try write("And put right", at: t) == ms(year2200, 1))

        // A date no file can hold is the oldest there is, so there's nothing to go past.
        let damaged = #"{"schemaVersion": 2, "writtenBy": "liftTrack", "writtenAt": 1e300, "payload": {"text": "Damaged"}}"#
        try files.put(Data(damaged.utf8), at: Self.note.path)
        #expect(try write("After it", at: t) == t)

        // iOS has one folder for both apps and dates a file by the clock alone, as it always has.
        #expect(try write("By the clock", at: ms(t, -60_000), pastTheCopy: false) == ms(t, -60_000))
    }

    @Test func aPathOutOfTheFolderIsRefused() throws {
        let files = folder()
        defer { try? FileManager.default.removeItem(at: files.directory) }
        for path in ["", "/etc/hosts", "../escape.json", "a//b.json", "./a.json", "a/../../b.json", "a\\b.json"] {
            #expect(throws: SystemStoreError.invalidPath(path)) { try files.validate(paths: ["ok.json", path]) }
            #expect(throws: SystemStoreError.invalidPath(path)) { try files.merge(["ok.json": Data("{}".utf8), path: Data("{}".utf8)]) }
        }
        #expect(files.allFiles().isEmpty, "a merge with one such path writes none of the others")
    }

    /// Only somebody's own doing gives a backup one of these. The records would go in and the file never, however often it's restored; and
    /// with a file by a folder's name, or a folder by a file's, the apps couldn't write their own any more.
    @Test func aPathThatCouldNeverBeWrittenIsRefused() throws {
        let files = folder()
        defer { try? FileManager.default.removeItem(at: files.directory) }
        let long = String(repeating: "a", count: 256)
        let paths = [
            long, "core/\(long)", "\(long)/a.json", String(repeating: "å", count: 128), "core", "apps", "apps/macroTrack", "apps/liftTrack",
            "core/profile.json/a.json", "apps/macroTrack/nutrition.json/a/b.json",
        ]
        for path in paths {
            #expect(throws: SystemStoreError.invalidPath(path)) { try files.validate(paths: ["ok.json", path]) }
            #expect(throws: SystemStoreError.invalidPath(path)) { try files.merge(["ok.json": Data("{}".utf8), path: Data("{}".utf8)]) }
        }
        #expect(files.allFiles().isEmpty)

        let fine = [
            String(repeating: "a", count: 255), "core/\(String(repeating: "å", count: 127))", "cores", "core/profile", "core/profile.json.old",
            "apps/hub/summary.json", "apps/macroTrack/other.json",
        ]
        try files.validate(paths: fine)
        #expect(try files.merge(Dictionary(uniqueKeysWithValues: fine.map { ($0, Data("{}".utf8)) })) == fine.count)
        #expect(Set(files.allFiles().keys) == Set(fine))
        try files.write(SharedProfile(createdBy: .liftTrack, createdAt: t, updatedAt: t), to: .profile, by: .liftTrack, now: t, pastTheCopy: false)
    }

    /// A new file takes the old one's place when it's whole: one that was being read stays whole for its reader, and what a write that was
    /// cut off left beside it is no shared file.
    @Test func aWriteCutOffLeavesTheOldFile() throws {
        let files = folder()
        defer { try? FileManager.default.removeItem(at: files.directory) }
        let long = Note(text: String(repeating: "Rest. ", count: 2_000))
        let writes: [(String, () throws -> Void)] = [
            ("write", { try files.write(Note(text: "Short"), to: Self.note, by: .liftTrack, now: ms(t, 1), pastTheCopy: false) }),
            ("put", { try files.put(Data("{}".utf8), at: Self.note.path) }),
            ("merge", { try files.merge([Self.note.path: Data("[]".utf8)]) }),
        ]
        for (name, write) in writes {
            try files.write(long, to: Self.note, by: .liftTrack, now: t, pastTheCopy: false)
            let old = try #require(bytes(files, Self.note.path))
            let reader = try FileHandle(forReadingFrom: files.directory.appending(path: Self.note.path))
            defer { try? reader.close() }
            try write()
            #expect(try reader.readToEnd() == old, "\(name)")
            #expect(bytes(files, Self.note.path) != old, "\(name)")
        }
        try Data(#"{"schemaVersion": 2, "wri"#.utf8).write(to: files.directory.appending(path: "test/.dat.nosync0a1b.note"))
        #expect(Set(files.allFiles().keys) == ["test/note.json"])
    }

    /// iOS tells the other apps of the files that went in beside one that couldn't.
    @Test func aFileThatFailsHoldsUpNoOther() throws {
        let files = folder()
        defer { try? FileManager.default.removeItem(at: files.directory) }
        // A folder where the second file should be.
        try FileManager.default.createDirectory(at: files.directory.appending(path: "b.json"), withIntermediateDirectories: true)
        var written = 0
        #expect(throws: (any Error).self) {
            try files.merge(["a.json": Data("{}".utf8), "b.json": Data("{}".utf8), "c.json": Data("{}".utf8)], written: &written)
        }
        #expect(written == 2)
        #expect(Set(files.allFiles().keys) == ["a.json", "c.json"])
    }

    @Test func ofFilesThatFailTheFirstIsSaid() throws {
        struct Refused: Error, Equatable { var name: String }
        let folder = folder()
        defer { try? FileManager.default.removeItem(at: folder.directory) }
        let access = SharedFileAccess(
            read: { try? Data(contentsOf: $0) },
            change: { url, _, body in
                guard !url.lastPathComponent.hasPrefix("bad") else { throw Refused(name: url.lastPathComponent) }
                try body(url)
            })
        let files = SharedFiles(directory: folder.directory, access: access, problem: { _ in })
        var written = 0
        #expect(throws: Refused(name: "bad1")) {
            try files.merge(["bad2": Data("{}".utf8), "bad1": Data("{}".utf8), "c": Data("{}".utf8)], written: &written)
        }
        #expect(written == 1 && Set(files.allFiles().keys) == ["c"])
    }
}
