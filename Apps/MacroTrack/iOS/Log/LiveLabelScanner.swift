import FoodDatabase
import FoodIntelligence
import FoodLogging
import NutritionEngine
import OSLog
import SwiftUI
import Synchronization
import SystemCore

/// What a live scan ended in.
enum LiveScanOutcome {
    /// The barcode is a food the catalogs (or the person) know.
    case food(Food)
    /// The barcode is a supplement already in the stack, or one the NIH labels know.
    case supplement(Supplement)
    /// A nutrition panel read live, named, with the barcode when one was seen.
    case label(LabelResult, barcode: String?)
    /// A Supplement Facts panel read live, named.
    case supplementLabel(SupplementFacts, barcode: String?)
}

extension LiveScanOutcome {
    /// What a barcode's end is; nil for one nothing knows, which goes on to the label.
    init?(_ meaning: BarcodeMeaning) {
        switch meaning {
        case .supplement(let supplement): self = .supplement(supplement)
        case .label(let facts): self = .supplement(Supplement(facts: facts))
        case .food(let food): self = .food(food)
        case .unknown: return nil
        }
    }
}

/// Lets one frame through to the reader at a time, at most five a second; the rest are dropped.
nonisolated final class FrameGate: Sendable {
    private let state = Mutex((busy: false, last: Date.distantPast))
    private let interval: TimeInterval

    init(interval: TimeInterval = 0.2) { self.interval = interval }

    func enter() -> Bool {
        state.withLock { s in
            guard !s.busy, Date().timeIntervalSince(s.last) >= interval else { return false }
            s = (true, Date())
            return true
        }
    }

    func leave() { state.withLock { $0.busy = false } }
}

/// A camera frame on its way to the reader, which holds it until it's read.
nonisolated struct FrameBox: @unchecked Sendable {
    let buffer: CVPixelBuffer
}

/// A scan in progress: what's been read of the package, the camera's latest frame, and the model that checks the text meanwhile.
@MainActor @Observable
final class LiveScan {
    typealias Kind = PackageScan.Kind
    typealias Parsed = PackageScan.Parsed

    /// What's been read, and what it comes to.
    private(set) var package: PackageScan
    /// The latest frame's text, 0–1 of the frame, and the frame's width over height.
    private(set) var regions: [CGRect] = []
    private(set) var frameAspect = 9.0 / 16
    private(set) var checking = false
    /// Debug builds replay frames instead of using the camera.
    var still: CGImage?

    @ObservationIgnored private var checkedLines = 0
    @ObservationIgnored private var checkTask: Task<Void, Never>?
    @ObservationIgnored let lookup: (String, Barcode.Symbology?) -> LiveScanOutcome?
    @ObservationIgnored let finish: (LiveScanOutcome) -> Void

    init(kind: Kind, lookup: @escaping (String, Barcode.Symbology?) -> LiveScanOutcome?, finish: @escaping (LiveScanOutcome) -> Void) {
        package = PackageScan(kind: kind)
        self.lookup = lookup
        self.finish = finish
    }

    var kind: Kind { package.kind }
    var label: LiveLabel { package.label }
    var supplementLabel: LiveSupplementLabel { package.supplementLabel }
    var newBarcode: String? { package.newBarcode }
    var finished: Bool { package.finished }
    var paused: Bool {
        get { package.paused }
        set { package.paused = newValue }
    }
    var panelLines: [String] { package.panelLines }
    var otherLines: [String] { package.otherLines }
    var name: String? { package.name }
    var isChecked: Bool { package.isChecked }
    var ready: Bool { package.ready }
    var lockedCount: Int { package.lockedCount }
    var panelSeen: Bool { package.panelSeen }

    func add(_ text: LabelText, parsed: Parsed, aspect: Double) {
        guard !finished, !paused else { return }
        regions = text.regions.map(\.rect)
        frameAspect = aspect
        package.add(text, parsed: parsed)
    }

    // MARK: Apple's model

    /// Has the on-device model check what's been read every couple of seconds while the panel is in
    /// view: its reading of the text counts as two votes on each value, and it names the product.
    func startChecking(_ ai: MealAIService) {
        guard checkTask == nil else { return }
        ai.prewarmCheck(supplement: kind == .supplement)
        checkTask = Task { [weak self] in
            while !Task.isCancelled {
                // A cancelled sleep ends the loop: one more check here would take `checking` and
                // turn away the final check that review is about to start.
                do { try await Task.sleep(for: .seconds(2)) } catch { return }
                guard let self, !self.finished, !Task.isCancelled else { return }
                await self.check(ai, onDeviceOnly: true, minimumNew: 3)
            }
        }
    }

    func stopChecking() {
        checkTask?.cancel()
        checkTask = nil
    }

    /// One check of the text so far, when enough new panel text has come in since the last.
    func check(_ ai: MealAIService, onDeviceOnly: Bool, minimumNew: Int = 1) async {
        let panel = panelLines
        guard !checking, !panel.isEmpty, panel.count >= checkedLines + minimumNew || checkedLines == 0 else { return }
        checking = true
        defer { checking = false }
        let other = Array(otherLines.prefix(20))
        switch kind {
        case .food:
            guard let check = try? await ai.checkLabel(panel: panel, other: other, onDeviceOnly: onDeviceOnly) else { return }
            package.checked(
                name: check.name, brand: check.brand, values: check.values, servingGrams: check.servingGrams, servingLabel: check.servingLabel)
        case .supplement:
            guard let check = try? await ai.checkSupplement(panel: panel, other: other, onDeviceOnly: onDeviceOnly) else { return }
            package.checked(name: check.name, brand: check.brand, facts: check.facts)
        }
        checkedLines = panel.count
    }

    /// Before review: waits for a check under way, then checks whatever came in after it (with
    /// Private Cloud Compute too, when allowed), for at most a few seconds.
    func finalCheck(_ ai: MealAIService) async {
        stopChecking()
        let deadline = Date().addingTimeInterval(10)
        while checking, Date() < deadline { try? await Task.sleep(for: .milliseconds(150)) }
        guard panelLines.count > checkedLines, Date() < deadline else { return }
        _ = await withTimeout(seconds: deadline.timeIntervalSinceNow) { [weak self] in
            await self?.check(ai, onDeviceOnly: false)
            return true
        }
    }

    /// A barcode the camera read: known ones end the scan; a new one is kept for the food the
    /// label makes.
    func barcodeSeen(_ code: String, _ symbology: Barcode.Symbology?) {
        // Asked of a copy: the camera says the same code many times a second, and the page needn't be drawn again for that.
        var asked = package
        guard let digits = asked.sees(code) else { return }
        if let outcome = lookup(digits, symbology) {
            end(outcome)
        } else {
            package.isUnknown(digits)
        }
    }

    func end(_ outcome: LiveScanOutcome) {
        guard !finished else { return }
        package.end()
        stopChecking()
        finish(outcome)
    }

    /// The one thing to do next.
    var hint: String {
        let panel = kind == .food ? "Nutrition Facts" : "Supplement Facts"
        switch package.hint {
        case .point: return "Point at the barcode or the \(panel)."
        case .closer: return "Get closer to the \(panel), hold steady and fill the frame with it."
        case .newBarcode: return "New to the database. Now the \(panel) panel."
        case .stillReading(let keys): return "Keep going: still reading \(Self.list(keys))."
        case .downThePanel: return "Move slowly down the panel, line by line."
        case .ready: return "Got it. Review when you're ready."
        case .readyExcept(let keys): return "Got it. Review, or keep going for \(Self.list(keys))."
        case .readyForMoreLines: return "Got it. Review, or keep going for the rest of the lines."
        }
    }

    private static func list(_ keys: [String]) -> String { ListFormatter.localizedString(byJoining: keys.map(word)) }

    static func word(_ key: String) -> String {
        switch key {
        case "kcal": "calories"
        case "carbs": "carbs"
        case "saturatedFat": "saturated fat"
        default: key
        }
    }
}

/// What a barcode field says where there's no live scanner.
enum ScanWords {
    static var typeTheBarcode: String {
        Platform.isPhoneOrPad
            ? "The camera scanner isn't available here, so type the digits under the barcode."
            : "Type the digits under the barcode."
    }
}

/// Waits at most `seconds` for an answer; nil when it takes longer.
func withTimeout<T: Sendable>(seconds: Double, _ work: @escaping @Sendable () async -> T?) async -> T? {
    await withTaskGroup(of: T?.self) { group in
        group.addTask { await work() }
        group.addTask {
            try? await Task.sleep(for: .seconds(seconds))
            return nil
        }
        let first = await group.next() ?? nil
        group.cancelAll()
        return first
    }
}

/// A still from the scanner's camera, for a photo of the plate or of a label.
struct StillShutter {
    /// A camera (or the demo's frames) is there and allowed.
    let ready: Bool
    /// A barcode the camera saw that the catalogs don't know, for the food a label shot makes.
    let barcode: String?
    /// Upright, at most `maxDimension` on its long side; nil when the camera isn't running or the shot failed.
    let take: @MainActor (_ maxDimension: Int) async -> CGImage?
}

#if os(iOS)
/// Live scanning, like filming the package: the barcode, the front and the panel in one go, with
/// each value filling in as it's read. A tall label is read a slice at a time; a value is trusted
/// once two frames agree on it. Laid out as the design's camera: what's been read as chips over
/// the finder (the camera in a rounded frame, with a reticle until a panel's in view), the label's
/// values on a card under it, and the host's foot (a found food, the shutter) below that. Paused, it
/// still shows the camera, for the host's shutter, and reads nothing.
struct LiveLabelScanner<MenuItems: View, Foot: View>: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var scan: LiveScan
    @State private var camera: LiveCamera
    @State private var torch = false
    @State private var denied = false
    @State private var naming = false
    /// Framing a photo: no reticle, no card, nothing read or looked up.
    private let paused: Bool
    /// The host's line under the camera, in place of the scan's.
    private let hint: String?
    private let menu: MenuItems
    /// Under the card: given whether the label's card is up, so a host can keep out of its way, and
    /// the camera's still for its shutter.
    private let foot: (Bool, StillShutter) -> Foot

    /// `stills` gives the camera its photo output, for a host with a shutter.
    init(
        kind: LiveScan.Kind, lookup: @escaping (String, Barcode.Symbology?) -> LiveScanOutcome?, finish: @escaping (LiveScanOutcome) -> Void,
        stills: Bool = false, paused: Bool = false, hint: String? = nil,
        @ViewBuilder menu: () -> MenuItems, @ViewBuilder foot: @escaping (_ reading: Bool, _ shutter: StillShutter) -> Foot
    ) {
        _scan = State(initialValue: LiveScan(kind: kind, lookup: lookup, finish: finish))
        _camera = State(initialValue: LiveCamera(stills: stills))
        self.paused = paused
        self.hint = hint
        self.menu = menu()
        self.foot = foot
    }

    /// The label's card. The host's word that it's paused counts at once, before the scan has been told.
    var reading: Bool { !paused && scan.package.isReading }

    /// The camera's still, for the host's shutter.
    var shutter: StillShutter {
        let camera = camera
        let scan = scan
        return StillShutter(
            ready: !denied && (LiveCamera.isAvailable || scan.still != nil), barcode: scan.newBarcode,
            take: { maxDimension in await Self.still(from: camera, scan: scan, maxDimension: maxDimension) })
    }

    var body: some View {
        VStack(spacing: 12) {
            chips
            finder
            if reading { card.transition(.rise(reduceMotion: reduceMotion)) }
            foot(reading, shutter)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
        .animation(.snappy, value: reading)
        .navigationTitle(scan.kind == .food ? "Scan" : "Scan a supplement")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.impact(weight: .light), trigger: scan.lockedCount)
        .sensoryFeedback(.success, trigger: scan.ready) { _, ready in ready }
        .task { await start() }
        .onAppear { setPaused(paused) }
        .onChange(of: paused) { _, paused in setPaused(paused) }
        .onDisappear {
            camera.stop()
            scan.stopChecking()
        }
    }

    /// What's been read, as the design's camera chips: the barcode, then the panel. Paused, they keep
    /// their place unseen, so the finder doesn't jump when the host's switch flips.
    var chips: some View {
        HStack(spacing: 6) {
            InkChip(title: scan.newBarcode != nil ? "New barcode" : "Barcode", selected: scan.newBarcode != nil || (scan.finished && !scan.panelSeen))
            InkChip(title: scan.kind == .food ? "Label" : "Supplement Facts", selected: scan.panelSeen)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .opacity(paused ? 0 : 1)
        .accessibilityHidden(paused)
    }

    /// The camera in its frame, with what it's reading outlined, the reticle while it's looking for
    /// a barcode, the one thing to do next, and the light.
    var finder: some View {
        ZStack {
            preview
            // Paused, nothing's being read, so the last frame's outlines would only sit over the camera.
            if !paused { ReadingOverlay(regions: scan.regions, aspect: scan.frameAspect).allowsHitTesting(false) }
            if !paused && !scan.panelSeen {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(scan.finished ? Color.accentColor : Color.white.opacity(0.6), lineWidth: scan.finished ? 3 : 2)
                    .frame(width: 230, height: 136)
                    .allowsHitTesting(false)
            }
            VStack(spacing: 8) {
                HStack {
                    if MenuItems.self != EmptyView.self {
                        Menu {
                            menu
                        } label: {
                            overCamera("ellipsis")
                        }
                        .menuStyle(.button)
                        .buttonStyle(.plain)
                        .accessibilityLabel("Other ways")
                    }
                    Spacer()
                    if LiveCamera.isAvailable {
                        Button {
                            torch.toggle()
                            camera.setTorch(torch)
                        } label: {
                            overCamera(torch ? "flashlight.on.fill" : "flashlight.off.fill")
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(torch ? "Turn the light off" : "Turn the light on")
                    }
                }
                Spacer()
                if let code = scan.newBarcode {
                    // Paused, it has nothing to do with the photo; hidden in place, as the chips are.
                    Label("Barcode \(code) · new", systemImage: "barcode").font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(.black.opacity(0.55), in: .capsule)
                        .opacity(paused ? 0 : 1)
                        .accessibilityHidden(paused)
                }
                Text(line)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(.black.opacity(0.55), in: .capsule)
                    .contentTransition(.opacity)
                    .animation(.snappy, value: line)
            }
            .padding(12)
            if denied {
                ContentUnavailableView(
                    "Camera access is off", systemImage: "camera",
                    description: Text("Allow the camera for Stadig Macro in Settings to scan and take photos.")
                )
                .background(Ink.surface)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(white: 0.08))
        .clipShape(.rect(cornerRadius: 30, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("scan.finder")
    }

    /// The one thing to do next: the host's, else the scan's.
    var line: String { hint ?? scan.hint }

    /// A round button over the camera, dark enough to read on whatever it's pointed at.
    func overCamera(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 17, weight: .medium))
            .foregroundStyle(.white)
            .frame(width: 44, height: 44)
            .background(.black.opacity(0.45), in: .circle)
            .contentShape(.circle)
    }

    @ViewBuilder
    var preview: some View {
        if let still = scan.still {
            // Filling the frame without widening the layout, centred like the camera's preview.
            Color.black.overlay { Image(decorative: still, scale: 1).resizable().scaledToFill() }.clipped()
        } else if LiveCamera.isAvailable {
            CameraPreview(session: camera.session)
        } else {
            Color.black
        }
    }

    // MARK: The card

    var card: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(scan.name ?? (scan.kind == .food ? "Reading the label" : "Reading the panel"))
                    .font(.headline).foregroundStyle(Ink.text).lineLimit(1)
                if scan.checking { ProgressView().controlSize(.mini) }
                Spacer(minLength: 4)
                if scan.isChecked {
                    Label("Checked by Apple Intelligence", systemImage: "sparkles").font(.caption2.weight(.medium)).foregroundStyle(Ink.text3)
                        .lineLimit(1)
                }
            }
            switch scan.kind {
            case .food: foodFields
            case .supplement: supplementLines
            }
            Button {
                Task { await review() }
            } label: {
                HStack {
                    if naming { ProgressView().controlSize(.small) }
                    Text(naming ? "Checking…" : "Review")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(InkButtonStyle(filled: scan.ready))
            .controlSize(.large)
            .disabled(naming || !scan.package.canReview)
            .accessibilityIdentifier("scan.review")
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.cardBackground, in: .rect(cornerRadius: 26, style: .continuous))
    }

    @ViewBuilder
    var foodFields: some View {
        let label = scan.label
        let serving = label.serving
        if serving.label != nil || serving.grams != nil || serving.milliliters != nil {
            Text(
                "Per serving: \([serving.label, serving.grams.map { "\(Format.number($0, digits: 3)) g" } ?? serving.milliliters.map { "\(Format.number($0, digits: 3)) ml" }].compactMap { $0 }.joined(separator: ", "))"
            )
            .font(.caption).foregroundStyle(Ink.text3)
        }
        Grid(horizontalSpacing: 10, verticalSpacing: 10) {
            GridRow {
                FieldCell(title: "Calories", value: label.value("kcal"), unit: "")
                FieldCell(title: "Fat", value: label.value("fat"), unit: "g")
            }
            GridRow {
                FieldCell(title: "Carbs", value: label.value("carbs"), unit: "g")
                FieldCell(title: "Protein", value: label.value("protein"), unit: "g")
            }
        }
        let others = LiveLabel.secondary.compactMap { key -> String? in
            guard let value = label.value(key).value else { return nil }
            let word = LiveScan.word(key)
            return "\(word.prefix(1).uppercased() + word.dropFirst()) \(Format.number(value, digits: 3))\(key == "sodium" ? " mg" : " g")"
        }
        let extras = label.keys.filter { !LiveLabel.core.contains($0) && !LiveLabel.secondary.contains($0) }.count
        if !others.isEmpty || extras > 0 {
            Text((others + (extras > 0 ? ["+\(extras) more"] : [])).joined(separator: " · ")).font(.caption).foregroundStyle(Ink.text3)
        }
    }

    @ViewBuilder
    var supplementLines: some View {
        let lines = scan.supplementLabel.readLines
        if lines.isEmpty {
            Text("Each line appears here as it's read.").font(.subheadline).foregroundStyle(Ink.text2)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(lines.suffix(6).enumerated()), id: \.offset) { _, line in
                    HStack(spacing: 8) {
                        Image(systemName: line.locked ? "checkmark.circle.fill" : "circle.dotted")
                            .foregroundStyle(line.locked ? Ink.good : Ink.text3)
                        Text(line.ingredient.name).font(.subheadline).foregroundStyle(Ink.text).lineLimit(1)
                        Spacer(minLength: 4)
                        Text(line.ingredient.amountLabel ?? "").font(.subheadline.weight(.semibold).monospacedDigit())
                            .foregroundStyle(line.locked ? Ink.text : Ink.text2)
                    }
                }
                if lines.count > 6 { Text("+\(lines.count - 6) more above").font(.caption).foregroundStyle(Ink.text3) }
            }
        }
    }

    // MARK: Running

    func start() async {
        scan.startChecking(model.ai)
        #if DEBUG
        if LiveScanDemo.enabled {
            await LiveScanDemo.run(scan)
            return
        }
        #endif
        let gate = FrameGate()
        let scan = scan
        let kind = scan.kind
        let started = await camera.start(
            frame: { buffer in
                guard gate.enter() else { return }
                let box = FrameBox(buffer: buffer)
                Task.detached(priority: .userInitiated) {
                    defer { gate.leave() }
                    guard let text = try? await LabelOCR.frame(box.buffer) else { return }
                    let aspect = Double(CVPixelBufferGetWidth(box.buffer)) / Double(max(1, CVPixelBufferGetHeight(box.buffer)))
                    let parsed = PackageScan.parse(text, as: kind)
                    await scan.add(text, parsed: parsed, aspect: aspect)
                }
            },
            barcode: { code, symbology in
                Task { @MainActor in scan.barcodeSeen(code, symbology) }
            })
        // Starting turns reading on, so a scanner opened paused (or paused while the camera was being
        // allowed) holds again.
        camera.setReading(!scan.paused)
        denied = !started
    }

    /// Paused, the camera drops what it sees, and the scan turns away what was already on its way.
    func setPaused(_ paused: Bool) {
        scan.paused = paused
        camera.setReading(!paused)
    }

    /// The still for the shutter: the camera's photo, made upright at the size off the main thread.
    private static func still(from camera: LiveCamera, scan: LiveScan, maxDimension: Int) async -> CGImage? {
        #if DEBUG
        // The simulator has no camera: -photo meal.jpg from the app's Documents stands in, as on the
        // Photo page, else the demo's frame.
        if let name = LaunchOptions.current.value(after: "-photo") {
            do {
                let data = try Data(contentsOf: URL.documentsDirectory.appending(path: name))
                return await PhotoInput.prepare(data, maxDimension: maxDimension)
            } catch {
                appLog.error("Couldn't read the -photo file: \(error.localizedDescription, privacy: .public)")
                return nil
            }
        }
        if let still = scan.still { return still }
        #endif
        guard let data = await camera.takePhoto() else { return nil }
        guard let still = await PhotoInput.prepare(data, maxDimension: maxDimension) else {
            appLog.error("Couldn't make the camera's photo into a still")
            return nil
        }
        return still
    }

    /// Lets Apple's model check the last of what was read (it also names the product), then hands
    /// the panel on for checking by the person.
    func review() async {
        naming = true
        defer { naming = false }
        camera.stop()
        await scan.finalCheck(model.ai)
        switch scan.kind {
        case .food:
            scan.end(.label(scan.package.scannedLabel, barcode: scan.newBarcode))
        case .supplement:
            guard let facts = scan.package.supplement(id: "custom:\(UUID().uuidString)") else { return }
            scan.end(.supplementLabel(facts, barcode: scan.newBarcode))
        }
    }
}
#else
/// The live scanner needs a camera the app can drive: iPhone and iPad. The Mac and Vision Pro type
/// the barcode and read a label from a photo instead, so this is never shown there.
struct LiveLabelScanner<MenuItems: View, Foot: View>: View {
    init(
        kind: LiveScan.Kind, lookup: @escaping (String, Barcode.Symbology?) -> LiveScanOutcome?, finish: @escaping (LiveScanOutcome) -> Void,
        stills: Bool = false, paused: Bool = false, hint: String? = nil,
        @ViewBuilder menu: () -> MenuItems, @ViewBuilder foot: @escaping (_ reading: Bool, _ shutter: StillShutter) -> Foot
    ) {}

    var body: some View { EmptyView() }
}
#endif

extension LiveScan {
    /// Whether the live scanner can run: a camera the app can drive (iPhone and iPad), or the
    /// debug builds' stand-in for one.
    static var isAvailable: Bool {
        #if os(iOS)
        #if DEBUG
        if LiveScanDemo.enabled { return true }
        #endif
        return LiveCamera.isAvailable
        #else
        return false
        #endif
    }
}

#if os(iOS)
/// One of the four core values: read, trusted, or not yet seen.
private struct FieldCell: View {
    let title: String
    let value: LiveValue
    let unit: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: value.isLocked ? "checkmark.circle.fill" : (value.value == nil ? "circle" : "circle.dotted"))
                .foregroundStyle(value.isLocked ? Ink.good : Ink.text3)
                .contentTransition(.symbolEffect(.replace))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.caption).foregroundStyle(Ink.text3)
                Text(value.value.map { "\(Format.number($0, digits: 3))\(unit.isEmpty ? "" : " \(unit)")" } ?? "—")
                    .numeral(20)
                    .fixedSize()
                    .foregroundStyle(value.isLocked ? Ink.text : Ink.text2)
                    .contentTransition(.numericText())
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(.snappy, value: value)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title): \(value.value.map { Format.number($0, digits: 3) } ?? "not read yet")\(value.isLocked ? ", confirmed" : "")")
    }
}

/// Where text is being read in the latest frame, as faint outlines over the camera.
private struct ReadingOverlay: View {
    let regions: [CGRect]
    let aspect: Double

    var body: some View {
        GeometryReader { proxy in
            // The frame fills the view (aspect fill), so outlines scale and centre the same way.
            let size = proxy.size
            let scale = max(size.width / aspect, size.height)
            let offset = CGPoint(x: (size.width - aspect * scale) / 2, y: (size.height - scale) / 2)
            ForEach(Array(regions.prefix(80).enumerated()), id: \.offset) { _, r in
                RoundedRectangle(cornerRadius: 3)
                    .stroke(Color.accentColor.opacity(0.7), lineWidth: 1.5)
                    .frame(width: r.width * aspect * scale, height: r.height * scale)
                    .position(x: offset.x + (r.midX) * aspect * scale, y: offset.y + r.midY * scale)
            }
        }
        .animation(.easeOut(duration: 0.2), value: regions)
    }
}
#endif
