/// What the food camera is doing: reading barcodes and labels live, or framing a photo of the plate.
enum CameraMode: Hashable {
    case barcode, photo

    /// The camera and the photo library are both Photo; every other way reads as Barcode, the camera's
    /// resting state.
    init(_ mode: LogMode) {
        self = mode.isPhoto ? .photo : .barcode
    }

    var logMode: LogMode {
        switch self {
        case .barcode: .scan
        case .photo: .camera
        }
    }

    /// Scan always opens the camera screen: without a camera it types the barcode. Photo opens it only
    /// where there's a live camera and Apple's model can see photos: without the model its shutter
    /// could only fail, so the Photo page takes its place, saying why or holding a review still
    /// waiting. Without a camera the picker does.
    static func showsCamera(_ mode: LogMode, liveCamera: Bool, canSeePhotos: Bool) -> Bool {
        switch mode {
        case .scan: true
        case .camera: liveCamera && canSeePhotos
        case .search, .photoLibrary, .describe, .quickAdd: false
        }
    }

    /// The switch sits on the phone's composer, where the model can see photos. A photo review still
    /// waiting keeps it when the model can't, so the person can get back to Photo from Barcode. The
    /// pane has its own ribbon.
    static func switchShows(composer: Bool, canSeePhotos: Bool, review: MealReview?) -> Bool {
        composer && (canSeePhotos || review?.mode.isPhoto == true)
    }

    /// The line under the viewfinder. Photo never looks anything up, so its line is the plate's, or
    /// what went wrong reading the last one; Barcode only speaks once a label has been shot.
    static func hint(_ mode: CameraMode, labelShot: Bool, problem: String?) -> String? {
        switch mode {
        case .photo: problem ?? "Get the whole plate in the frame."
        case .barcode: labelShot ? "Fill the frame with the Nutrition Facts, then take the photo." : nil
        }
    }

    /// The barcode the food from a label shot is saved with: the one the catalogs didn't know, when
    /// the shot came from its page, else one the camera saw and couldn't find before the shot was
    /// asked for from ⋯. Either way it's the package's, so the next scan finds the food.
    static func labelBarcode(missing: String?, seen: String?) -> String? {
        missing ?? seen
    }
}
