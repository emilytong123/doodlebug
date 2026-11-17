import Foundation
import ARKit
import SceneKit
import UIKit
import AVFoundation
import Combine
import simd

/// Owns the AR view and keeps the reference image anchored to the paper.
@MainActor
final class ARSceneController: NSObject, ObservableObject {

    let sceneView = ARSCNView(frame: .zero)

    @Published private(set) var didPlace = false
    @Published private(set) var torchAvailable = false
    @Published private(set) var isTorchOn = false
    @Published private(set) var cameraDenied = false

    // Scene graph: container (position / yaw / scale) → flip → plane
    private let container = SCNNode()
    private let flipNode = SCNNode()
    private let planeNode = SCNNode()

    private var planeGeometry: SCNPlane?
    private var currentImage: UIImage?
    private var currentOpacity: CGFloat = 0.85
    private var planeAspect: CGFloat = 1

    private var placementMode: PlacementMode = .editing
    private var lockedWorldTransform: simd_float4x4?
    private var isRunning = false
    private var placementTransform: simd_float4x4?

    private var panGesture: UIPanGestureRecognizer!
    private var pinchGesture: UIPinchGestureRecognizer!
    private var rotationGesture: UIRotationGestureRecognizer!
    private var tapGesture: UITapGestureRecognizer!

    private var panStartWorld = SIMD3<Float>(repeating: 0)
    private var panBasis: SurfaceBasis?

    /// World directions that match "right" and "up" on the rendered screen,
    /// projected onto the table plane.
    private struct SurfaceBasis {
        let right: SIMD3<Float>
        let up: SIMD3<Float>
        let metersPerPointX: Float
        let metersPerPointY: Float
    }
    private var scaleStart: Float = 1
    private var rotationStart: Float = 0

    // MARK: - Lifecycle

    override init() {
        super.init()
        configureScene()
        configureGestures()
        refreshTorchAvailability()
    }

    private func configureScene() {
        sceneView.automaticallyUpdatesLighting = false
        sceneView.autoenablesDefaultLighting = false
        sceneView.antialiasingMode = .multisampling4X
        sceneView.preferredFramesPerSecond = 60
        sceneView.session.delegate = self
        sceneView.backgroundColor = .black

        container.isHidden = true
        planeNode.eulerAngles = SCNVector3(-Float.pi / 2, 0, 0)
        container.addChildNode(flipNode)
        flipNode.addChildNode(planeNode)
        sceneView.scene.rootNode.addChildNode(container)
    }

    private func configureGestures() {
        panGesture = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        panGesture.maximumNumberOfTouches = 1
        panGesture.delegate = self

        pinchGesture = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
        pinchGesture.delegate = self

        rotationGesture = UIRotationGestureRecognizer(target: self, action: #selector(handleRotate(_:)))
        rotationGesture.delegate = self

        tapGesture = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
        tapGesture.delegate = self

        [panGesture, pinchGesture, rotationGesture, tapGesture].forEach {
            sceneView.addGestureRecognizer($0)
        }
    }

    // MARK: - Session

    func start() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .denied, .restricted:
            cameraDenied = true
            return
        default:
            break
        }

        guard ARWorldTrackingConfiguration.isSupported else { return }
        guard !isRunning else { return }

        let configuration = ARWorldTrackingConfiguration()
        configuration.planeDetection = [.horizontal]
        configuration.isAutoFocusEnabled = true
        configuration.environmentTexturing = .none

        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-probe-camera") {
            logCameraCapabilities(for: configuration)
        }
        #endif

        sceneView.session.run(configuration, options: [.resetTracking, .removeExistingAnchors])
        isRunning = true
        refreshTorchAvailability()
    }

    /// Called when the app comes back to the foreground.
    func resume() {
        guard isRunning, let configuration = sceneView.session.configuration else { return }
        sceneView.session.run(configuration)
    }

    /// Called when the app goes to the background — keeps the placement for resume.
    func pause() {
        sceneView.session.pause()
        setTorch(false)
    }

    /// Called when leaving the tracing screen entirely.
    func stop() {
        sceneView.session.pause()
        isRunning = false
        setTorch(false)
    }

    #if DEBUG
    /// `-probe-camera` diagnostics: tells us whether the world-tracking camera
    /// exposes anything other than the wide-angle lens, and whether its zoom can
    /// be configured. This is intentionally log-only.
    private func logCameraCapabilities(for configuration: ARWorldTrackingConfiguration) {
        print("DoodleBug camera probe: world-tracking video formats")
        for format in ARWorldTrackingConfiguration.supportedVideoFormats {
            let size = format.imageResolution
            print("  \(Int(size.width))x\(Int(size.height)) @ \(format.framesPerSecond)fps device=\(format.captureDeviceType.rawValue)")
        }

        if let device = ARWorldTrackingConfiguration.configurableCaptureDeviceForPrimaryCamera {
            print("DoodleBug camera probe: primary device=\(device.deviceType.rawValue) zoom=\(device.videoZoomFactor) range=\(device.minAvailableVideoZoomFactor)...\(device.maxAvailableVideoZoomFactor)")
        } else {
            print("DoodleBug camera probe: configurableCaptureDeviceForPrimaryCamera is nil")
        }
    }
    #endif

    // MARK: - Image / material

    func apply(image: UIImage, opacity: Double) {
        currentImage = image
        currentOpacity = CGFloat(min(max(opacity, 0), 1))

        let aspect = image.size.width / max(image.size.height, 1)
        if planeGeometry == nil || abs(aspect - planeAspect) > 0.0005 {
            buildGeometry(aspect: aspect)
        }
        updateMaterial()
    }

    func setOpacity(_ opacity: Double) {
        currentOpacity = CGFloat(min(max(opacity, 0), 1))
        updateMaterial()
    }

    private func buildGeometry(aspect: CGFloat) {
        planeAspect = aspect
        let longSide: CGFloat = 0.27 // metres — roughly A4 width; pinch to fit your paper
        let width = aspect >= 1 ? longSide : longSide * aspect
        let height = aspect >= 1 ? longSide / aspect : longSide

        let plane = SCNPlane(width: width, height: height)
        let material = makeMaterial()
        plane.materials = [material]
        planeGeometry = plane
        planeNode.geometry = plane
    }

    private func makeMaterial() -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.isDoubleSided = true
        material.blendMode = .alpha
        material.writesToDepthBuffer = false
        material.readsFromDepthBuffer = false
        material.transparency = currentOpacity
        material.diffuse.minificationFilter = .linear
        material.diffuse.magnificationFilter = .linear
        material.diffuse.mipFilter = .linear
        material.diffuse.contents = currentImage
        return material
    }

    private func updateMaterial() {
        guard let material = planeGeometry?.firstMaterial else { return }
        material.diffuse.contents = currentImage
        material.transparency = currentOpacity
    }

    // MARK: - Placement

    func place(at point: CGPoint) {
        guard planeGeometry != nil,
              let frame = sceneView.session.currentFrame else { return }

        if placementMode != .editing {
            setPlacementMode(.editing)
        }

        let cameraYaw = frame.camera.eulerAngles.y
        var position: SIMD3<Float>

        if sceneView.bounds.width > 1,
           let query = sceneView.raycastQuery(
                from: point,
                allowing: .estimatedPlane,
                alignment: .horizontal
           ),
           let hit = sceneView.session.raycast(query).first {
            let column = hit.worldTransform.columns.3
            position = SIMD3<Float>(column.x, column.y, column.z)
        } else {
            position = gazePosition(frame: frame)
        }

        container.simdPosition = position
        container.eulerAngles = SCNVector3(0, cameraYaw, 0)
        container.simdScale = SIMD3<Float>(repeating: 1)
        flipNode.scale = SCNVector3(1, 1, 1)
        container.isHidden = false

        didPlace = true
        placementTransform = container.simdWorldTransform
        lockedWorldTransform = nil

        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    /// Places the outline at the centre of the screen, or on the assumed desk
    /// plane when ARKit has not found a surface yet.
    func placeAtScreenCentre() {
        let centre = CGPoint(x: sceneView.bounds.midX, y: sceneView.bounds.midY)
        place(at: centre)
    }

    /// Where the phone is looking, projected onto a desk roughly 30 cm below
    /// the camera. Never leaves a placement floating out of reach.
    private func gazePosition(frame: ARFrame) -> SIMD3<Float> {
        let camera = frame.camera.transform
        let origin = SIMD3<Float>(
            camera.columns.3.x,
            camera.columns.3.y,
            camera.columns.3.z
        )
        var forward = SIMD3<Float>(
            -camera.columns.2.x,
            -camera.columns.2.y,
            -camera.columns.2.z
        )
        if simd_length(forward) < 0.001 {
            forward = SIMD3<Float>(0, 0, -1)
        } else {
            forward = simd_normalize(forward)
        }

        let deskY = origin.y - 0.30
        var distance: Float = 0.45
        if forward.y < -0.05 {
            let t = (deskY - origin.y) / forward.y
            if t.isFinite {
                distance = min(max(t, 0.30), 1.0)
            }
        }

        var position = origin + forward * distance
        position.y = deskY
        return position
    }

    /// Removes the outline from the canvas but keeps the loaded image, so Place
    /// can put the same reference back. Used by Clear and when a new image is
    /// picked.
    func resetPlacement() {
        setPlacementMode(.editing)
        didPlace = false
        placementTransform = nil
        lockedWorldTransform = nil
        container.isHidden = true
    }

    func clear() {
        setPlacementMode(.editing)
        currentImage = nil
        planeGeometry?.firstMaterial?.diffuse.contents = nil
        container.isHidden = true
        container.simdScale = SIMD3<Float>(repeating: 1)
        flipNode.scale = SCNVector3(1, 1, 1)
        placementTransform = nil
        lockedWorldTransform = nil
        didPlace = false
    }

    // MARK: - Transform actions

    func flipHorizontally() {
        flipNode.scale.x *= -1
    }

    /// Moves the outline in fixed steps across the surface. `away` is positive
    /// when moving towards the top of the screen.
    func nudge(right: Int, away: Int) {
        guard didPlace, placementMode == .editing else { return }
        let step: Float = 0.02
        let start = container.simdWorldPosition
        let basis = surfaceBasis(at: start) ?? cameraBasis(for: start)
        let moved = start
            + basis.right * (Float(right) * step)
            + basis.up * (Float(away) * step)
        container.simdPosition = SIMD3<Float>(moved.x, start.y, moved.z)
    }

    // MARK: - Screen-relative surface movement

    /// Projects the on-screen right/up directions onto the plane under the
    /// outline. Deriving movement from the rendered view (instead of the
    /// camera's local axes) keeps the arrow pad and dragging aligned with what
    /// the user actually sees, in any device orientation.
    private func surfaceBasis(at worldPosition: SIMD3<Float>) -> SurfaceBasis? {
        let bounds = sceneView.bounds
        guard bounds.width > 120, bounds.height > 120 else { return nil }

        let projected = sceneView.projectPoint(
            SCNVector3(worldPosition.x, worldPosition.y, worldPosition.z)
        )
        guard projected.z.isFinite, projected.z >= 0, projected.z <= 1 else { return nil }

        let inset: CGFloat = 48
        let anchor = CGPoint(
            x: min(max(CGFloat(projected.x), inset), bounds.width - inset),
            y: min(max(CGFloat(projected.y), inset), bounds.height - inset)
        )
        let sample: CGFloat = 36

        guard let centerHit = pointOnPlane(at: anchor, planeY: worldPosition.y),
              let rightHit = pointOnPlane(
                at: CGPoint(x: anchor.x + sample, y: anchor.y),
                planeY: worldPosition.y
              ),
              let upHit = pointOnPlane(
                at: CGPoint(x: anchor.x, y: anchor.y - sample),
                planeY: worldPosition.y
              ) else { return nil }

        let rightVector = rightHit - centerHit
        let upVector = upHit - centerHit
        let rightLength = simd_length(rightVector)
        let upLength = simd_length(upVector)

        // When the plane is almost edge-on the sample lands metres away, so
        // fall back rather than letting the image jump.
        guard rightLength > 0.0005, upLength > 0.0005,
              rightLength < 0.5, upLength < 0.5 else { return nil }

        return SurfaceBasis(
            right: rightVector / rightLength,
            up: upVector / upLength,
            metersPerPointX: rightLength / Float(sample),
            metersPerPointY: upLength / Float(sample)
        )
    }

    /// Intersects the ray through a screen point with a horizontal plane.
    private func pointOnPlane(at screenPoint: CGPoint, planeY: Float) -> SIMD3<Float>? {
        let near = sceneView.unprojectPoint(
            SCNVector3(Float(screenPoint.x), Float(screenPoint.y), 0)
        )
        let far = sceneView.unprojectPoint(
            SCNVector3(Float(screenPoint.x), Float(screenPoint.y), 1)
        )
        let origin = SIMD3<Float>(near.x, near.y, near.z)
        let direction = SIMD3<Float>(far.x - near.x, far.y - near.y, far.z - near.z)

        guard abs(direction.y) > 0.0001 else { return nil }
        let t = (planeY - origin.y) / direction.y
        guard t.isFinite, t > 0 else { return nil }
        return origin + direction * t
    }

    /// Fallback basis from the camera pose, used when the screen projection is
    /// degenerate (for example if the outline is behind the phone).
    private func cameraBasis(for worldPosition: SIMD3<Float>) -> SurfaceBasis {
        let axes = cameraPlanarAxes()
        let fov = Float(sceneView.pointOfView?.camera?.fieldOfView ?? 60) * .pi / 180
        let height = Float(max(sceneView.bounds.height, 1))

        var distance: Float = 0.5
        if let frame = sceneView.session.currentFrame {
            let c = frame.camera.transform.columns.3
            distance = max(
                simd_distance(
                    SIMD3<Float>(c.x, c.y, c.z),
                    SIMD3<Float>(worldPosition.x, worldPosition.y, worldPosition.z)
                ),
                0.2
            )
        }

        let metersPerPoint = min(max(2 * distance * tan(fov / 2) / height, 0.00005), 0.02)
        return SurfaceBasis(
            right: axes.right,
            up: axes.forward,
            metersPerPointX: metersPerPoint,
            metersPerPointY: metersPerPoint
        )
    }

    private func cameraPlanarAxes() -> (right: SIMD3<Float>, forward: SIMD3<Float>) {
        guard let frame = sceneView.session.currentFrame else {
            return (SIMD3<Float>(1, 0, 0), SIMD3<Float>(0, 0, -1))
        }
        let m = frame.camera.transform
        var right = SIMD3<Float>(m.columns.0.x, 0, m.columns.0.z)
        var forward = SIMD3<Float>(-m.columns.2.x, 0, -m.columns.2.z)
        right = simd_length(right) > 0.001 ? simd_normalize(right) : SIMD3<Float>(1, 0, 0)
        forward = simd_length(forward) > 0.001 ? simd_normalize(forward) : SIMD3<Float>(0, 0, -1)
        return (right, forward)
    }

    /// Returns `false` when the requested mode could not be applied. The only
    /// failure case is locking before the AR camera node is available.
    @discardableResult
    func setPlacementMode(_ mode: PlacementMode) -> Bool {
        guard mode != placementMode else { return true }

        switch mode {
        case .editing:
            reattachToWorld()
            setGestures(enabled: true)
        case .frozen:
            reattachToWorld()
            setGestures(enabled: false)
        case .locked:
            guard pinToCamera() else { return false }
            setGestures(enabled: false)
        }

        placementMode = mode
        return true
    }

    private func setGestures(enabled: Bool) {
        panGesture.isEnabled = enabled
        pinchGesture.isEnabled = enabled
        rotationGesture.isEnabled = enabled
        tapGesture.isEnabled = enabled
    }

    /// Reparent the outline from the camera back into world space, restoring
    /// the transform it had when drawing mode began.
    private func reattachToWorld() {
        guard container.parent !== sceneView.scene.rootNode else { return }
        container.removeFromParentNode()
        sceneView.scene.rootNode.addChildNode(container)
        if let transform = lockedWorldTransform {
            container.simdWorldTransform = transform
        }
        lockedWorldTransform = nil
    }

    /// Pin the outline to the current camera pose. It stays in exactly the same
    /// screen position while ARKit keeps moving the live camera feed behind it.
    private func pinToCamera() -> Bool {
        guard didPlace,
              container.parent === sceneView.scene.rootNode,
              let cameraNode = sceneView.pointOfView else { return false }

        let world = container.simdWorldTransform
        lockedWorldTransform = world

        let relative = simd_mul(simd_inverse(cameraNode.simdWorldTransform), world)
        container.removeFromParentNode()
        cameraNode.addChildNode(container)
        container.simdTransform = relative
        return true
    }

    // MARK: - Torch

    private func refreshTorchAvailability() {
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) else {
            torchAvailable = false
            return
        }
        torchAvailable = device.hasTorch && device.isTorchAvailable
    }

    func toggleTorch() {
        setTorch(!isTorchOn)
    }

    private func setTorch(_ on: Bool) {
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              device.hasTorch else {
            isTorchOn = false
            return
        }
        do {
            try device.lockForConfiguration()
            device.torchMode = on ? .on : .off
            isTorchOn = device.torchMode == .on
            device.unlockForConfiguration()
        } catch {
            isTorchOn = false
        }
    }

    // MARK: - Gestures

    @objc private func handleTap(_ gesture: UITapGestureRecognizer) {
        guard placementMode == .editing else { return }
        place(at: gesture.location(in: sceneView))
    }

    @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
        guard didPlace, placementMode == .editing else { return }

        switch gesture.state {
        case .began:
            panStartWorld = container.simdWorldPosition
            panBasis = surfaceBasis(at: panStartWorld) ?? cameraBasis(for: panStartWorld)
        case .changed:
            // Screen-space drag translated onto the surface. This does not need
            // a raycast hit, so it works even when ARKit has no plane yet.
            guard let basis = panBasis else { return }
            let t = gesture.translation(in: sceneView)
            let delta = basis.right * (Float(t.x) * basis.metersPerPointX)
                + basis.up * (Float(-t.y) * basis.metersPerPointY)
            let target = panStartWorld + delta
            container.simdPosition = SIMD3<Float>(target.x, panStartWorld.y, target.z)
        default:
            panBasis = nil
        }
    }

    @objc private func handlePinch(_ gesture: UIPinchGestureRecognizer) {
        guard didPlace, placementMode == .editing else { return }

        switch gesture.state {
        case .began:
            scaleStart = container.simdScale.x
        case .changed:
            let value = min(max(scaleStart * Float(gesture.scale), 0.15), 6)
            container.simdScale = SIMD3<Float>(repeating: value)
        default:
            break
        }
    }

    @objc private func handleRotate(_ gesture: UIRotationGestureRecognizer) {
        guard didPlace, placementMode == .editing else { return }

        switch gesture.state {
        case .began:
            rotationStart = container.eulerAngles.y
        case .changed:
            // UIRotationGestureRecognizer is clockwise-positive; SceneKit's
            // positive Y rotation on a downward-facing plane is anticlockwise.
            container.eulerAngles.y = rotationStart - Float(gesture.rotation)
        default:
            break
        }
    }
}

// MARK: - ARSessionDelegate

extension ARSceneController: ARSessionDelegate {
    /// ARKit calls its delegates on the main thread; the hop makes that explicit
    /// for the concurrency checker.
    nonisolated func session(_ session: ARSession, didFailWithError error: Error) {
        guard let arError = error as? ARError, arError.code == .cameraUnauthorized else { return }
        Task { @MainActor [weak self] in
            self?.cameraDenied = true
            self?.isRunning = false
        }
    }
}

// MARK: - UIGestureRecognizerDelegate

extension ARSceneController: UIGestureRecognizerDelegate {
    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        let pinchAndRotate =
            (gestureRecognizer is UIPinchGestureRecognizer && otherGestureRecognizer is UIRotationGestureRecognizer) ||
            (gestureRecognizer is UIRotationGestureRecognizer && otherGestureRecognizer is UIPinchGestureRecognizer)
        return pinchAndRotate
    }
}
