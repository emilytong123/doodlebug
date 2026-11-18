import SwiftUI
import PhotosUI
import UIKit
import AVFoundation

struct ARStartView: View {
    @ObservedObject var model: AppModel

    @State private var pickerItem: PhotosPickerItem?
    @State private var isLoading = false
    @State private var showCamera = false
    @State private var showPermissionAlert = false
    @State private var showHelp = false
    @State private var errorMessage: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                homeLink
                header
                steps
                actions
                footnote
            }
            .padding(.horizontal, 22)
            .padding(.top, 34)
            .padding(.bottom, 36)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .background(background)
        .overlay { if isLoading { loadingOverlay } }
        .sheet(isPresented: $showHelp) {
            HelpView()
        }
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
        .alert("Camera access is needed", isPresented: $showPermissionAlert) {
            Button("Open Settings") { openSettings() }
            Button("Not now", role: .cancel) {}
        } message: {
            Text("Allow camera access for DoodleBug in Settings, then come back to trace your picture.")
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
        .onAppear {
            #if DEBUG
            // `-help` opens the sheet directly for UI iteration.
            if ProcessInfo.processInfo.arguments.contains("-help") {
                showHelp = true
            }
            #endif
        }
    }

    // MARK: - Sections

    private var homeLink: some View {
        HStack {
            GlassIconButton(systemName: "chevron.left", label: "Back to feature chooser") {
                withAnimation(.easeInOut(duration: 0.22)) { model.showChooser() }
            }
            Spacer(minLength: 0)
        }
    }

    private var header: some View {
        VStack(spacing: 18) {
            Image("BrandMark")
                .resizable()
                .frame(width: 86, height: 86)
                .clipShape(RoundedRectangle(cornerRadius: 21, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 21, style: .continuous)
                        .strokeBorder(Theme.gold.opacity(0.22), lineWidth: 1)
                )
                .shadow(color: Theme.blue.opacity(0.65), radius: 30, y: 12)

            VStack(spacing: 7) {
                Text("DoodleBug")
                    .font(.system(size: 38, weight: .bold, design: .rounded))
                    .tracking(-0.8)

                Text("AR Projection Page")
                    .font(.system(size: 15.5))
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
                    .lineSpacing(2)
            }
        }
        .padding(.top, 8)
    }

    private var steps: some View {
        VStack(spacing: 0) {
            StepRow(
                initial: "B",
                title: "Bring a reference image",
                detail: "Choose a photo or take a new photo."
            )
            stepDivider
            StepRow(
                initial: "U",
                title: "Uncover the image on your surface",
                detail: "Point your camera at the surface you'll draw on."
            )
            stepDivider
            StepRow(
                initial: "G",
                title: "Grow your vision into reality",
                detail: "Fit the outline to your surface, outline the image, then shade it in."
            )
        }
        .padding(.horizontal, 4)
    }

    private var stepDivider: some View {
        Rectangle()
            .fill(Theme.stroke)
            .frame(height: 1)
            .padding(.vertical, 15)
    }

    private var actions: some View {
        VStack(spacing: 11) {
            PhotosPicker(selection: $pickerItem, matching: .images, photoLibrary: .shared()) {
                PrimaryLabel(title: "Choose a photo", systemImage: "photo.on.rectangle.angled")
            }
            .buttonStyle(.plain)

            if CameraPicker.isAvailable {
                Button {
                    showCamera = true
                } label: {
                    Label("Take a photo", systemImage: "camera")
                }
                .buttonStyle(SecondaryButtonStyle())
            } else {
                Text("Camera capture isn't available in the simulator.")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.muted.opacity(0.75))
            }
        }
    }

    private var footnote: some View {
        VStack(spacing: 14) {
            Button {
                showHelp = true
            } label: {
                Label("How to use DoodleBug", systemImage: "questionmark.circle")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.gold)
            }
            .buttonStyle(.plain)

            HStack(spacing: 8) {
                Image(systemName: "lock.shield")
                    .font(.system(size: 12))
                Text("Photos are processed on this iPhone and never uploaded.")
                    .font(.system(size: 12))
            }
            .foregroundStyle(Theme.muted.opacity(0.75))
            .multilineTextAlignment(.center)
        }
    }

    private var background: some View {
        ZStack {
            Theme.background
            RadialGradient(
                colors: [Theme.blue.opacity(0.55), .clear],
                center: .init(x: 0.5, y: -0.08),
                startRadius: 10,
                endRadius: 460
            )
            RadialGradient(
                colors: [Theme.salmon.opacity(0.10), .clear],
                center: .init(x: 1.02, y: 1.02),
                startRadius: 10,
                endRadius: 400
            )
        }
        .ignoresSafeArea()
    }

    private var loadingOverlay: some View {
        ZStack {
            Color.black.opacity(0.45).ignoresSafeArea()
            VStack(spacing: 12) {
                ProgressView()
                    .controlSize(.large)
                    .tint(Theme.salmon)
                Text("Preparing your picture…")
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.85))
            }
            .padding(24)
            .glassPanel(cornerRadius: 20)
        }
    }

    // MARK: - Actions

    private func load(_ item: PhotosPickerItem) {
        isLoading = true
        Task { @MainActor in
            defer {
                isLoading = false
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
        CameraAccess.request { granted in
            if granted {
                model.begin(with: image)
            } else {
                showPermissionAlert = true
            }
        }
    }

    private func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}

// MARK: - Supporting views

private struct StepRow: View {
    let initial: String
    let title: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            titleText
                .fixedSize(horizontal: false, vertical: true)
            Text(detail)
                .font(.system(size: 13))
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The first letter of the step doubles as the DoodleBug initials, so it
    /// stays bold and coloured while the rest of the title is quieter.
    private var titleText: Text {
        let rest = String(title.dropFirst())
        return Text(initial)
            .font(.system(size: 17, weight: .heavy, design: .rounded))
            .foregroundColor(Theme.salmon)
            + Text(rest)
            .font(.system(size: 15, weight: .semibold, design: .rounded))
            .foregroundColor(.white)
    }
}

// MARK: - Permission helper

enum CameraAccess {
    static func request(_ completion: @escaping (Bool) -> Void) {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            completion(true)
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                DispatchQueue.main.async { completion(granted) }
            }
        default:
            completion(false)
        }
    }
}
