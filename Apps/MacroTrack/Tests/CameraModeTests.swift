import FoodDatabase
import FoodIntelligence
import Foundation
import NutritionEngine
import SystemCore
import Testing

@testable import MacroTrack

/// The food camera's two modes: what each way of logging means for the camera screen, the switch
/// and the hint.
@MainActor
struct CameraModeTests {
    func review(_ model: AppModel, mode: LogMode) throws -> MealReview {
        let banana = try model.requireFood(Foods.bananaID)
        let grams = try model.requireUnit(banana, "g")
        let item = GuessedItem(
            id: UUID(), seenName: "banana", seenBrand: nil, match: nil, alternatives: [], unit: grams, count: 120,
            nutrients: Nutrients(kcal: 100, protein: 1, carbs: 25, fat: 0), sure: true, approximate: false)
        return MealReview(
            guess: MealGuess(scene: nil, isFood: true, items: [item], engine: .onDevice, seconds: 1), source: .description, mode: mode,
            corrected: { $0 })
    }

    @Test func scanAlwaysOpensTheCameraScreen() {
        #expect(CameraMode.showsCamera(.scan, liveCamera: true, canSeePhotos: true))
        #expect(CameraMode.showsCamera(.scan, liveCamera: false, canSeePhotos: true), "without a camera that screen types the barcode")
    }

    @Test func photoOpensTheCameraOnlyWhereThereIsOne() {
        #expect(CameraMode.showsCamera(.camera, liveCamera: true, canSeePhotos: true))
        #expect(!CameraMode.showsCamera(.camera, liveCamera: false, canSeePhotos: true))
        #expect(!CameraMode.showsCamera(.photoLibrary, liveCamera: true, canSeePhotos: true))
        #expect(!CameraMode.showsCamera(.search, liveCamera: true, canSeePhotos: true))
        #expect(!CameraMode.showsCamera(.describe, liveCamera: true, canSeePhotos: true))
        #expect(!CameraMode.showsCamera(.quickAdd, liveCamera: true, canSeePhotos: true))
    }

    @Test func photoWithoutTheModelIsThePhotoPage() {
        #expect(!CameraMode.showsCamera(.camera, liveCamera: true, canSeePhotos: false), "its shutter could only fail: the page says why")
        #expect(CameraMode.showsCamera(.scan, liveCamera: true, canSeePhotos: false), "barcodes need no model")
    }

    @Test func modesMapBothWays() {
        #expect(CameraMode(.scan) == .barcode)
        #expect(CameraMode(.camera) == .photo)
        #expect(CameraMode(.photoLibrary) == .photo)
        #expect(CameraMode.barcode.logMode == .scan)
        #expect(CameraMode.photo.logMode == .camera)
    }

    @Test func switchShowsOnThePhoneWhereTheModelSeesPhotos() {
        #expect(CameraMode.switchShows(composer: true, canSeePhotos: true, review: nil))
        #expect(!CameraMode.switchShows(composer: false, canSeePhotos: true, review: nil), "the pane has its ribbon")
        #expect(!CameraMode.switchShows(composer: true, canSeePhotos: false, review: nil))
    }

    @Test func aWaitingPhotoReviewKeepsTheSwitch() throws {
        let model = TestEnvironment().model()
        model.onboard()
        #expect(CameraMode.switchShows(composer: true, canSeePhotos: false, review: try review(model, mode: .camera)))
        #expect(!CameraMode.switchShows(composer: true, canSeePhotos: false, review: try review(model, mode: .describe)))
    }

    @Test func barcodeHasNoHintOfItsOwn() {
        #expect(CameraMode.hint(.barcode, labelShot: false, problem: nil) == nil)
    }

    @Test func labelShotHint() {
        #expect(CameraMode.hint(.barcode, labelShot: true, problem: nil) == "Fill the frame with the Nutrition Facts, then take the photo.")
    }

    @Test func plateHint() {
        #expect(CameraMode.hint(.photo, labelShot: false, problem: nil) == "Get the whole plate in the frame.")
        #expect(CameraMode.hint(.photo, labelShot: true, problem: nil) == "Get the whole plate in the frame.", "Photo wins")
    }

    @Test func photoHintIsTheReadsProblem() {
        let problem = "Couldn't see any food in that photo."
        #expect(CameraMode.hint(.photo, labelShot: false, problem: problem) == problem)
    }

    /// A label shot keeps the package's barcode for its food, so the next scan finds it.
    @Test func aLabelShotKeepsTheBarcode() {
        #expect(CameraMode.labelBarcode(missing: "036000291452", seen: nil) == "036000291452", "from the unknown barcode's page")
        #expect(CameraMode.labelBarcode(missing: nil, seen: "012345678905") == "012345678905", "from ⋯, after the camera saw one")
        #expect(CameraMode.labelBarcode(missing: "036000291452", seen: "012345678905") == "036000291452", "the page's is the one asked about")
        #expect(CameraMode.labelBarcode(missing: nil, seen: nil) == nil, "a label with no barcode in sight")
    }

    @Test func aPausedScanLooksNothingUp() {
        var calls = 0
        let scan = LiveScan(
            kind: .food,
            lookup: { _, _ in
                calls += 1
                return nil
            }, finish: { _ in })
        scan.paused = true
        scan.barcodeSeen("036000291452", .upcA)
        #expect(calls == 0)
        #expect(scan.newBarcode == nil)

        scan.paused = false
        scan.barcodeSeen("036000291452", .upcA)
        #expect(calls == 1)
        #expect(scan.newBarcode == "036000291452")
    }
}
