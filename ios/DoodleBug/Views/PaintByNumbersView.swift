import SwiftUI
import PhotosUI
import Photos
import UIKit

struct PaintByNumbersView: View {
    @ObservedObject var model: AppModel

    @State private var options = PaintByNumbersOptions()
    @State private var source: UIImage?
    @State private var result: PaintByNumbersResult?
    @State private var pickerItem: PhotosPickerItem?
    @State private var isProcessing = false
    @State private var errorMessage: String?
    @State private var notice: String?
    @State private var processTask: Task<Void, Never>?
    @State private var page = 0
    @State private var showHelp = false
    @State private var fullscreenImage: UIImage?

    @FocusState private var focusedField: NumberField?

    private enum NumberField: Hashable {
        case width
        case height
        case columns
        case rows
    }

    private let columns = [GridItem(.flexible()), GridItem(.flexible())]

    var body: some View {
        ScrollView {
            ZStack {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { focusedField = nil }

                VStack(spacing: 20) {
                    topBar
                    pageNav

                    if page == 0 {
                        preview
                        imageActions

                        if source != nil {
                            canvasSection
                            mapSection
                            outputActions
                        }
                    } else {
                        paletteSection
                    }

                    footnote
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)
            .padding(.bottom, 36)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.immediately)
        .background(background)
        .overlay { if isProcessing { loadingOverlay } }
        .photosPicker(
            isPresented: Binding(
                get: { pickerItem != nil },
                set: { if !$0 { pickerItem = nil } }
            ),
            selection: $pickerItem,
            matching: .images,
            photoLibrary: .shared()
        )
        .onChange(of: pickerItem) { item in
            guard let item else { return }
            load(item)
        }
        .onChange(of: options) { _ in
            persistSession()
            scheduleRegeneration()
        }
        .onAppear {
            if let session = model.paintSession, source == nil {
                source = session.source
                options = session.options
                result = session.result
            }
            focusedField = nil
        }
        .sheet(isPresented: $showHelp) {
            PaintHelpView()
        }
        .fullScreenCover(
            isPresented: Binding(
                get: { fullscreenImage != nil },
                set: { if !$0 { fullscreenImage = nil } }
            )
        ) {
            if let fullscreenImage {
                FullscreenImageView(image: fullscreenImage)
            }
        }
        .alert(
            "Couldn't build that map",
            isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
        .alert(
            "Done",
            isPresented: Binding(
                get: { notice != nil },
                set: { if !$0 { notice = nil } }
            )
        ) {
            Button("OK", role: .cancel) { notice = nil }
        } message: {
            Text(notice ?? "")
        }
    }

    // MARK: - Sections

    private var topBar: some View {
        HStack(spacing: 10) {
            GlassIconButton(systemName: "chevron.left", label: "Back to feature chooser") {
                withAnimation(.easeInOut(duration: 0.25)) { model.showChooser() }
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("Paint by Numbers")
                    .font(.system(size: 21, weight: .bold, design: .rounded))
                Text("Turn any image into a paint by numbers template.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)

            if result != nil {
                Button {
                    fullscreenImage = result?.worksheet
                    focusedField = nil
                } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 40, height: 40)
                        .background(.ultraThinMaterial, in: Circle())
                        .overlay(Circle().strokeBorder(Theme.stroke, lineWidth: 1))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("View worksheet fullscreen")
            }
        }
    }

    private var pageNav: some View {
        HStack(spacing: 8) {
            pageArrow(systemName: "chevron.left", label: "Canvas map page") {
                withAnimation(.easeOut(duration: 0.2)) { page = 0 }
            }
            .disabled(page == 0)

            Spacer(minLength: 0)

            Text(page == 0 ? "Palette" : "Canvas map")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.muted)

            Spacer(minLength: 0)

            pageArrow(systemName: "chevron.right", label: "Palette page") {
                withAnimation(.easeOut(duration: 0.2)) { page = 1 }
            }
            .disabled(page == 1)
        }
        .padding(7)
        .glassPanel(cornerRadius: 16)
    }

    private func pageArrow(systemName: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 34, height: 34)
                .background(Color.white.opacity(0.08), in: Circle())
                .overlay(Circle().strokeBorder(Theme.stroke, lineWidth: 1))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .opacity(page == 0 ? (systemName == "chevron.left" ? 0.35 : 1) : (systemName == "chevron.right" ? 0.35 : 1))
    }

    private var preview: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Color.white.opacity(0.04))
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Theme.stroke, lineWidth: 1)

            if let result {
                Image(uiImage: result.worksheet)
                    .resizable()
                    .scaledToFit()
                    .padding(14)
            } else if let source {
                Image(uiImage: source)
                    .resizable()
                    .scaledToFit()
                    .padding(14)
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "square.grid.3x3")
                        .font(.system(size: 34, weight: .light))
                        .foregroundStyle(Theme.gold)
                    Text("Your numbered map appears here")
                        .font(.system(size: 13.5, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.muted)
                }
            }
        }
        .frame(height: 280)
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .onTapGesture {
            if result != nil || source != nil {
                fullscreenImage = result?.worksheet ?? source
                focusedField = nil
            }
        }
    }

    private var imageActions: some View {
        PhotosPicker(selection: $pickerItem, matching: .images, photoLibrary: .shared()) {
            PrimaryLabel(
                title: source == nil ? "Choose an image" : "Change image",
                systemImage: "photo.on.rectangle.angled"
            )
        }
        .buttonStyle(.plain)
    }

    private var canvasSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("Your canvas", systemImage: "ruler")

            HStack(spacing: 10) {
                numberField(title: "Width", value: $options.canvasWidth, field: .width)
                numberField(title: "Height", value: $options.canvasHeight, field: .height)
            }

            Picker("Units", selection: $options.unit) {
                ForEach(CanvasUnit.allCases) { unit in
                    Text(unit.label).tag(unit)
                }
            }
            .pickerStyle(.segmented)
            .colorMultiply(Theme.salmon)
        }
        .padding(16)
        .glassPanel(cornerRadius: 20)
    }

    private var mapSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionTitle("Map settings", systemImage: "slider.horizontal.3")

            Picker("Map style", selection: $options.style) {
                ForEach(MapStyle.allCases) { style in
                    Text(style.title).tag(style)
                }
            }
            .pickerStyle(.segmented)
            .colorMultiply(Theme.salmon)

            VStack(spacing: 6) {
                SettingCaption(title: "Colors", value: "\(options.colorCount)")
                Slider(value: Binding(
                    get: { Double(options.colorCount) },
                    set: { options.colorCount = Int($0.rounded()) }
                ), in: 2...16, step: 1)
                .tint(Theme.salmon)
            }

            Toggle("Ignore near-white background", isOn: $options.ignoreBackground)
                .font(.system(size: 13.5, weight: .medium, design: .rounded))
                .tint(Theme.salmon)

            if options.style == .grid {
                HStack(spacing: 10) {
                    numberField(
                        title: "Columns",
                        value: Binding(
                            get: { Double(options.gridColumns) },
                            set: { options.gridColumns = max(0, Int($0)) }
                        ),
                        field: .columns
                    )
                    numberField(
                        title: "Rows",
                        value: Binding(
                            get: { Double(options.gridRows) },
                            set: { options.gridRows = max(0, Int($0)) }
                        ),
                        field: .rows
                    )
                }

                if let result {
                    Text("Detected grid: \(result.grid.columns) × \(result.grid.rows)")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Theme.muted)
                }
            }

            VStack(spacing: 6) {
                SettingCaption(title: "Region smoothing", value: "\(options.smoothing)")
                Slider(value: Binding(
                    get: { Double(options.smoothing) },
                    set: { options.smoothing = Int($0.rounded()) }
                ), in: 0...3, step: 1)
                .tint(Theme.salmon)
            }

            VStack(alignment: .leading, spacing: 9) {
                Toggle("Ruler grid lines", isOn: $options.showGridLines)
                Toggle("Light color fills", isOn: $options.showFills)
                Toggle("Region numbers", isOn: $options.showNumbers)
            }
            .font(.system(size: 13.5, weight: .medium, design: .rounded))
            .tint(Theme.salmon)
        }
        .padding(16)
        .glassPanel(cornerRadius: 20)
    }

    private var paletteSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("Palette", systemImage: "paintpalette")

            if let result {
                Text("These colors are also printed on the saved worksheet.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.muted)

                LazyVGrid(columns: columns, spacing: 9) {
                    ForEach(result.palette) { colour in
                        HStack(spacing: 8) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Color(colour.uiColor))
                                Text("\(colour.number)")
                                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                                    .foregroundStyle(Color(colour.contrastingText))
                            }
                            .frame(width: 30, height: 30)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
                            )

                            VStack(alignment: .leading, spacing: 1) {
                                Text(colour.hex)
                                    .font(.system(size: 11.5, weight: .semibold, design: .rounded).monospacedDigit())
                                Text("\(colour.rgb) · \(Int((colour.coverage * 100).rounded()))%")
                                    .font(.system(size: 9.5))
                                    .foregroundStyle(Theme.muted)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(8)
                        .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    }
                }
            } else {
                Text("Choose an image to see its palette.")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, minHeight: 120)
            }
        }
        .padding(16)
        .glassPanel(cornerRadius: 20)
    }

    private var outputActions: some View {
        VStack(spacing: 10) {
            Button {
                openInAR()
            } label: {
                PrimaryLabel(title: "Open overlay in AR", systemImage: "arkit")
            }
            .buttonStyle(.plain)

            HStack(spacing: 10) {
                Button { save(result?.worksheet, name: "worksheet") } label: {
                    Label("Save PNG", systemImage: "square.and.arrow.down")
                        .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(Theme.stroke, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)

                Button { save(result?.arOverlay, name: "AR overlay") } label: {
                    Label("Save AR", systemImage: "viewfinder")
                        .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(Theme.stroke, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var footnote: some View {
        VStack(spacing: 12) {
            Button {
                showHelp = true
                focusedField = nil
            } label: {
                Label("How to use Paint by Numbers", systemImage: "questionmark.circle")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.gold)
            }
            .buttonStyle(.plain)

            Text("Everything is analyzed on this iPhone. No image is uploaded.")
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.muted.opacity(0.8))
                .multilineTextAlignment(.center)
        }
    }

    private var background: some View {
        ZStack {
            Theme.background
            RadialGradient(
                colors: [Theme.blue.opacity(0.38), .clear],
                center: .init(x: 0.5, y: -0.1),
                startRadius: 10,
                endRadius: 420
            )
            RadialGradient(
                colors: [Theme.salmon.opacity(0.08), .clear],
                center: .init(x: 1, y: 1),
                startRadius: 10,
                endRadius: 360
            )
        }
        .ignoresSafeArea()
    }

    private var loadingOverlay: some View {
        ZStack {
            Color.black.opacity(0.4).ignoresSafeArea()
            VStack(spacing: 10) {
                ProgressView()
                    .controlSize(.large)
                    .tint(Theme.salmon)
                Text("Building your map…")
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.85))
            }
            .padding(22)
            .glassPanel(cornerRadius: 18)
        }
    }

    // MARK: - Small views

    private func sectionTitle(_ title: String, systemImage: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Theme.salmon)
            Text(title)
                .font(.system(size: 15, weight: .bold, design: .rounded))
            Spacer(minLength: 0)
        }
    }

    private func numberField(title: String, value: Binding<Double>, field: NumberField) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.muted)
            TextField("", value: value, format: .number)
                .keyboardType(.decimalPad)
                .submitLabel(.done)
                .focused($focusedField, equals: field)
                .onSubmit { focusedField = nil }
                .toolbar {
                    ToolbarItemGroup(placement: .keyboard) {
                        Spacer()
                        Button("Done") { focusedField = nil }
                            .tint(Theme.salmon)
                    }
                }
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, 11)
                .frame(height: 38)
                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Theme.stroke, lineWidth: 1)
                )
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .onTapGesture { focusedField = field }
    }

    private struct SettingCaption: View {
        let title: String
        let value: String

        var body: some View {
            HStack {
                Text(title)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.muted)
                Spacer(minLength: 0)
                Text(value)
                    .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.8))
            }
        }
    }

    // MARK: - Actions

    private func load(_ item: PhotosPickerItem) {
        Task { @MainActor in
            defer { pickerItem = nil }
            do {
                guard let data = try await item.loadTransferable(type: Data.self),
                      let image = UIImage(data: data) else {
                    errorMessage = "That file doesn't look like an image we can read. Try a JPG, PNG or HEIC image."
                    return
                }
                source = image
                page = 0
                persistSession()
                scheduleRegeneration()
            } catch {
                errorMessage = "Something went wrong reading that image. Please try another one."
            }
        }
    }

    private func persistSession() {
        guard let source else { return }
        model.savePaintSession(source: source, options: options, result: result)
    }

    private func scheduleRegeneration() {
        guard let source else { return }
        processTask?.cancel()
        let chosenSource = source
        let chosenOptions = options

        processTask = Task { @MainActor in
            isProcessing = true
            try? await Task.sleep(nanoseconds: 260_000_000)
            guard !Task.isCancelled else { return }

            let output = await Task.detached(priority: .userInitiated) {
                PaintByNumbersProcessor.make(source: chosenSource, options: chosenOptions)
            }.value

            guard !Task.isCancelled else { return }
            if let output {
                result = output
                persistSession()
            } else {
                errorMessage = "We couldn't read enough colour from that image. Try a clearer photo or fewer colors."
            }
            isProcessing = false
        }
    }

    private func save(_ image: UIImage?, name: String) {
        guard let image else { return }
        Task { @MainActor in
            do {
                try await PhotoSaver.save(image)
                notice = "Saved the \(name) to your Photos."
            } catch {
                errorMessage = "DoodleBug needs Photos access to save the \(name). Enable it in Settings and try again."
            }
        }
    }

    private func openInAR() {
        guard let overlay = result?.arOverlay else { return }
        persistSession()
        CameraAccess.request { granted in
            DispatchQueue.main.async {
                guard granted else {
                    errorMessage = "DoodleBug needs camera access to project the overlay. Enable it in Settings and try again."
                    return
                }
                withAnimation(.easeInOut(duration: 0.26)) {
                    model.beginFromPaint(with: overlay)
                }
            }
        }
    }
}

// MARK: - Photos helper

private enum PhotoSaver {
    static func save(_ image: UIImage) async throws {
        let status = PHPhotoLibrary.authorizationStatus(for: .addOnly)
        let allowed: Bool
        if status == .notDetermined {
            let granted = await withCheckedContinuation { continuation in
                PHPhotoLibrary.requestAuthorization(for: .addOnly) { continuation.resume(returning: $0) }
            }
            allowed = granted == .authorized || granted == .limited
        } else {
            allowed = status == .authorized || status == .limited
        }
        guard allowed else { throw PhotoSaveError.denied }

        try await PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest.creationRequestForAsset(from: image)
        }
    }

    private enum PhotoSaveError: Error {
        case denied
    }
}
