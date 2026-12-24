import BridgeSupport
import Foundation
import LiftEngine
import SystemCore

// Progress photos, for the person's own comparison: nothing here or in the engine looks at a picture. One is about half a megabyte in the
// store, so they aren't read with the other records. What the page lists is kept in memory without the pictures, and a picture crosses by
// itself, one at a time.

extension LiftApp {
    /// Every photo's day and pose, as `BridgeJSON` of a `PhotosScreen`. The first call reads them all, one at a time.
    public func photosJSON(nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        try restoreLive(moment)
        // In the order the store gives them, the newest first, which is what iOS sorts by day.
        let listed = try photos().values.sorted { ($0.updatedAt, $0.id.uuidString) > ($1.updatedAt, $1.id.uuidString) }
        return BridgeJSON.string(PhotosScreen(photos: LiftReading.photos(listed).map(PhotoView.init)))
    }

    /// The size and the quality to make a picture of `width` by `height` into before `addPhotoJSON`, as `BridgeJSON` of a `PhotoSize`. Reads
    /// nothing.
    public func photoSizeJSON(width: Int32, height: Int32) throws(LiftCoreError) -> String {
        guard width > 0, height > 0 else { throw .invalidRequest("A picture \(width) by \(height)") }
        let size = PhotoRule.storedSize(width: Int(width), height: Int(height))
        return BridgeJSON.string(PhotoSize(width: size.width, height: size.height, quality: Int((PhotoRule.quality * 100).rounded())))
    }

    /// Keeps a picture as today's photo of a pose (a `PhotoRequest`), and answers the status, as `BridgeJSON` of an `AppStatus`. Asked again
    /// after its answer was lost, it's kept once, on the day it was first.
    public func addPhotoJSON(requestJSON: String, jpeg: [UInt8], nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: PhotoRequest = try Self.decode(requestJSON)
        let id = try Self.id(request.id, "photo")
        let pose: ProgressPhoto.Pose = try Self.named(request.pose, "pose")
        guard !jpeg.isEmpty else { throw .invalidRequest("There's no picture") }
        try restoreLive(moment)
        // One that's stored is this one again, its answer lost. Deleted since, it stays deleted.
        if try row(RecordKey(kind: .photo, id: id)) == nil {
            let photo = ProgressPhoto(id: id, day: moment.today, pose: pose, jpeg: Data(jpeg), updatedAt: moment.now)
            try save([photo])
            listed(photo)
        }
        try refresh(moment)
        return BridgeJSON.string(status(moment))
    }

    /// A photo's picture, as it was kept; empty when it's gone.
    public func photoJPEG(photoID: String) throws(LiftCoreError) -> [UInt8] {
        let id = try Self.id(photoID, "photo")
        do {
            return try database.get(ProgressPhoto.self, id: id).map { [UInt8]($0.jpeg) } ?? []
        } catch {
            throw LiftCoreError(error)
        }
    }

    // MARK: The list

    /// The photos without their pictures, read once. One that can't be read isn't among them, as on iOS.
    private func photos() throws(LiftCoreError) -> [UUID: ProgressPhoto] {
        if let photoList { return photoList }
        var list: [UUID: ProgressPhoto] = [:]
        do {
            for id in try database.ids(ProgressPhoto.self) {
                if let photo = try database.get(ProgressPhoto.self, id: id) { list[id] = Self.withoutPicture(photo) }
            }
        } catch {
            throw LiftCoreError(error)
        }
        photoList = list
        return list
    }

    private static func withoutPicture(_ photo: ProgressPhoto) -> ProgressPhoto {
        var photo = photo
        photo.jpeg = Data()
        return photo
    }

    /// `photo` has been saved. A list nobody has asked for yet will have it when it's read.
    private func listed(_ photo: ProgressPhoto) { photoList?[photo.id] = Self.withoutPicture(photo) }

    /// The photo is back from a delete. If it can't be read now, the list is read again when it's next asked for.
    func relisted(_ id: UUID) {
        guard photoList != nil else { return }
        do {
            photoList?[id] = try database.get(ProgressPhoto.self, id: id).map(Self.withoutPicture)
        } catch {
            photoList = nil
        }
    }

    /// The photo is deleted.
    func unlisted(_ id: UUID) { photoList?[id] = nil }
}
