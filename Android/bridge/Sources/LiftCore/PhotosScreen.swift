import Foundation
import LiftEngine
import SystemCore

// Progress photos as Kotlin receives them: `BridgeJSON` of these values, decoded into `:lift:shared`'s `PhotosContract.kt`, which mirrors them
// field for field. Internal, so jextract makes no Java for them; `photos-screen.json`, `photo-request.json` and `photo-size.json` in
// `Android/bridge/Contract` hold the two sides to one shape (ContractTests says how to change it). The pictures themselves cross as bytes, one
// at a time (`addPhotoJSON`, `photoJPEG`).

/// Every progress photo there is, without its picture.
struct PhotosScreen: Codable, Equatable {
    /// Oldest first, every pose.
    var photos: [PhotoView]
}

struct PhotoView: Codable, Equatable {
    var id: String
    /// The day it was added.
    var day: String
    /// "front", "side" or "back".
    var pose: String
}

/// A photo to keep, beside its bytes.
struct PhotoRequest: Codable, Equatable {
    /// Made when the picture was picked, so that adding it again after a lost answer keeps one.
    var id: String
    /// As `PhotoView`'s: the one that showed when the picker was opened.
    var pose: String
}

/// What a picture is made into before it's kept (`PhotoRule`).
struct PhotoSize: Codable, Equatable {
    var width: Int
    var height: Int
    /// The JPEG's, 0 to 100.
    var quality: Int
}

extension PhotoView {
    init(_ photo: ProgressPhoto) { self.init(id: photo.id.uuidString, day: photo.day.iso, pose: photo.pose.rawValue) }
}
