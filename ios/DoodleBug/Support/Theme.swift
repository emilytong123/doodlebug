import SwiftUI

enum Theme {
    /// Royal blue — the brand colour. #012D73
    static let blue = Color(red: 1 / 255, green: 45 / 255, blue: 115 / 255)
    /// A lifted royal blue for thin strokes and icons that need contrast
    /// against the near-black background.
    static let blueLift = Color(red: 0.24, green: 0.42, blue: 0.72)
    /// Salmon — the interaction accent. #E36F6D
    static let salmon = Color(red: 227 / 255, green: 111 / 255, blue: 109 / 255)
    /// Gold — the third accent, used sparingly. #F5B64E
    static let gold = Color(red: 245 / 255, green: 182 / 255, blue: 78 / 255)
    /// Deep background with a touch of navy. #0B0E14
    static let background = Color(red: 0.043, green: 0.055, blue: 0.078)
    static let panelFill = Color.white.opacity(0.055)
    static let stroke = Color.white.opacity(0.12)
    static let muted = Color.white.opacity(0.56)
}

enum TraceMode: String, CaseIterable, Identifiable {
    case outline
    case grayscale
    case color

    var id: String { rawValue }

    var title: String {
        switch self {
        case .outline: return "Outline"
        case .grayscale: return "Grayscale"
        case .color: return "Color"
        }
    }

    /// Color mode shows the untouched photo, so there is nothing to tune.
    var showsDetail: Bool { self != .color }

    /// The detail slider does different work depending on the mode.
    var detailTitle: String { self == .grayscale ? "Contrast" : "Detail" }
}

extension View {
    /// Rounded "glass" panel used by the tracing HUD.
    func glassPanel(cornerRadius: CGFloat = 26) -> some View {
        background(
            .ultraThinMaterial,
            in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(Theme.stroke, lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.35), radius: 24, y: 12)
    }
}
