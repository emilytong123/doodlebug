import SwiftUI
import ARKit
import UIKit

struct TraceView: View {
    @ObservedObject private var model: AppModel
    @ObservedObject private var ar: ARSceneController

    @State private var showPlacedHint = false
    @State private var showHelp = false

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

    var body: some View {
        arContent
            .preferredColorScheme(.dark)
            .statusBarHidden(true)
            .sheet(isPresented: $showHelp) {
                HelpView()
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
                    locked: model.locked,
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
            if usesAR {
                ar.start()
            } else if ProcessInfo.processInfo.arguments.contains("-demo-placed")
                || ProcessInfo.processInfo.arguments.contains("-demo-locked") {
                place()
                if ProcessInfo.processInfo.arguments.contains("-demo-locked") {
                    model.locked = true
                }
            }
        }
        .onDisappear { if usesAR { ar.stop() } }
        .onChange(of: isPlaced) { placed in
            guard placed else { return }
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
        .opacity(model.showUI ? 1 : 0.35)
        .animation(.easeInOut(duration: 0.25), value: model.showUI)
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

                if showPlacedHint && !model.locked {
                    placedHint
                        .padding(.top, 10)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }

            Spacer(minLength: 12)

            if model.showUI && !isPlaced && !model.locked {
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
        }
        .overlay(alignment: .bottomTrailing) {
            if !model.showUI {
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
        .animation(.easeInOut(duration: 0.2), value: isPlaced)
    }

    private var topBar: some View {
        VStack(spacing: 9) {
            HStack(spacing: 8) {
                GlassIconButton(systemName: "xmark", label: "Close") {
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
                        systemName: model.locked ? "lock.fill" : "lock.open",
                        isActive: model.locked,
                        label: model.locked ? "Unlock outline" : "Lock outline"
                    ) {
                        toggleLock()
                    }
                }

                GlassIconButton(systemName: "questionmark", label: "How to use") {
                    showHelp = true
                }
            }

            ModePicker(mode: $model.mode)
                .frame(maxWidth: 340)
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
            Image(systemName: "hand.tap.fill")
                .font(.system(size: 17))
                .foregroundStyle(Theme.gold)

            VStack(alignment: .leading, spacing: 2) {
                Text("Point at your paper")
                    .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                Text("Tap anywhere to place it — or press Place below.")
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
                NudgePad(enabled: isPlaced && !model.locked) { right, away in
                    nudge(right: right, away: away)
                }

                VStack(spacing: 3) {
                    SheetAction(title: "Place", systemName: "viewfinder", prominent: true) {
                        place()
                    }
                    SheetAction(title: "Reset", systemName: "arrow.counterclockwise") {
                        resetFit()
                    }
                    SheetAction(title: "Flip", systemName: "arrow.left.and.right") {
                        flip()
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
        .animation(.easeInOut(duration: 0.2), value: model.locked)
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
            model.locked = false
        }
    }

    private func nudge(right: Int, away: Int) {
        guard isPlaced, !model.locked else { return }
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

    private func toggleLock() {
        if !model.locked {
            showPlacedHint = false
        }
        model.locked.toggle()
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    private func resetFit() {
        guard !usesAR else {
            model.resetFit()
            return
        }
        withAnimation(.easeOut(duration: 0.2)) {
            mockOffset = .zero
            mockScale = 1
            mockRotation = .zero
            mockFlip = 1
        }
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
