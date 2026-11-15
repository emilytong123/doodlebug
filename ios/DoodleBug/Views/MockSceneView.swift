import SwiftUI

/// A stand-in for the AR scene in the Simulator so the HUD can be iterated
/// without a device. It draws a desk and a sheet of paper, then lays the
/// processed reference on top with the same gestures the AR view uses.
struct MockSceneView: View {
    let image: UIImage?
    let opacity: Double
    let locked: Bool

    @Binding var placed: Bool
    @Binding var offset: CGSize
    @Binding var scale: CGFloat
    @Binding var rotation: Angle
    @Binding var flip: CGFloat

    @GestureState private var dragDelta: CGSize = .zero
    @GestureState private var magnifyBy: CGFloat = 1
    @GestureState private var rotateBy: Angle = .zero

    var body: some View {
        GeometryReader { geo in
            ZStack {
                desk
                paper(in: geo.size)

                if let image, placed {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(width: geo.size.width * 0.7)
                        .opacity(opacity)
                        .scaleEffect(scale * magnifyBy)
                        .rotationEffect(rotation + rotateBy)
                        .scaleEffect(x: flip, y: 1)
                        .offset(
                            x: offset.width + dragDelta.width,
                            y: offset.height + dragDelta.height
                        )
                        .gesture(drag)
                        .simultaneousGesture(magnify)
                        .simultaneousGesture(rotate)
                        .animation(.easeOut(duration: 0.18), value: placed)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                guard !locked, !placed else { return }
                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                    placed = true
                }
            }
        }
        .ignoresSafeArea()
    }

    private var desk: some View {
        LinearGradient(
            colors: [
                Color(red: 0.21, green: 0.20, blue: 0.19),
                Color(red: 0.09, green: 0.09, blue: 0.10),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    private func paper(in size: CGSize) -> some View {
        RoundedRectangle(cornerRadius: 5, style: .continuous)
            .fill(Color(red: 0.96, green: 0.95, blue: 0.91))
            .overlay(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .strokeBorder(Color.black.opacity(0.06), lineWidth: 1)
            )
            .frame(width: size.width * 0.86, height: size.height * 0.64)
            .rotationEffect(.degrees(-1.1))
            .shadow(color: .black.opacity(0.5), radius: 26, y: 18)
            .position(x: size.width / 2, y: size.height * 0.55)
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 2)
            .updating($dragDelta) { value, state, _ in
                guard !locked else { return }
                state = value.translation
            }
            .onEnded { value in
                guard !locked else { return }
                offset.width += value.translation.width
                offset.height += value.translation.height
            }
    }

    private var magnify: some Gesture {
        MagnificationGesture()
            .updating($magnifyBy) { value, state, _ in
                guard !locked else { return }
                state = value
            }
            .onEnded { value in
                guard !locked else { return }
                scale = min(max(scale * value, 0.2), 6)
            }
    }

    private var rotate: some Gesture {
        RotationGesture()
            .updating($rotateBy) { value, state, _ in
                guard !locked else { return }
                state = value
            }
            .onEnded { value in
                guard !locked else { return }
                rotation += value
            }
    }
}
