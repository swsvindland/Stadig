#if os(iOS)
import AVFoundation
import FoodDatabase
import OSLog
import SwiftUI
import Synchronization
import UIKit

/// The back camera for live scanning: portrait frames for reading text, barcodes from the camera's
/// own detector, stills where it's made to take them, and the torch. Frames arrive on the camera's
/// queue; a slow reader simply misses the ones that come while it's busy.
nonisolated final class LiveCamera: NSObject, @unchecked Sendable, AVCaptureVideoDataOutputSampleBufferDelegate,
    AVCaptureMetadataOutputObjectsDelegate
{
    struct Handlers {
        var frame: (@Sendable (CVPixelBuffer) -> Void)?
        var barcode: (@Sendable (String, Barcode.Symbology?) -> Void)?
        /// Off while the camera frames a photo: what it sees goes to neither handler, so nothing is
        /// read or looked up, while the preview and the light carry on.
        var reading = true
    }

    let session = AVCaptureSession()
    /// One queue for every scanner: two sessions setting up the same camera on two queues at once
    /// deadlock inside AVFoundation, and then no camera in the app works until it's quit.
    private static let queue = DispatchQueue(label: "dev.svindland.stadig.macro.camera")
    private var queue: DispatchQueue { Self.queue }
    private static let log = Logger(subsystem: "dev.svindland.stadig.macro", category: "camera")
    private let handlers = Mutex(Handlers())
    private var device: AVCaptureDevice?
    private var configured = false
    /// Whether this camera takes stills at all. Only the food scanner's does: the supplements
    /// scanner's session stays as it was, with no photo output beside its frames.
    private let takesStills: Bool
    /// Only on the queue, like the device: the output for stills, and each still being taken. The
    /// photo output holds its delegate weakly, so the camera keeps each one until its capture ends.
    private var photo: AVCapturePhotoOutput?
    private var stills: [Int64: Still] = [:]

    /// Once: the hardware doesn't change, and views ask several times a second.
    static let isAvailable: Bool = {
        #if targetEnvironment(simulator)
        false
        #else
        AVCaptureDevice.default(for: .video) != nil
        #endif
    }()

    init(stills: Bool = false) {
        takesStills = stills
        super.init()
    }

    /// Asks for the camera if it hasn't been allowed, then starts, reading. False when it's not allowed.
    func start(frame: @escaping @Sendable (CVPixelBuffer) -> Void, barcode: @escaping @Sendable (String, Barcode.Symbology?) -> Void) async -> Bool {
        guard await AVCaptureDevice.requestAccess(for: .video) else { return false }
        // Closed while the answer came: its stop has already run, and starting now would leave a
        // session running that nobody stops, holding the camera.
        guard !Task.isCancelled else { return true }
        handlers.withLock { $0 = Handlers(frame: frame, barcode: barcode, reading: true) }
        queue.async { [self] in
            configure()
            if !session.isRunning { session.startRunning() }
        }
        return true
    }

    func stop() {
        handlers.withLock { $0 = Handlers() }
        queue.async { [self] in
            if session.isRunning { session.stopRunning() }
        }
    }

    /// Whether frames and barcodes reach their handlers. Taking effect from the next frame, so one
    /// already being read can still land: the scan holds its own pause for that.
    func setReading(_ reading: Bool) {
        handlers.withLock { $0.reading = reading }
    }

    /// A still from the running camera: the photo's file, with its orientation in its metadata, or
    /// nil when the camera isn't running, takes no stills, or the shot failed. Waits on the photo,
    /// never on the queue, so a slow shot holds up no other scanner's setup.
    func takePhoto() async -> Data? {
        guard takesStills else {
            Self.log.error("Asked for a still from a camera made without stills")
            return nil
        }
        return await withCheckedContinuation { continuation in
            queue.async { [self] in
                // Not running yet, or stopped as its view went: a normal moment to be asked, not a fault.
                guard session.isRunning else {
                    Self.log.debug("No still: the camera isn't running")
                    continuation.resume(returning: nil)
                    return
                }
                // The output raises, rather than failing, when it has no live connection to shoot from.
                guard let photo, let connection = photo.connection(with: .video), connection.isActive, connection.isEnabled else {
                    Self.log.error("No still: the camera is running without a live photo output")
                    continuation.resume(returning: nil)
                    return
                }
                let settings = AVCapturePhotoSettings()
                let id = settings.uniqueID
                let still = Still(continuation) { [weak self] in
                    guard let self else { return }
                    queue.async { self.stills[id] = nil }
                }
                stills[id] = still
                photo.capturePhoto(with: settings, delegate: still)
            }
        }
    }

    var hasTorch: Bool { device?.hasTorch ?? false }

    func setTorch(_ on: Bool) {
        queue.async { [self] in
            guard let device, device.hasTorch, (try? device.lockForConfiguration()) != nil else { return }
            device.torchMode = on ? .on : .off
            device.unlockForConfiguration()
        }
    }

    /// The camera that focuses closest: a virtual camera that switches to the ultra-wide for a
    /// label held close, starting zoomed to the wide lens; else the wide lens.
    private func configure() {
        guard !configured else { return }
        configured = true
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInTripleCamera, .builtInDualWideCamera, .builtInWideAngleCamera],
            mediaType: .video, position: .back)
        guard let device = discovery.devices.first, let input = try? AVCaptureDeviceInput(device: device) else { return }
        self.device = device
        session.beginConfiguration()
        session.sessionPreset = session.canSetSessionPreset(.hd1920x1080) ? .hd1920x1080 : .high
        if session.canAddInput(input) { session.addInput(input) }

        let video = AVCaptureVideoDataOutput()
        video.alwaysDiscardsLateVideoFrames = true
        video.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange]
        video.setSampleBufferDelegate(self, queue: queue)
        if session.canAddOutput(video) { session.addOutput(video) }
        // Portrait frames, so text reads upright and boxes line up with the preview.
        if let connection = video.connection(with: .video), connection.isVideoRotationAngleSupported(90) {
            connection.videoRotationAngle = 90
        }

        let metadata = AVCaptureMetadataOutput()
        if session.canAddOutput(metadata) {
            session.addOutput(metadata)
            metadata.setMetadataObjectsDelegate(self, queue: queue)
            let wanted: [AVMetadataObject.ObjectType] = [.ean13, .ean8, .upce, .code128, .itf14]
            metadata.metadataObjectTypes = wanted.filter(metadata.availableMetadataObjectTypes.contains)
        }

        // Stills come from this same session: a second camera opened over it while it holds the back
        // camera shows black.
        if takesStills {
            let photo = AVCapturePhotoOutput()
            if session.canAddOutput(photo) {
                session.addOutput(photo)
                // Portrait, as the frames; the photo carries it as its orientation.
                if let connection = photo.connection(with: .video), connection.isVideoRotationAngleSupported(90) {
                    connection.videoRotationAngle = 90
                }
                self.photo = photo
            } else {
                Self.log.error("Couldn't add the photo output: this camera's shutter will take nothing")
            }
        }
        session.commitConfiguration()

        if (try? device.lockForConfiguration()) != nil {
            if device.isFocusModeSupported(.continuousAutoFocus) { device.focusMode = .continuousAutoFocus }
            if device.isAutoFocusRangeRestrictionSupported { device.autoFocusRangeRestriction = .near }
            if let wide = device.virtualDeviceSwitchOverVideoZoomFactors.first { device.videoZoomFactor = CGFloat(truncating: wide) }
            device.unlockForConfiguration()
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let buffer = sampleBuffer.imageBuffer, let handler = handlers.withLock({ $0.reading ? $0.frame : nil }) else { return }
        handler(buffer)
    }

    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject], from connection: AVCaptureConnection) {
        guard let handler = handlers.withLock({ $0.reading ? $0.barcode : nil }) else { return }
        for case let code as AVMetadataMachineReadableCodeObject in metadataObjects {
            guard let value = code.stringValue, !value.isEmpty else { continue }
            let symbology: Barcode.Symbology? =
                switch code.type {
                case .ean13: .ean13
                case .ean8: .ean8
                case .upce: .upcE
                case .itf14: .itf14
                default: .other
                }
            handler(value, symbology)
        }
    }

    /// One still being taken. Whoever asked hears exactly once: with the photo's file, or nil when it
    /// failed or the capture ended without a photo.
    private nonisolated final class Still: NSObject, AVCapturePhotoCaptureDelegate, Sendable {
        private let waiting: Mutex<CheckedContinuation<Data?, Never>?>
        /// Lets the camera drop this once the capture's last callback has come.
        private let ended: @Sendable () -> Void

        init(_ continuation: CheckedContinuation<Data?, Never>, ended: @escaping @Sendable () -> Void) {
            waiting = Mutex(continuation)
            self.ended = ended
        }

        // A backstop for a capture that never started, so never calls back. Not for the camera going
        // away: while a shot is awaited its caller holds the camera, which holds this until the
        // capture's last callback.
        deinit { answer(nil) }

        private func answer(_ data: Data?) {
            waiting.withLock { $0.take() }?.resume(returning: data)
        }

        func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: (any Error)?) {
            if let error {
                LiveCamera.log.error("Couldn't take the photo: \(error.localizedDescription, privacy: .public)")
                answer(nil)
                return
            }
            let data = photo.fileDataRepresentation()
            if data == nil { LiveCamera.log.error("The photo came without its file") }
            answer(data)
        }

        /// Always the capture's last callback, whether or not a photo came before it.
        func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings, error: (any Error)?) {
            if let error { LiveCamera.log.error("The photo's capture failed: \(error.localizedDescription, privacy: .public)") }
            answer(nil)
            ended()
        }
    }
}

/// What the camera sees, filling its space.
struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.preview.session = session
        view.preview.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ view: PreviewView, context: Context) {
        if let connection = view.preview.connection, connection.isVideoRotationAngleSupported(90) { connection.videoRotationAngle = 90 }
    }

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
}
#endif
