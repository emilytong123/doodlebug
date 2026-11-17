import SwiftUI
import ARKit
import UIKit
import PhotosUI

struct TraceView: View {
    @ObservedObject private var model: AppModel
    @ObservedObject private var ar: ARSceneController

    @State private var showPlacedHint = false
    @State private var showHelp = false
    @State private var modeHint: String?
    @State private var modeHintTask: Task<Void, Never>?
    @State private var didClearCanvas = false

    @State private var pickerItem: PhotosPickerItem?
    @State private var showLibrary = false
    @State private var showCamera = false
    @State private var isLoadingImage = false
    @State private var errorMessage: String?

    // Simulator-only stand-ins so the HUD can be built without a device.
    @State private var mockPlaced = false
    @State private var mockOffset: CGSize = .zero
    @State private var mockScale: CGFloat = 1
    @State private var mockRotation: Angle = .zero
    @State private var mockFlip: CGFloat = 1

    init(model: AppModel) {
        _model = ObservedObject(wrappedValue: model)
        _ar = ObservedObject(wrappedValue: model.ar)
    }

    private var usesAR: Bool { ARWorldTrackingConfiguration.isSupported }
    private var isPlaced: Bool { usesAR ? ar.didPlace : mockPlaced }
    private var hasImage: Bool { model.sourceImage != nil }

    var body: some View {
        arContent
            .preferredColorScheme(.dark)
            .statusBarHidden(true)
            .sheet(isPresented: $showHelp) {
                HelpView()
            }
            .photosPicker(
                isPresented: $showLibrary,
                selection: $pickerItem,
                matching: .images,
                photoLibrary: .shared()
            )
            .onChange(of: pickerItem) { item in
                guard let item else { return }
                load(item)
            }
            .fullScreenCover(isPresented: $showCamera) {
                CameraPicker { image in
                    ingest(image)
                }
                .ignoresSafeArea()
            }
            .alert(
                "Couldn't open that image",
                isPresented: Binding(
                    get: { errorMessage != nil },
                    set: { if !$0 { errorMessage = nil } }
                )
            ) {
                Button("OK", role: .cancel) { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
            .overlay {
                if isLoadingImage {
                    ProgressView()
                        .controlSize(.large)
                        .tint(Theme.salmon)
                        .padding(22)
                        .glassPanel(cornerRadius: 18)
                }
            }
            .overlay(alignment: .top) {
                if let modeHint {
                    HStack(spacing: 8) {
                        Image(systemName: "info.circle.fill")
                            .font(.system(size: 12, weight: .semibold))
                        Text(modeHint)
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .multilineTextAlignment(.center)
                    }
                    .foregroundStyle(.white.opacity(0.92))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(.ultraThinMaterial, in: Capsule())
                    .overlay(Capsule().strokeBorder(Theme.stroke, lineWidth: 1))
                    .padding(.horizontal, 18)
                    .padding(.top, 58)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .allowsHitTesting(false)
                    .zIndex(4)
                }
            }
    }

    // MARK: - Scene

    private var arContent: some View {
        ZStack {
            if usesAR {
                ARViewContainer(sceneView: ar.sceneView)
                    .ignoresSafeArea()
            } else {
                MockSceneView(
                    image: model.renderImage,
                    opacity: model.opacity,
                    locked: !model.isEditing,
                    placed: $mockPlaced,
                    offset: $mockOffset,
                    scale: $mockScale,
                    rotation: $mockRotation,
                    flip: $mockFlip
                )
            }

            scrim
                .allowsHitTesting(false)

            if !ar.cameraDenied {
                hud
            }

            if usesAR && ar.cameraDenied {
                cameraDeniedOverlay
            }
        }
        .onAppear {
            let arguments = ProcessInfo.processInfo.arguments
            if usesAR {
                ar.start()
            } else if arguments.contains("-demo-cleared") {
                clearCanvas()
            } else if arguments.contains("-demo-placed")
                || arguments.contains("-demo-frozen")
                || arguments.contains("-demo-locked")
                || arguments.contains("-demo-spongebob") {
                place()
                if arguments.contains("-demo-frozen") {
                    model.toggleFreeze()
                }
                if arguments.contains("-demo-locked") {
                    model.lockForDrawing()
                }
            }
            #if DEBUG
            // `-trace-help` opens the trace help sheet directly.
            if ProcessInfo.processInfo.arguments.contains("-trace-help") {
                showHelp = true
            }
            #endif
        }
        .onDisappear { if usesAR { ar.stop() } }
        .onChange(of: isPlaced) { placed in
            guard placed else { return }
            didClearCanvas = false
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                showPlacedHint = true
            }
            Task {
                try? await Task.sleep(nanoseconds: 2_400_000_000)
                withAnimation(.easeOut(duration: 0.3)) {
                    showPlacedHint = false
                }
            }
        }
    }

    private var scrim: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [.black.opacity(0.48), .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: 170)
            Spacer(minLength: 0)
            LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .top, endPoint: .bottom)
                .frame(height: 280)
        }
        .ignoresSafeArea()
        .opacity(model.isLocked ? 0 : (model.showUI ? 1 : 0.35))
        .animation(.easeInOut(duration: 0.25), value: model.showUI)
        .animation(.easeInOut(duration: 0.25), value: model.isLocked)
    }

    // MARK: - HUD

    private var hud: some View {
        VStack(spacing: 0) {
            if model.showUI {
                topBar

                if model.isProcessing {
                    processingPill
                        .padding(.top, 10)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }

                if showPlacedHint && model.isEditing {
                    placedHint
                        .padding(.top, 10)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }

            Spacer(minLength: 12)

            if hasImage {
                if model.showUI && !isPlaced && model.isEditing {
                    placementHint
                        .padding(.horizontal, 12)
                        .padding(.bottom, 10)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }

                if model.showUI {
                    controlPanel
                        .padding(.horizontal, 12)
                        .padding(.bottom, 8)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            } else {
                if model.showUI {
                    emptyImageCard
                        .padding(.horizontal, 12)
                        .padding(.bottom, 8)
                        .transition(.opacity.combined(with: .scale(scale: 0.97)))
                }
                Spacer(minLength: 12)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .bottomTrailing) {
            if model.isLocked {
                Button {
                    unlockDrawing()
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "lock.open.fill")
                            .font(.system(size: 13, weight: .bold))
                        Text("Unlock")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                    }
                    .foregroundStyle(Theme.gold)
                    .padding(.horizontal, 14)
                    .frame(height: 40)
                    .background(.ultraThinMaterial, in: Capsule())
                    .overlay(Capsule().strokeBorder(Theme.gold.opacity(0.35), lineWidth: 1))
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Unlock drawing")
                .padding(.trailing, 16)
                .padding(.bottom, 20)
                .transition(.scale.combined(with: .opacity))
            } else if !model.showUI {
                Button {
                    withAnimation(.easeInOut(duration: 0.25)) { model.showUI = true }
                } label: {
                    Image(systemName: "chevron.up")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Theme.gold)
                        .frame(width: 44, height: 44)
                        .background(.ultraThinMaterial, in: Circle())
                        .overlay(Circle().strokeBorder(Theme.gold.opacity(0.35), lineWidth: 1))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Show controls")
                .padding(.trailing, 16)
                .padding(.bottom, 20)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: model.showUI)
        .animation(.easeInOut(duration: 0.25), value: model.isLocked)
        .animation(.easeInOut(duration: 0.2), value: isPlaced)
        .animation(.easeInOut(duration: 0.22), value: hasImage)
    }

    private var topBar: some View {
        VStack(spacing: 9) {
            HStack(spacing: 8) {
                GlassIconButton(systemName: "chevron.left", label: "Back to home") {
                    model.close()
                }

                Spacer(minLength: 0)

                if usesAR && ar.torchAvailable {
                    GlassIconButton(
                        systemName: ar.isTorchOn ? "flashlight.on.fill" : "flashlight.off.fill",
                        isActive: ar.isTorchOn,
                        label: ar.isTorchOn ? "Turn flashlight off" : "Turn flashlight on"
                    ) {
                        ar.toggleTorch()
                    }
                }

                if isPlaced {
                    GlassIconButton(
                        systemName: "snowflake",
                        isActive: model.isFrozen,
                        label: model.isFrozen ? "Unfreeze outline" : "Freeze outline"
                    ) {
                        toggleFreeze()
                    }

                    GlassIconButton(
                        systemName: model.isLocked ? "lock.fill" : "lock.open",
                        isActive: model.isLocked,
                        label: model.isLocked ? "Unlock drawing" : "Lock for drawing"
                    ) {
                        lockForDrawing()
                    }
                }

                GlassIconButton(systemName: "questionmark", label: "How to use") {
                    showHelp = true
                }
            }

            if hasImage {
                ModePicker(mode: $model.mode)
                    .frame(maxWidth: 340)
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 6)
    }

    private var processingPill: some View {
        HStack(spacing: 8) {
            ProgressView()
                .controlSize(.small)
                .tint(Theme.salmon)
            Text("Rendering \(model.mode.title.lowercased())…")
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.9))
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.stroke, lineWidth: 1))
    }

    private var placedHint: some View {
        HStack(spacing: 8) {
            Image(systemName: "hand.draw.fill")
                .font(.system(size: 12, weight: .semibold))
            Text("Drag, pinch and twist — or use the arrows to fine-tune")
                .font(.system(size: 12, weight: .medium, design: .rounded))
        }
        .foregroundStyle(.white.opacity(0.92))
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.stroke, lineWidth: 1))
    }

    private var placementHint: some View {
        HStack(spacing: 11) {
            Image(systemName: didClearCanvas ? "arrow.uturn.backward.circle.fill" : "hand.tap.fill")
                .font(.system(size: 17))
                .foregroundStyle(Theme.gold)

            VStack(alignment: .leading, spacing: 2) {
                Text(didClearCanvas ? "Reference cleared" : "Point at your paper")
                    .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                Text(
                    didClearCanvas
                        ? "Tap anywhere or press Place to put the same picture back."
                        : "Tap anywhere to place it — or press Place below."
                )
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .glassPanel(cornerRadius: 18)
    }

    private var emptyImageCard: some View {
        VStack(spacing: 16) {
            Image(systemName: "photo.on.rectangle.angled")
                .font(.system(size: 29, weight: .light))
                .foregroundStyle(Theme.gold)
                .frame(width: 62, height: 62)
                .background(Circle().fill(Theme.gold.opacity(0.1)))
                .overlay(Circle().strokeBorder(Theme.gold.opacity(0.28), lineWidth: 1))

            VStack(spacing: 5) {
                Text("No reference image")
                    .font(.system(size: 19, weight: .bold, design: .rounded))
                Text("Pick a picture to trace — the outline will float on your paper.")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 10) {
                Button {
                    showLibrary = true
                } label: {
                    PrimaryLabel(title: "Choose photo", systemImage: "photo")
                }
                .buttonStyle(.plain)

                if CameraPicker.isAvailable {
                    Button {
                        showCamera = true
                    } label: {
                        Label("Camera", systemImage: "camera")
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    .frame(maxWidth: 132)
                }
            }
        }
        .padding(20)
        .glassPanel(cornerRadius: 24)
    }

    private var controlPanel: some View {
        VStack(spacing: 4) {
            HStack(spacing: 0) {
                Button {
                    withAnimation(.easeInOut(duration: 0.25)) { model.showUI = false }
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Theme.gold)
                        .frame(width: 36, height: 26, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Minimize controls")

                Spacer(minLength: 0)
            }
            .frame(height: 26)
            .padding(.top, 4)

            SliderRow(
                title: "Opacity",
                value: opacityBinding,
                range: 0.05...1,
                readout: "\(Int((model.opacity * 100).rounded()))%"
            )

            if model.mode.showsDetail {
                SliderRow(
                    title: model.mode.detailTitle,
                    value: detailBinding,
                    range: 0...1,
                    readout: "\(Int((model.detail * 100).rounded()))"
                )
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }

            HStack(alignment: .top, spacing: 12) {
                NudgePad(enabled: isPlaced && model.isEditing) { right, away in
                    nudge(right: right, away: away)
                }

                VStack(spacing: 3) {
                    SheetAction(title: "Place", systemName: "viewfinder", prominent: true) {
                        place()
                    }
                    SheetAction(title: "Flip", systemName: "arrow.left.and.right") {
                        flip()
                    }
                    SheetAction(title: "Clear", systemName: "trash") {
                        clearCanvas()
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.top, 6)
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 10)
        .glassPanel()
        .animation(.easeInOut(duration: 0.2), value: model.mode)
        .animation(.easeInOut(duration: 0.2), value: model.placementMode)
    }

    private var cameraDeniedOverlay: some View {
        ZStack {
            Color.black.opacity(0.62).ignoresSafeArea()
            EmptyStateCard(
                systemImage: "camera.fill",
                title: "Camera access is off",
                message: "DoodleBug needs the camera to lay the outline over your paper. Enable camera access in Settings and try again.",
                primaryTitle: "Open Settings",
                primaryAction: { openSettings() },
                secondaryTitle: "Back"
            ) {
                model.close()
            }
        }
        .transition(.opacity)
        .zIndex(5)
    }

    // MARK: - Actions

    private func place() {
        didClearCanvas = false
        guard !usesAR else {
            model.placeInFront()
            return
        }
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
            mockPlaced = true
            mockOffset = .zero
            mockScale = 1
            mockRotation = .zero
            mockFlip = 1
            model.placementMode = .editing
        }
    }

    private func nudge(right: Int, away: Int) {
        guard isPlaced, model.isEditing else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()

        if usesAR {
            ar.nudge(right: right, away: away)
        } else {
            withAnimation(.easeOut(duration: 0.12)) {
                mockOffset.width += CGFloat(right) * 12
                mockOffset.height -= CGFloat(away) * 12
            }
        }
    }

    private func toggleFreeze() {
        let wasFrozen = model.isFrozen
        showPlacedHint = false
        withAnimation(.easeInOut(duration: 0.2)) {
            model.toggleFreeze()
        }
        showModeHint(
            wasFrozen
                ? "Adjusting again."
                : "Frozen to the paper — slide the paper to line it up."
        )
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    private func lockForDrawing() {
        guard isPlaced else { return }
        showPlacedHint = false
        withAnimation(.easeInOut(duration: 0.25)) {
            model.lockForDrawing()
        }
        showModeHint("Locked for drawing — the outline won't move.")
        UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
    }

    private func unlockDrawing() {
        withAnimation(.easeInOut(duration: 0.25)) {
            model.unlock()
        }
        showModeHint("Unlocked — re-place if the paper moved.")
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    private func showModeHint(_ text: String) {
        modeHintTask?.cancel()
        withAnimation(.easeOut(duration: 0.18)) {
            modeHint = text
        }
        modeHintTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_400_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeIn(duration: 0.25)) {
                modeHint = nil
            }
        }
    }

    /// Clears the outline from the canvas but keeps the reference loaded, so the
    /// same picture can be put back with a tap or Place. Going back home is how
    /// you choose a different picture.
    private func clearCanvas() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        showPlacedHint = false
        didClearCanvas = true
        resetMock()
        model.clearCanvas()
    }

    private func load(_ item: PhotosPickerItem) {
        isLoadingImage = true
        Task { @MainActor in
            defer {
                isLoadingImage = false
                pickerItem = nil
            }
            do {
                guard let data = try await item.loadTransferable(type: Data.self),
                      let image = UIImage(data: data) else {
                    errorMessage = "That file doesn't look like a photo we can read. Try a JPG, PNG or HEIC image."
                    return
                }
                ingest(image)
            } catch {
                errorMessage = "Something went wrong reading that photo. Please try another one."
            }
        }
    }

    private func ingest(_ image: UIImage) {
        guard usesAR else {
            begin(with: image)
            return
        }
        CameraAccess.request { granted in
            guard granted else {
                errorMessage = "DoodleBug needs camera access to trace. Enable it in Settings and try again."
                return
            }
            begin(with: image)
        }
    }

    private func begin(with image: UIImage) {
        showPlacedHint = false
        didClearCanvas = false
        resetMock()
        model.begin(with: image)
    }

    private func resetMock() {
        mockPlaced = false
        mockOffset = .zero
        mockScale = 1
        mockRotation = .zero
        mockFlip = 1
    }

    private func flip() {
        if usesAR {
            ar.flipHorizontally()
        } else {
            withAnimation(.easeOut(duration: 0.18)) { mockFlip *= -1 }
        }
    }

    // MARK: - Bindings & helpers

    private var opacityBinding: Binding<Double> {
        Binding(get: { model.opacity }, set: { model.opacity = $0 })
    }

    private var detailBinding: Binding<Double> {
        Binding(get: { model.detail }, set: { model.detail = $0 })
    }

    private func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}
