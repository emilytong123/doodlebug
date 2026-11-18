import UIKit
import Combine
import ARKit

/// How the reference image is attached to the world right now.
///
/// - `editing`: the image is world-anchored and every placement gesture is live.
/// - `frozen`: the image is still world-anchored, but gestures are off so the
///   paper can be slid underneath it.
/// - `locked`: the image is pinned to the camera for drawing. AR tracking can
///   keep the live camera feed going, but it cannot move the outline.
enum PlacementMode: Equatable {
    case editing
    case frozen
    case locked
}

/// Keeps a Paint by Numbers edit alive while the AR overlay is open, so the
/// back arrow can return to the exact image and settings the user was adjusting.
struct PaintByNumbersSession {
    let source: UIImage
    let options: PaintByNumbersOptions
    let result: PaintByNumbersResult?
}

@MainActor
final class AppModel: ObservableObject {

    enum Screen: Equatable {
        case chooser
        case home          // AR Image Projection start page
        case trace
        case paintByNumbers
    }

    @Published var screen: Screen = .chooser
    @Published var paintSession: PaintByNumbersSession?
    @Published private(set) var sourceImage: UIImage?
    @Published private(set) var renderImage: UIImage?
    @Published private(set) var isProcessing = false

    @Published var mode: TraceMode = .outline {
        didSet {
            guard mode != oldValue else { return }
            scheduleRegenerate(debounce: 0)
        }
    }

    @Published var detail: Double = 0.55 {
        didSet {
            guard detail != oldValue else { return }
            scheduleRegenerate(debounce: 0.15)
        }
    }

    @Published var opacity: Double = 0.85 {
        didSet { ar.setOpacity(opacity) }
    }

    @Published var placementMode: PlacementMode = .editing {
        didSet {
            guard placementMode != oldValue else { return }
            syncPlacementMode()
        }
    }

    private var isSyncingPlacementMode = false
    private let supportsAR = ARWorldTrackingConfiguration.isSupported

    var isEditing: Bool { placementMode == .editing }
    var isFrozen: Bool { placementMode == .frozen }
    var isLocked: Bool { placementMode == .locked }

    @Published var showUI = true

    let ar = ARSceneController()

    private var processTask: Task<Void, Never>?
    private var returnsToPaintAfterTrace = false

    init() {
        #if DEBUG
        // Launch with a demo flag to skip the photo picker while iterating on
        // the tracing UI in the Simulator.
        let arguments = ProcessInfo.processInfo.arguments
        let demoFlags = [
            "-demo", "-demo-placed", "-demo-frozen", "-demo-locked", "-demo-cleared",
            "-demo-spongebob",
        ]
        if demoFlags.contains(where: { arguments.contains($0) }) {
            begin(with: arguments.contains("-demo-spongebob") ? DemoImage.spongebob() : DemoImage.make())
        }
        // `-demo-empty` shows the trace screen with no image.
        if arguments.contains("-demo-empty") {
            screen = .trace
        }
        // `-demo-paint` opens the Paint by Numbers editor with no image loaded.
        if arguments.contains("-demo-paint") {
            screen = .paintByNumbers
        }
        #endif
    }

    // MARK: - Session flow

    func showChooser() {
        processTask?.cancel()
        processTask = nil
        returnsToPaintAfterTrace = false
        screen = .chooser
    }

    func showARStart() {
        returnsToPaintAfterTrace = false
        screen = .home
    }

    func showPaintByNumbers() {
        screen = .paintByNumbers
    }

    func savePaintSession(source: UIImage, options: PaintByNumbersOptions, result: PaintByNumbersResult?) {
        paintSession = PaintByNumbersSession(source: source, options: options, result: result)
    }

    /// Opens the AR overlay from the Paint by Numbers editor and remembers where
    /// the AR back arrow should land.
    func beginFromPaint(with image: UIImage) {
        returnsToPaintAfterTrace = true
        begin(with: image)
    }

    func begin(with image: UIImage) {
        let prepared = ImageProcessing.prepared(image)
        sourceImage = prepared
        renderImage = prepared
        placementMode = .editing
        ar.apply(image: prepared, opacity: opacity)
        ar.resetPlacement()
        showUI = true
        screen = .trace
        scheduleRegenerate(debounce: 0)
    }

    /// Removes the reference from the AR canvas but keeps it loaded, so the same
    /// image can be placed again with a tap or the Place button.
    func clearCanvas() {
        placementMode = .editing
        ar.resetPlacement()
        showUI = true
        screen = .trace
    }

    func close() {
        let returnToPaint = returnsToPaintAfterTrace && paintSession != nil
        returnsToPaintAfterTrace = false
        processTask?.cancel()
        processTask = nil
        placementMode = .editing
        ar.stop()
        ar.clear()
        sourceImage = nil
        renderImage = nil
        isProcessing = false
        showUI = true
        screen = returnToPaint ? .paintByNumbers : .home
    }

    func pauseCamera() {
        guard screen == .trace else { return }
        ar.pause()
    }

    func resumeCamera() {
        guard screen == .trace else { return }
        ar.resume()
    }

    // MARK: - Actions proxied to the AR scene

    func placeInFront() {
        // Placing is always available; if the image was locked or frozen, go
        // back to editing so the new placement can be fitted.
        placementMode = .editing
        showUI = true
        ar.placeAtScreenCentre()
    }

    // MARK: - Drawing modes

    /// Keep model and scene state in lockstep. If the AR scene cannot pin the
    /// outline (for example, it has no camera node yet), fall back to editing
    /// instead of leaving the HUD hidden over a world-anchored overlay.
    private func syncPlacementMode() {
        guard !isSyncingPlacementMode else { return }
        let desired = placementMode
        guard !supportsAR || ar.setPlacementMode(desired) else {
            isSyncingPlacementMode = true
            placementMode = .editing
            isSyncingPlacementMode = false
            showUI = true
            ar.setPlacementMode(.editing)
            return
        }
    }

    /// Freeze the outline in the room. Gestures are off, so the paper can be
    /// moved underneath the image to line it up.
    func toggleFreeze() {
        placementMode = placementMode == .frozen ? .editing : .frozen
        showUI = true
    }

    /// Pin the outline to the camera for drawing. The live camera keeps running;
    /// the outline itself stops moving.
    func lockForDrawing() {
        guard sourceImage != nil else { return }
        placementMode = .locked
        showUI = false
    }

    func unlock() {
        placementMode = .editing
        showUI = true
    }

    // MARK: - Image processing

    private func scheduleRegenerate(debounce: TimeInterval) {
        processTask?.cancel()
        guard let source = sourceImage else { return }

        let mode = self.mode
        let detail = self.detail
        isProcessing = true

        processTask = Task { [weak self] in
            if debounce > 0 {
                try? await Task.sleep(nanoseconds: UInt64(debounce * 1_000_000_000))
            }
            guard !Task.isCancelled else { return }

            let output = await Task.detached(priority: .userInitiated) {
                ImageProcessing.render(source: source, mode: mode, detail: detail)
            }.value

            guard !Task.isCancelled, let self else { return }
            self.renderImage = output
            self.isProcessing = false
            self.ar.apply(image: output, opacity: self.opacity)
        }
    }
}
