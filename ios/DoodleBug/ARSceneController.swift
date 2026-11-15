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

    private var isLocked = false
    private var isRunning = false
    private var placementTransform: simd_float4x4?

    private var panGesture: UIPanGestureRecognizer!
    private var pinchGesture: UIPinchGestureRecognizer!
    private var rotationGesture: UIRotationGestureRecognizer!
    private var tapGesture: UITapGestureRecognizer!

    private var panStartWorld = SIMD3<Float>(repeating: 0)
    private var panAxes: (right: SIMD3<Float>, forward: SIMD3<Float>) = (
        SIMD3<Float>(1, 0, 0),
        SIMD3<Float>(0, 0, -1)
    )
    private var panMetersPerPoint: Float = 0.001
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

    /// Starts over with no placement — used when a new image is picked.
    func resetPlacement() {
        didPlace = false
        placementTransform = nil
        container.isHidden = true
    }

    func clear() {
        currentImage = nil
        planeGeometry?.firstMaterial?.diffuse.contents = nil
        container.isHidden = true
        container.simdScale = SIMD3<Float>(repeating: 1)
        flipNode.scale = SCNVector3(1, 1, 1)
        placementTransform = nil
        didPlace = false
    }

    // MARK: - Transform actions

    func resetFit() {
        guard let transform = placementTransform else { return }
        container.simdWorldTransform = transform
        container.simdScale = SIMD3<Float>(repeating: 1)
        flipNode.scale = SCNVector3(1, 1, 1)
    }

    func flipHorizontally() {
        flipNode.scale.x *= -1
    }

    /// Moves the outline in fixed steps across the surface, relative to where
    /// the phone is pointing. `away` is positive when moving further from you.
    func nudge(right: Int, away: Int) {
        guard didPlace, !isLocked else { return }
        let step: Float = 0.02
        let axes = cameraPlanarAxes()
        let start = container.simdWorldPosition
        let moved = start
            + axes.right * (Float(right) * step)
            + axes.forward * (Float(away) * step)
        container.simdPosition = SIMD3<Float>(moved.x, start.y, moved.z)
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

    private func metersPerPoint(for worldPosition: SIMD3<Float>) -> Float {
        guard let frame = sceneView.session.currentFrame else { return 0.001 }
        let c = frame.camera.transform.columns.3
        let camera = SIMD3<Float>(c.x, c.y, c.z)
        let distance = max(simd_distance(camera, worldPosition), 0.2)
        let fov = Float(sceneView.pointOfView?.camera?.fieldOfView ?? 60) * .pi / 180
        let height = Float(max(sceneView.bounds.height, 1))
        let value = 2 * distance * tan(fov / 2) / height
        return min(max(value, 0.00005), 0.02)
    }

    func rotateQuarterTurn() {
        container.eulerAngles.y -= .pi / 2
    }

    func setLocked(_ locked: Bool) {
        isLocked = locked
        panGesture.isEnabled = !locked
        pinchGesture.isEnabled = !locked
        rotationGesture.isEnabled = !locked
        tapGesture.isEnabled = !locked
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
        guard !isLocked else { return }
        place(at: gesture.location(in: sceneView))
    }

    @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
        guard didPlace, !isLocked else { return }

        switch gesture.state {
        case .began:
            panStartWorld = container.simdWorldPosition
            panAxes = cameraPlanarAxes()
            panMetersPerPoint = metersPerPoint(for: panStartWorld)
        case .changed:
            // Screen-space drag translated onto the surface. This does not need
            // a raycast hit, so it works even when ARKit has no plane yet.
            let t = gesture.translation(in: sceneView)
            let delta = panAxes.right * (Float(t.x) * panMetersPerPoint)
                + panAxes.forward * (Float(-t.y) * panMetersPerPoint)
            let target = panStartWorld + delta
            container.simdPosition = SIMD3<Float>(target.x, panStartWorld.y, target.z)
        default:
            break
        }
    }

    @objc private func handlePinch(_ gesture: UIPinchGestureRecognizer) {
        guard didPlace, !isLocked else { return }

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
        guard didPlace, !isLocked else { return }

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
