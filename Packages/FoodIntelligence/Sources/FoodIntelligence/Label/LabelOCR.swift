import CoreGraphics
import CoreVideo
import FoodDatabase
import Foundation
import ImageIO
import Vision

/// Text recognition for nutrition labels with Vision. Runs on every supported device, with or
/// without Apple Intelligence, in well under a second.
public enum LabelOCR {
    /// The label's text, top to bottom, with the boxes of each printed row joined left to right
    /// ("Calories" … "230" reads "Calories 230"). Empty when there's no text.
    public static func lines(in image: CGImage) async throws -> [String] {
        try await recognize(image).lines
    }

    /// The label's text boxes for `NutritionLabel.parse(boxes:)`: normalized, top-left origin, and
    /// levelled, so a tilted photo's printed rows are rows again.
    public static func boxes(in image: CGImage) async throws -> [LabelTextBox] {
        try await recognize(image).boxes
    }

    /// A label photo read without a model, from one recognition: Vision's passes are the slow part,
    /// so the boxes and the lines come from the same one. `suggestedName` and `brand` are nil.
    public static func label(in image: CGImage) async throws -> LabelResult {
        parse(try await recognize(image))
    }

    static func parse(_ text: LabelText) -> LabelResult {
        LabelResult(reading: text.nutrition, lines: text.lines, suggestedName: nil, brand: nil)
    }

    /// One frame of a live scan, read once as it comes (upright: the camera turns it). Several a
    /// second on a phone; `LiveLabel` and `LiveSupplementLabel` put the frames together.
    public static func frame(_ pixelBuffer: CVPixelBuffer, orientation: CGImagePropertyOrientation = .up) async throws -> FrameText {
        let request = textRequest()
        let observations = try await request.perform(on: pixelBuffer, orientation: orientation)
        let aspect = Double(CVPixelBufferGetWidth(pixelBuffer)) / Double(max(1, CVPixelBufferGetHeight(pixelBuffer)))
        return FrameText(textBoxes(observations, aspect: aspect))
    }

    /// The same for a still frame, as a recorded scan or a test replays it.
    public static func frame(_ image: CGImage) async throws -> FrameText {
        let observations = try await textRequest().perform(on: image, orientation: .up)
        return FrameText(textBoxes(observations, aspect: Double(image.width) / Double(max(1, image.height))))
    }

    private static func textRequest() -> RecognizeTextRequest {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        return request
    }

    private static func textBoxes(_ observations: [RecognizedTextObservation], aspect: Double) -> [TextBox] {
        observations.compactMap { observation -> TextBox? in
            guard let text = observation.topCandidates(1).first?.string, !text.isEmpty else { return nil }
            func point(_ p: NormalizedPoint) -> TextBox.Point { TextBox.Point(x: Double(p.x) * aspect, y: 1 - Double(p.y)) }
            return TextBox(
                text: text, topLeft: point(observation.topLeft), topRight: point(observation.topRight),
                bottomLeft: point(observation.bottomLeft), bottomRight: point(observation.bottomRight), aspect: aspect)
        }
    }

    /// The text in the orientation that reads most like a label: a label photographed sideways
    /// is read again turned each way.
    static func recognize(_ image: CGImage) async throws -> LabelText {
        let picture = ImageScaling.fit(image, maxSide: 2400)
        var best = LabelText.BestTurn()
        var next: Int? = 0
        while let turn = next {
            let orientation: CGImagePropertyOrientation = turn == 0 ? .up : turn == 90 ? .right : .left
            let observations = try await textRequest().perform(on: picture, orientation: orientation)
            // Sideways, the upright image is the other way round.
            let sideways = orientation != .up
            let aspect = Double(sideways ? picture.height : picture.width) / Double(max(1, sideways ? picture.width : picture.height))
            next = best.add(LabelText(textBoxes(observations, aspect: aspect)), turned: turn)
        }
        return best.text
    }
}

/// Downscaling with Core Graphics, for the models and for OCR.
enum ImageScaling {
    static func fit(_ image: CGImage, maxSide: Int) -> CGImage {
        let longest = max(image.width, image.height)
        guard longest > maxSide else { return image }
        let scale = Double(maxSide) / Double(longest)
        let width = max(1, Int((Double(image.width) * scale).rounded()))
        let height = max(1, Int((Double(image.height) * scale).rounded()))
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return image }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage() ?? image
    }
}

/// One live frame's text.
public typealias FrameText = LabelText

extension LabelRegion {
    /// The same as Core Graphics has it.
    public var rect: CGRect { CGRect(x: x, y: y, width: width, height: height) }
}
