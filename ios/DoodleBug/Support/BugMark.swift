import SwiftUI

/// Feature-card versions of the DoodleBug mark. They share the same geometry as
/// the app icon, but isolate one idea each: dots for Paint by Numbers and the
/// single crossing stroke for AR Image Projection.
struct BugMark: View {
    enum Variant {
        case paint
        case ar
    }

    let variant: Variant
    var size: CGFloat = 64

    var body: some View {
        Canvas { context, canvasSize in
            let s = min(canvasSize.width, canvasSize.height)
            let frame = CGRect(x: s * 0.12, y: s * 0.12, width: s * 0.76, height: s * 0.76)
            let outline = Path(roundedRect: frame, cornerRadius: s * 0.18, style: .continuous)
            context.stroke(outline, with: .color(Theme.gold), lineWidth: s * 0.048)

            switch variant {
            case .paint:
                for x in [0.37, 0.63] {
                    let dot = Path(
                        ellipseIn: CGRect(
                            x: s * x - s * 0.036,
                            y: s * 0.37 - s * 0.036,
                            width: s * 0.072,
                            height: s * 0.072
                        )
                    )
                    context.fill(dot, with: .color(Theme.gold))
                }
            case .ar:
                context.stroke(mouth(size: s), with: .color(Theme.gold), lineWidth: s * 0.05)
            }
        }
        .frame(width: size, height: size)
    }

    /// One full sine period (0 → 2π): centre → crest → centre → trough →
    /// centre. Sampled directly so the curvature matches the reference image.
    private func mouth(size s: CGFloat) -> Path {
        var path = Path()
        let steps = 48
        let startX = s * 0.30
        let endX = s * 0.70
        // Halfway between the eye centres (0.37s) and the frame bottom (0.88s).
        let centreY = s * 0.625
        let amplitude = s * 0.08

        for i in 0...steps {
            let t = CGFloat(i) / CGFloat(steps)
            let point = CGPoint(
                x: startX + (endX - startX) * t,
                y: centreY - CGFloat(sin(t * 2 * .pi)) * amplitude
            )
            if i == 0 {
                path.move(to: point)
            } else {
                path.addLine(to: point)
            }
        }
        return path
    }
}
