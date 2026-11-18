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

    /// One sine-like stroke: starts above the centre line, crosses it once and
    /// finishes below. No mirrored second pass, so it never reads as ∞.
    private func mouth(size s: CGFloat) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: s * 0.30, y: s * 0.585))
        path.addCurve(
            to: CGPoint(x: s * 0.70, y: s * 0.75),
            control1: CGPoint(x: s * 0.40, y: s * 0.585),
            control2: CGPoint(x: s * 0.60, y: s * 0.75)
        )
        return path
    }
}
