import UIKit
import Combine

@MainActor
final class AppModel: ObservableObject {

    enum Screen: Equatable {
        case home
        case trace
    }

    @Published var screen: Screen = .home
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

    @Published var locked: Bool = false {
        didSet { ar.setLocked(locked) }
    }

    @Published var showUI = true

    let ar = ARSceneController()

    private var processTask: Task<Void, Never>?

    init() {
        #if DEBUG
        // Launch with `-demo` (or `-demo-placed`) to skip the photo picker while
        // iterating on the tracing UI in the Simulator.
        if ProcessInfo.processInfo.arguments.contains("-demo")
            || ProcessInfo.processInfo.arguments.contains("-demo-placed")
            || ProcessInfo.processInfo.arguments.contains("-demo-locked") {
            begin(with: DemoImage.make())
        }
        #endif
    }

    // MARK: - Session flow

    func begin(with image: UIImage) {
        let prepared = ImageProcessing.prepared(image)
        sourceImage = prepared
        renderImage = prepared
        ar.setLocked(false)
        ar.apply(image: prepared, opacity: opacity)
        ar.resetPlacement()
        locked = false
        showUI = true
        screen = .trace
        scheduleRegenerate(debounce: 0)
    }

    func close() {
        processTask?.cancel()
        processTask = nil
        ar.stop()
        ar.clear()
        sourceImage = nil
        renderImage = nil
        isProcessing = false
        locked = false
        showUI = true
        screen = .home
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

    func resetFit() {
        ar.resetFit()
    }

    func placeInFront() {
        // Placing is always available; if the image was locked, unlock so the
        // new placement can be fitted.
        locked = false
        ar.placeAtScreenCentre()
    }

    func resetPlacement() {
        locked = false
        ar.resetPlacement()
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
