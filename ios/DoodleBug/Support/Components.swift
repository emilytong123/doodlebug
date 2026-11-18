import SwiftUI
import UIKit

/* ───────────────────────── Button labels & styles ───────────────────────── */

struct PrimaryLabel: View {
    let title: String
    let systemImage: String

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: systemImage)
            Text(title)
        }
        .font(.system(size: 17, weight: .semibold, design: .rounded))
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .frame(height: 54)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Theme.blue)
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Theme.blueLift.opacity(0.55), lineWidth: 1)
                )
                .shadow(color: Theme.blue.opacity(0.5), radius: 20, y: 9)
        )
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .semibold, design: .rounded))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(Color.white.opacity(configuration.isPressed ? 0.13 : 0.07))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .strokeBorder(Theme.stroke, lineWidth: 1)
            )
            .scaleEffect(configuration.isPressed ? 0.99 : 1)
    }
}

/* ───────────────────────── HUD controls ───────────────────────── */

struct GlassIconButton: View {
    let systemName: String
    var isActive: Bool = false
    var label: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(isActive ? Theme.salmon : .white)
                .frame(width: 40, height: 40)
                .background(.ultraThinMaterial, in: Circle())
                .overlay(
                    Circle().strokeBorder(
                        isActive ? Theme.salmon.opacity(0.55) : Theme.stroke,
                        lineWidth: 1
                    )
                )
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label ?? systemName)
    }
}

struct ModePicker: View {
    @Binding var mode: TraceMode

    var body: some View {
        HStack(spacing: 2) {
            ForEach(TraceMode.allCases) { item in
                Button {
                    guard mode != item else { return }
                    withAnimation(.easeOut(duration: 0.18)) { mode = item }
                } label: {
                    Text(item.title)
                        .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(mode == item ? .white : Theme.muted)
                        .frame(maxWidth: .infinity)
                        .frame(height: 34)
                        .background(
                            mode == item ? Theme.blue : Color.clear,
                            in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(mode == item ? [.isSelected] : [])
            }
        }
        .padding(3)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Theme.stroke, lineWidth: 1)
        )
    }
}

struct SliderRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let readout: String

    var body: some View {
        HStack(spacing: 11) {
            Text(title)
                .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.muted)
                .frame(width: 58, alignment: .leading)
            Slider(value: $value, in: range)
                .tint(Theme.salmon)
                .accessibilityLabel(title)
            Text(readout)
                .font(.system(size: 12, weight: .medium, design: .rounded).monospacedDigit())
                .foregroundStyle(Theme.muted)
                .frame(width: 42, alignment: .trailing)
        }
        .frame(height: 36)
    }
}

struct PanelAction: View {
    let title: String
    let systemName: String
    var isActive: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: systemName)
                    .font(.system(size: 18, weight: .medium))
                    .frame(height: 21)
                Text(title)
                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7)
            .foregroundStyle(isActive ? Theme.salmon : Color.white.opacity(0.82))
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isActive ? Theme.salmon.opacity(0.14) : Color.clear)
            )
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isActive ? [.isSelected] : [])
    }
}

/* ───────────────────────── Nudge pad & compact actions ───────────────────────── */

/// Circular four-way pad for fine placement. The arrows move the outline across
/// the surface in fixed steps that match the directions on screen.
struct NudgePad: View {
    var enabled = true
    let onNudge: (_ right: Int, _ away: Int) -> Void

    var body: some View {
        ZStack {
            Circle()
                .fill(Color.white.opacity(0.045))
            Circle()
                .fill(Theme.gold.opacity(0.05))
                .padding(17)
            Circle()
                .strokeBorder(Theme.stroke, lineWidth: 1)

            arrow(symbol: "triangle.fill", rotation: 0, x: 0, y: -31,
                  label: "Move outline away", right: 0, away: 1)
            arrow(symbol: "triangle.fill", rotation: 90, x: 31, y: 0,
                  label: "Move outline right", right: 1, away: 0)
            arrow(symbol: "triangle.fill", rotation: 180, x: 0, y: 31,
                  label: "Move outline towards you", right: 0, away: -1)
            arrow(symbol: "triangle.fill", rotation: -90, x: -31, y: 0,
                  label: "Move outline left", right: -1, away: 0)

            Circle()
                .fill(Theme.gold.opacity(0.55))
                .frame(width: 5, height: 5)
        }
        .frame(width: 96, height: 96)
        .opacity(enabled ? 1 : 0.4)
        .allowsHitTesting(enabled)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Move outline")
    }

    private func arrow(
        symbol: String,
        rotation: Double,
        x: CGFloat,
        y: CGFloat,
        label: String,
        right: Int,
        away: Int
    ) -> some View {
        Button {
            onNudge(right, away)
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 10.5, weight: .bold))
                .foregroundStyle(.white.opacity(0.78))
                .rotationEffect(.degrees(rotation))
                .frame(width: 34, height: 34)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .offset(x: x, y: y)
        .accessibilityLabel(label)
    }
}

/// One-line action used beside the nudge pad, so the sheet stays compact.
struct SheetAction: View {
    let title: String
    let systemName: String
    var prominent = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: systemName)
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 17)
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                Spacer(minLength: 0)
            }
            .foregroundStyle(prominent ? Color.white : Color.white.opacity(0.82))
            .padding(.horizontal, 11)
            .frame(maxWidth: .infinity)
            .frame(height: 30)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(prominent ? Theme.blue : Color.white.opacity(0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(
                        prominent ? Theme.blueLift.opacity(0.55) : Theme.stroke,
                        lineWidth: 1
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

/* ───────────────────────── Help sheet ───────────────────────── */

struct HelpView: View {
    @Environment(\.dismiss) private var dismiss

    private let steps: [(icon: String, title: String, detail: String)] = [
        ("photo.on.rectangle.angled", "Choose a reference image", "Pick what you want to sketch from your library, or take a new photo."),
        ("iphone.gen3", "Point at the surface", "Hold or prop up your phone."),
        ("viewfinder", "Place the image", "Tap the surface, or press Place."),
        ("hand.draw", "Adjust the image", "Drag, pinch and twist, or use the arrow pad."),
        ("snowflake", "Freeze the outline", "Use Freeze when you want to slide the paper underneath a still outline."),
        ("lock.fill", "Lock for drawing", "The outline pins to the screen and the controls tuck away. Tap Unlock to get them back."),
        ("circle.lefthalf.filled", "Pick a mode", "Outline gives clean lines, Grayscale a desaturated photo, Color the original."),
        ("slider.horizontal.3", "Tune it", "Lower Opacity to see your pencil; adjust Detail or Contrast."),
        ("chevron.down", "Minimize the panel", "The gold chevron tucks the controls away."),
        ("trash", "Clear the canvas", "Removes the picture from the canvas but keeps it ready — tap or press Place to put it back. Use the back arrow to choose a different picture."),
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Trace anything")
                            .font(.system(size: 26, weight: .bold, design: .rounded))
                        Text("Your reference floats on the paper in real time — follow the lines with a pencil.")
                            .font(.system(size: 14.5))
                            .foregroundStyle(Theme.muted)
                    }

                    ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                        HStack(alignment: .top, spacing: 13) {
                            ZStack(alignment: .topTrailing) {
                                Image(systemName: step.icon)
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(Theme.salmon)
                                    .frame(width: 38, height: 38)
                                    .background(
                                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                                            .fill(Theme.salmon.opacity(0.12))
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                                            .strokeBorder(Theme.salmon.opacity(0.18), lineWidth: 1)
                                    )

                                Text("\(index + 1)")
                                    .font(.system(size: 9, weight: .bold, design: .rounded))
                                    .foregroundStyle(Theme.background)
                                    .frame(width: 15, height: 15)
                                    .background(Circle().fill(Theme.gold))
                                    .overlay(Circle().strokeBorder(Theme.background, lineWidth: 2))
                                    .offset(x: 5, y: -5)
                            }
                            .frame(width: 42, height: 42)

                            VStack(alignment: .leading, spacing: 3) {
                                Text(step.title)
                                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                                Text(step.detail)
                                    .font(.system(size: 13.5))
                                    .foregroundStyle(Theme.muted)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }

                    Text("DoodleBug never uploads your pictures. Everything is processed on this device.")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.muted.opacity(0.8))
                        .padding(.top, 4)
                }
                .padding(20)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("How to use")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .tint(Theme.salmon)
                }
            }
        }
        .preferredColorScheme(.dark)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }
}

/* ───────────────────── Paint by Numbers help sheet ───────────────────── */

struct PaintHelpView: View {
    @Environment(\.dismiss) private var dismiss

    private let bug: [(String, String, String)] = [
        ("B", "Break the picture into blocks and outlines", "Choose an image, then decide whether the map uses a clean grid or follows the shapes in the picture."),
        ("U", "Uncover the main hex/RGB colors", "DoodleBug groups similar colors and numbers them 1, 2, 3 and so on. The palette page shows the exact hex and RGB values."),
        ("G", "Grid it to your canvas, then save or send to AR", "Set your canvas size, save the worksheet, or send the overlay to AR to project it on your surface."),
    ]

    private let features: [(icon: String, title: String, detail: String)] = [
        ("photo.on.rectangle.angled", "Choose an image", "Pick any photo from your library. Everything is analyzed on this iPhone."),
        ("ruler", "Canvas size", "Width and Height set the proportions of your worksheet. Square values such as 12 × 12 and rectangles such as 12 × 16 both work; the image is centered without stretching."),
        ("map", "Map style", "Grid makes evenly spaced cells. Freeform follows the actual colored regions in the picture."),
        ("paintpalette", "Colors", "Sets how many paint colors DoodleBug looks for. Fewer colors make a simpler worksheet; more colors add detail."),
        ("wand.and.stars", "Ignore near-white background", "Skips nearly white pixels so a white page or bright background does not become a huge paint region."),
        ("square.grid.3x3", "Columns and Rows", "Grid mode uses these to divide the picture. The default is 50 × 50. Set either value to 0 to let DoodleBug detect it from the picture."),
        ("slider.horizontal.3", "Region smoothing", "Cleans up tiny speckles. Raise it if the map looks noisy; lower it to keep more detail."),
        ("ruler", "Ruler grid lines", "Draws faint gold guide lines over the worksheet. They help you line up cells while painting."),
        ("circle.lefthalf.filled", "Light color fills", "Adds a translucent wash of each detected color inside its cell or region so you can see which paint number goes where. Turn it off for a clean, line-only map."),
        ("number", "Region numbers", "Prints the palette number inside each cell or region. Turn it off if you only want outlines."),
        ("paintpalette", "Palette page", "Use the left and right arrows above the preview to open the page named in the middle: Palette or Canvas map. The palette is always printed at the bottom of the saved PNG."),
        ("square.and.arrow.down", "Save PNG", "Saves the full worksheet with the numbered map and palette legend to Photos."),
        ("viewfinder", "Open overlay in AR", "Projects the clean outline onto your surface. The back arrow returns here with your image and settings intact."),
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Turn any image into a paint by numbers template.")
                            .font(.system(size: 25, weight: .bold, design: .rounded))
                        Text("DoodleBug finds the main colors, numbers them, and fits the map to your canvas.")
                            .font(.system(size: 14.5))
                            .foregroundStyle(Theme.muted)
                    }

                    VStack(alignment: .leading, spacing: 14) {
                        sectionHeading("The three steps")
                        ForEach(Array(bug.enumerated()), id: \.offset) { index, item in
                            HStack(alignment: .top, spacing: 12) {
                                Text(item.0)
                                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                                    .foregroundStyle(Theme.background)
                                    .frame(width: 34, height: 34)
                                    .background(Circle().fill(index == 0 ? Theme.gold : Theme.salmon))
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(item.1)
                                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                                    Text(item.2)
                                        .font(.system(size: 13.5))
                                        .foregroundStyle(Theme.muted)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 14) {
                        sectionHeading("Every control")
                        ForEach(Array(features.enumerated()), id: \.offset) { index, feature in
                            HStack(alignment: .top, spacing: 13) {
                                Image(systemName: feature.icon)
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(Theme.salmon)
                                    .frame(width: 38, height: 38)
                                    .background(
                                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                                            .fill(Theme.salmon.opacity(0.12))
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                                            .strokeBorder(Theme.salmon.opacity(0.18), lineWidth: 1)
                                    )
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(feature.title)
                                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                                    Text(feature.detail)
                                        .font(.system(size: 13.5))
                                        .foregroundStyle(Theme.muted)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                Spacer(minLength: 0)
                            }
                            .id(index)
                        }
                    }

                    Text("Your pictures never leave this device.")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.muted.opacity(0.8))
                }
                .padding(20)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("How to use")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .tint(Theme.salmon)
                }
            }
        }
        .preferredColorScheme(.dark)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private func sectionHeading(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 12, weight: .bold, design: .rounded))
            .foregroundStyle(Theme.gold)
            .textCase(.uppercase)
    }
}

/* ───────────────────── Fullscreen image preview ─────────────────── */

struct FullscreenImageView: View {
    @Environment(\.dismiss) private var dismiss
    let image: UIImage

    @State private var scale: CGFloat = 1
    @GestureState private var gestureScale: CGFloat = 1

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background.ignoresSafeArea()

                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .padding(12)
                    .scaleEffect(scale * gestureScale)
                    .gesture(
                        MagnificationGesture()
                            .updating($gestureScale) { value, state, _ in state = value }
                            .onEnded { value in
                                scale = min(4, max(1, scale * value))
                            }
                    )
                    .onTapGesture(count: 2) {
                        scale = scale > 1.01 ? 1 : 2.5
                    }
            }
            .navigationTitle("Fullscreen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .tint(Theme.salmon)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

/* ───────────────────────── Camera capture ───────────────────────── */

struct CameraPicker: UIViewControllerRepresentable {
    let onImage: (UIImage) -> Void

    static var isAvailable: Bool {
        UIImagePickerController.isSourceTypeAvailable(.camera)
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.cameraCaptureMode = .photo
        picker.allowsEditing = false
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        private let parent: CameraPicker

        init(_ parent: CameraPicker) {
            self.parent = parent
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            let image = info[.originalImage] as? UIImage
            picker.dismiss(animated: true) {
                if let image { self.parent.onImage(image) }
            }
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            picker.dismiss(animated: true)
        }
    }
}

/* ───────────────────────── Shared status screens ───────────────────────── */

struct EmptyStateCard: View {
    let systemImage: String
    let title: String
    let message: String
    var primaryTitle: String?
    var primaryAction: (() -> Void)?
    let secondaryTitle: String
    let secondaryAction: () -> Void

    var body: some View {
        VStack(spacing: 22) {
            Image(systemName: systemImage)
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(Theme.salmon)
                .frame(width: 84, height: 84)
                .background(Circle().fill(Theme.salmon.opacity(0.1)))
                .overlay(Circle().strokeBorder(Theme.salmon.opacity(0.22), lineWidth: 1))

            VStack(spacing: 8) {
                Text(title)
                    .font(.system(size: 23, weight: .bold, design: .rounded))
                    .multilineTextAlignment(.center)
                Text(message)
                    .font(.system(size: 14.5))
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(spacing: 10) {
                if let primaryTitle, let primaryAction {
                    Button(action: primaryAction) {
                        PrimaryLabel(title: primaryTitle, systemImage: "gearshape")
                    }
                    .buttonStyle(.plain)
                }
                Button(secondaryTitle, action: secondaryAction)
                    .buttonStyle(SecondaryButtonStyle())
                    .foregroundStyle(.white)
            }
        }
        .padding(26)
        .glassPanel(cornerRadius: 28)
        .padding(.horizontal, 22)
    }
}
