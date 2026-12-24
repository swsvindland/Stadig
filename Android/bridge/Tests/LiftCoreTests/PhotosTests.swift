import BridgeSupport
import Foundation
import LiftEngine
import SystemCore
import SystemRecords
import Testing

@testable import LiftCore
@testable import SQLiteStore

extension LiftCoreSuites {
    /// Progress photos through the bridge, asked as Kotlin asks. A picture here is a few bytes: nothing in Swift looks at one. At noon on
    /// Wednesday 2026-12-16 in Oslo.
    @Suite("Progress photos")
    struct PhotosTests: SheetSuite {
        typealias Records = LiftCoreSuites.RecordAnswerTests

        static let day: Int64 = 86_400_000

        static func photos(_ app: LiftApp, at millis: Int64 = now) throws -> [PhotoView] {
            let screen: PhotosScreen = try decoded(app.photosJSON(nowMillis: millis, zoneID: Today.oslo))
            return screen.photos
        }

        /// A picture no other has, with every byte there is.
        static func picture(_ seed: UInt8 = 0) -> [UInt8] { [seed] + (0...255).map { UInt8($0) } }

        @discardableResult
        static func add(_ app: LiftApp, _ id: UUID = UUID(), _ pose: String = "front", _ jpeg: [UInt8] = picture(), at millis: Int64 = now) throws
            -> UUID
        {
            let request = BridgeJSON.string(PhotoRequest(id: id.uuidString, pose: pose))
            let status: AppStatus = try decoded(app.addPhotoJSON(requestJSON: request, jpeg: jpeg, nowMillis: millis, zoneID: Today.oslo))
            #expect(status.revision == app.revision)
            return id
        }

        /// A row of the store's that says it's a photo, and isn't one.
        struct Broken: StoredRecord {
            static var kind: String { ProgressPhoto.kind }
            static var schemaVersion: Int { ProgressPhoto.schemaVersion }
            var id = UUID()
            var updatedAt = PhotosTests.date(PhotosTests.now)
        }

        @Test func aPhotoComesBackByteForByte() throws {
            let app = try Today.setUp()
            #expect(try Self.photos(app).isEmpty)
            let id = try Self.add(app, UUID(), "side")
            #expect(try app.photoJPEG(photoID: id.uuidString) == Self.picture())
            #expect(try Self.photos(app) == [PhotoView(id: id.uuidString, day: "2026-12-16", pose: "side")])
        }

        /// Its answer was lost, and it's asked for again with its own id, also after midnight.
        @Test func addingTwiceKeepsOne() throws {
            let app = try Today.setUp()
            let id = try Self.add(app)
            let revision = app.revision
            try Self.add(app, id, "back", Self.picture(9), at: Self.now + Self.day)
            #expect(app.revision == revision)
            #expect(try Self.photos(app) == [PhotoView(id: id.uuidString, day: "2026-12-16", pose: "front")])
            #expect(try app.photoJPEG(photoID: id.uuidString) == Self.picture())
        }

        /// Kept, it's answered as kept: told that it wasn't, the person would pick the picture again and have it twice. So nothing is read once
        /// it's saved.
        @Test func aKeptPhotoIsAnsweredWhateverIsReadAfter() throws {
            let app = try Today.setUp()
            app.beforeSave = { _ in app.beforeRead = { .storage("disk I/O error") } }
            defer { (app.beforeSave, app.beforeRead) = (nil, nil) }
            let id = try Self.add(app)
            #expect(try app.database.ids(ProgressPhoto.self) == [id])
        }

        /// The app was closed while the picture was being picked. Read ahead of the save, the status still knows whose phone it is.
        @Test func anAddCanBeTheFirstCall() throws {
            let folder = try Today.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try Today.seeded(in: folder)
            let request = BridgeJSON.string(PhotoRequest(id: UUID().uuidString, pose: "front"))
            let status: AppStatus = try Self.decoded(
                app.addPhotoJSON(requestJSON: request, jpeg: Self.picture(), nowMillis: Self.now, zoneID: Today.oslo))
            #expect(status.onboarded && status.revision == app.revision)
            #expect(try Self.photos(app).count == 1)
        }

        /// The first time it's asked for, the list reads each photo. After that it's kept, without a picture in it, and asking again reads
        /// none, through an add, a delete and an Undo too.
        @Test func theListIsKeptWithoutPictures() throws {
            let app = try Today.setUp()
            let ids = try (0..<3).map { _ in try Self.add(app) }
            #expect(app.photoList == nil)
            #expect(try Self.photos(app).count == 3)
            func expectNoPictures(_ count: Int, _ when: Comment) {
                #expect(app.photoList?.count == count && app.photoList?.values.allSatisfy(\.jpeg.isEmpty) == true, when)
            }
            expectNoPictures(3, "read")
            try Self.add(app)
            expectNoPictures(4, "added")
            try Records.ask(app, "delete", "photo", ids[0])
            try Records.ask(app, "undo", "photo", ids[0])
            expectNoPictures(4, "back")
            app.beforeReadOf = { $0 is ProgressPhoto.Type ? .storage("read again") : nil }
            #expect(try Self.photos(app).count == 4)
        }

        /// The add leaves the records to be read again, as every write does. With the photos among them, a hundred would be fifty megabytes each
        /// time.
        @Test func reloadReadsNoPhoto() throws {
            let app = try Today.setUp()
            try Self.add(app)
            _ = try Self.photos(app)
            var kinds: Set<String> = []
            app.beforeReadOf = {
                kinds.insert($0.kind)
                return nil
            }
            _ = try app.statusJSON(nowMillis: Self.now, zoneID: Today.oslo)
            #expect(kinds.contains(MeasurementRecord.kind) && !kinds.contains(ProgressPhoto.kind))
        }

        /// It's back whatever the read after it does, and the list finds it the next time.
        @Test func anUndoWhoseReadFailsIsOnTheNextList() throws {
            let app = try Today.setUp()
            let ids = try (0..<2).map { _ in try Self.add(app) }
            _ = try Self.photos(app)
            try Records.ask(app, "delete", "photo", ids[0])
            app.beforeReadOf = { $0 is ProgressPhoto.Type ? .storage("disk I/O error") : nil }
            #expect(try Records.ask(app, "undo", "photo", ids[0]).done)
            app.beforeReadOf = nil
            #expect(try Set(Self.photos(app).map(\.id)) == Set(ids.map(\.uuidString)))
        }

        /// Gone from the store by another way than this delete.
        @Test func aDeleteOfOneThatsGoneTakesItOffTheList() throws {
            let app = try Today.setUp()
            let id = try Self.add(app)
            #expect(try Self.photos(app).count == 1)
            try app.database.delete(ProgressPhoto.self, ids: [id], now: Self.date(Self.now))
            #expect(try !Records.ask(app, "delete", "photo", id).done)
            #expect(try Self.photos(app).isEmpty)
        }

        /// Added, deleted, and the first one's lost answer asked for again: the delete stands, and so does its Undo. It stands as well once
        /// the Undo is gone, as it is when the app has been started again.
        @Test(arguments: [true, false]) func oneAskedForAgainAfterItsDeleteStaysDeleted(held: Bool) throws {
            let app = try Today.setUp()
            let id = try Self.add(app)
            try Records.ask(app, "delete", "photo", id)
            if !held { app.lastDeleted = LiftApp.LastDeleted() }
            try Self.add(app, id)
            #expect(try Self.photos(app).isEmpty && app.photoJPEG(photoID: id.uuidString).isEmpty)
            #expect(try Records.ask(app, "undo", "photo", id).done == held)
            #expect(try Self.photos(app).count == (held ? 1 : 0))
        }

        /// The list is read once, and is what the store has through every change after that, and before it was asked for too.
        @Test(arguments: [true, false]) func theIndexFollowsAddsDeletesAndUndo(askedFirst: Bool) throws {
            let app = try Today.setUp()
            let first = try Self.add(app, UUID(), "front")
            if askedFirst { #expect(try Self.photos(app).count == 1) }
            let second = try Self.add(app, UUID(), "back", at: Self.now + Self.day)
            try Records.ask(app, "delete", "photo", first, at: Self.now + Self.day)
            let back = PhotoView(id: second.uuidString, day: "2026-12-17", pose: "back")
            #expect(try Self.photos(app) == [back])
            try Records.ask(app, "undo", "photo", first, at: Self.now + Self.day)
            let front = PhotoView(id: first.uuidString, day: "2026-12-16", pose: "front")
            #expect(try Self.photos(app) == [front, back])
            #expect(try app.photoJPEG(photoID: first.uuidString) == Self.picture())
        }

        /// Eight deleted since, so its own can't be undone any more.
        @Test func anUndoThatCantBeLeavesTheListAsTheStoreIs() throws {
            let app = try Today.setUp()
            let ids = try (0..<9).map { _ in try Self.add(app) }
            #expect(try Self.photos(app).count == 9)
            for id in ids { try Records.ask(app, "delete", "photo", id) }
            #expect(try !Records.ask(app, "undo", "photo", ids[0]).done)
            #expect(try Self.photos(app).isEmpty)
            #expect(try Records.ask(app, "undo", "photo", ids[1]).done)
            #expect(try Self.photos(app).map(\.id) == [ids[1].uuidString])
        }

        @Test func aFailedAddKeepsNothingAndCanBeTriedAgain() throws {
            let app = try Today.setUp()
            _ = try Self.photos(app)
            app.database.nextCommitFailure = Records.diskFull
            let id = UUID()
            #expect(throws: LiftCoreError.self) { try Self.add(app, id) }
            #expect(try Self.photos(app).isEmpty)
            try Self.add(app, id)
            #expect(try Self.photos(app).map(\.id) == [id.uuidString])
        }

        /// A day's by when they were saved, so that the page's Latest is.
        @Test func theyComeOldestFirst() throws {
            let app = try Today.setUp()
            let days = [Today.december(12), Today.december(3), Today.december(12)]
            let records = days.enumerated().map { index, day in
                ProgressPhoto(day: day, pose: .front, jpeg: Data([1]), updatedAt: Self.date(Self.now - 10_000 + Int64(index) * 1000))
            }
            try app.save(records)
            #expect(try Self.photos(app).map(\.id) == [records[1], records[0], records[2]].map(\.id.uuidString))
            #expect(try Self.photos(app).map(\.id) == LiftReading.photos(app.database.all(ProgressPhoto.self)).map(\.id.uuidString))
        }

        @Test func aRowThatIsntAPhotoIsLeftOut() throws {
            let app = try Today.setUp { try $0.save([Broken()]) }
            let id = try Self.add(app)
            #expect(try Self.photos(app).map(\.id) == [id.uuidString])
        }

        /// The log is read by others than the person: a photo is in it by its id alone, whatever is wrong with it.
        @Test func nothingIsLoggedOfADamagedPhotoButItsID() throws {
            let photo = ProgressPhoto(day: Day(year: 2026, month: 12, day: 13), pose: .side, jpeg: Data([1]), updatedAt: Self.date(Self.now))
            let whole = try #require(String(data: SystemJSON.encoder().encode(photo), encoding: .utf8))
            for (good, bad) in [("2026-12-13", "2026-13-03"), (#""side""#, #""sideways""#)] {
                #expect(whole.contains(good))
                let payload = Data(whole.replacingOccurrences(of: good, with: bad).utf8)
                let error = #expect(throws: (any Error).self) {
                    try RecordCoding.decode(ProgressPhoto.self, payload: payload, schemaVersion: 1, decoder: SystemJSON.decoder())
                }
                #expect(RecordDatabase.words(ProgressPhoto.self, photo.id, try #require(error)) == "photo \(photo.id)")
            }
        }

        /// So is an error's words, which Kotlin logs.
        @Test func aRefusedPhotoIsNamedByItsIDAlone() throws {
            let app = try Today.setUp()
            let id = UUID()
            let refusals: [(LiftCoreError?, String)] = [
                (#expect(throws: LiftCoreError.self) { try Self.add(app, id, "sideways") }, "No such pose, of photo \(id)"),
                (#expect(throws: LiftCoreError.self) { try app.photoSizeJSON(width: 0, height: 4032) }, "A picture without a width or a height"),
            ]
            for (error, words) in refusals { #expect(error == .invalidRequest(words)) }
        }

        @Test func anUnknownPoseIsRefused() throws {
            let app = try Today.setUp()
            try Self.expectInvalid(
                app, [("a pose in capitals", { try Self.add(app, UUID(), "Front") }), ("no pose", { try Self.add(app, UUID(), "") })])
            #expect(try Self.photos(app).isEmpty)
        }

        @Test func noBytesAreRefused() throws {
            let app = try Today.setUp()
            try Self.expectInvalid(app, [("no picture", { try Self.add(app, UUID(), "front", []) })])
            #expect(try Self.photos(app).isEmpty)
        }

        @Test func aPhotoThatsGoneHasNoPicture() throws {
            let app = try Today.setUp()
            #expect(try app.photoJPEG(photoID: UUID().uuidString).isEmpty)
            try Self.expectInvalid(app, [("an id that isn't one", { _ = try app.photoJPEG(photoID: "front") })])
        }

        /// iOS reads it with the same type, at the version it knows, once a backup has taken it there.
        @Test func iOSReadsWhatAndroidWrote() throws {
            let app = try Today.setUp()
            let id = try Self.add(app)
            let iPhone = try RecordDatabase.inMemory()
            _ = try iPhone.importBackup(try app.database.exportBackup(app: .liftTrack, created: Self.date(Self.now)), app: .liftTrack)
            let photo = try #require(try iPhone.get(ProgressPhoto.self, id: id))
            #expect(photo == ProgressPhoto(id: id, day: Today.december(16), pose: .front, jpeg: Data(Self.picture()), updatedAt: Self.date(Self.now)))
            #expect(ProgressPhoto.schemaVersion == 1)
        }

        @Test func theFirstCallClosesAnOldSession() throws {
            try Self.expectClosesAnOldSession([
                ("the list", { _ = try Self.photos($0, at: $1) }), ("a photo added", { try Self.add($0, at: $1) }),
            ])
        }

        @Test func theSizeIsPhotoRules() throws {
            let app = try LiftApp(path: "", inMemory: true)
            func size(_ width: Int32, _ height: Int32) throws -> PhotoSize {
                try Self.decoded(app.photoSizeJSON(width: width, height: height))
            }
            #expect(try size(4032, 3024) == PhotoSize(width: 1400, height: 1050, quality: 70))
            #expect(try size(3024, 4032) == PhotoSize(width: 1050, height: 1400, quality: 70))
            #expect(try size(640, 480) == PhotoSize(width: 640, height: 480, quality: 70))
            try Self.expectInvalid(
                app, [("no width", { _ = try size(0, 100) }), ("no height", { _ = try size(100, 0) }), ("less than none", { _ = try size(-1, 100) })])
        }
    }
}
