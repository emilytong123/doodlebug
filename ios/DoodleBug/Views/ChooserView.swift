import SwiftUI

/// The app's launch screen. Both features share the same BUG-shaped summary so
/// the chooser reads like a small instruction sheet rather than a settings menu.
struct ChooserView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        ScrollView {
            VStack(spacing: 26) {
                header
                featureCards
                footnote
            }
            .padding(.horizontal, 22)
            .padding(.top, 46)
            .padding(.bottom, 36)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .background(background)
    }

    // MARK: - Sections

    private var header: some View {
        VStack(spacing: 15) {
            Image("BrandMark")
                .resizable()
                .frame(width: 74, height: 74)
                .clipShape(RoundedRectangle(cornerRadius: 19, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 19, style: .continuous)
                        .strokeBorder(Theme.gold.opacity(0.24), lineWidth: 1)
                )
                .shadow(color: Theme.blue.opacity(0.7), radius: 26, y: 11)

            Text("DoodleBug")
                .font(.system(size: 36, weight: .bold, design: .rounded))
                .tracking(-0.8)

            Text("Augmented Reality to help you turn doodles into art.")
                .font(.system(size: 15.5))
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
        }
    }

    private var featureCards: some View {
        VStack(spacing: 16) {
            Button {
                withAnimation(.easeInOut(duration: 0.25)) { model.showPaintByNumbers() }
            } label: {
                FeatureCard(
                    variant: .paint,
                    tint: Theme.blue,
                    title: "Paint by Numbers",
                    subtitle: "Turn any image into a paint by numbers template.",
                    lines: [
                        ("B", "reak the picture into blocks and outlines"),
                        ("U", "ncover the main hex/RGB colors"),
                        ("G", "rid it to your canvas, then save or send to AR"),
                    ]
                )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Paint by Numbers")

            Button {
                withAnimation(.easeInOut(duration: 0.25)) { model.showARStart() }
            } label: {
                FeatureCard(
                    variant: .ar,
                    tint: Theme.blue,
                    title: "AR Image Projection",
                    subtitle: "Get an AR image overlay on your canvas.",
                    lines: [
                        ("B", "ring a reference image"),
                        ("U", "ncover the image on your surface"),
                        ("G", "row your vision into reality"),
                    ]
                )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("AR Image Projection")
        }
    }

    private var footnote: some View {
        HStack(spacing: 8) {
            Image(systemName: "lock.shield")
                .font(.system(size: 12))
            Text("Everything stays on this iPhone.")
                .font(.system(size: 12))
        }
        .foregroundStyle(Theme.muted.opacity(0.75))
        .multilineTextAlignment(.center)
    }

    private var background: some View {
        ZStack {
            Theme.background
            RadialGradient(
                colors: [Theme.blue.opacity(0.52), .clear],
                center: .init(x: 0.5, y: -0.06),
                startRadius: 10,
                endRadius: 440
            )
            RadialGradient(
                colors: [Theme.salmon.opacity(0.09), .clear],
                center: .init(x: 1.02, y: 1.02),
                startRadius: 10,
                endRadius: 380
            )
        }
        .ignoresSafeArea()
    }
}

// MARK: - Feature card

private struct FeatureCard: View {
    let variant: BugMark.Variant
    let tint: Color
    let title: String
    let subtitle: String
    let lines: [(String, String)]

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .fill(tint.opacity(0.22))
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .strokeBorder(tint.opacity(0.5), lineWidth: 1)
                    BugMark(variant: variant, size: 54)
                }
                .frame(width: 62, height: 62)

                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.system(size: 19, weight: .bold, design: .rounded))
                    Text(subtitle)
                        .font(.system(size: 12.5))
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.gold)
            }

            Rectangle()
                .fill(Theme.stroke)
                .frame(height: 1)

            VStack(alignment: .leading, spacing: 9) {
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    BugLine(initial: line.0, rest: line.1)
                }
            }
        }
        .padding(19)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassPanel(cornerRadius: 25)
        .contentShape(RoundedRectangle(cornerRadius: 25, style: .continuous))
    }
}

private struct BugLine: View {
    let initial: String
    let rest: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text(initial)
                .font(.system(size: 13, weight: .heavy, design: .rounded))
                .foregroundStyle(Theme.salmon)
            Text(rest)
                .font(.system(size: 12.5, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.88))
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
