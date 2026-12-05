import SwiftUI

/// Shown on first launch (and from the ? button) to explain how Cull works.
struct OnboardingView: View {
    /// First launch says "Get culling"; reopening from ? just says "Got it".
    var isFirstLaunch = true
    let onDone: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        GeometryReader { geometry in
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                Image("CullName")
                    .resizable()
                    .scaledToFit()
                    .frame(height: 40)
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel("Cull")

                Text("How Cull works")
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .foregroundStyle(titleColor)

                VStack(alignment: .leading, spacing: 22) {
                    step(
                        systemImage: "hand.point.left.fill",
                        color: accentTeal,
                        title: "Swipe left",
                        detail: "Mark a photo for deletion. Nothing is deleted yet."
                    )
                    step(
                        systemImage: "hand.point.right.fill",
                        color: .cullOrange,
                        title: "Swipe right",
                        detail: "Keep the photo and move on."
                    )
                    step(
                        systemImage: "hand.tap.fill",
                        color: accentTeal,
                        title: "Tap a photo for full view",
                        detail: "See the whole photo, uncropped. Pinch or double-tap to zoom in."
                    )
                    step(
                        systemImage: "arrow.uturn.backward",
                        color: .cullOrange,
                        title: "Changed your mind?",
                        detail: "Tap Undo to bring back the last photo."
                    )
                    step(
                        systemImage: "checklist",
                        color: accentTeal,
                        title: "Review before deleting",
                        detail: "Check the photos you marked, then delete them. They go to Recently Deleted in Photos, where you can recover them for 30 days."
                    )
                }

                Button {
                    onDone()
                } label: {
                    Text(isFirstLaunch ? "Get culling" : "Got it")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 50)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.cullTeal)
                .padding(.top, 8)
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 24)
            // At least as tall as the sheet, so the content sits centered
            // instead of bunched at the top. Still scrolls with large text.
            .frame(minHeight: geometry.size.height)
        }
        .scrollBounceBehavior(.basedOnSize)
        }
        .background(colorScheme == .dark ? Color.cullDarkBackground : Color.cullBackground)
    }

    private var titleColor: Color {
        colorScheme == .dark ? .cullSand : .cullTeal
    }

    private var accentTeal: Color {
        colorScheme == .dark ? .cullSeafoam : .cullTeal
    }

    private func step(systemImage: String, color: Color, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: systemImage)
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 48, height: 48)
                .background(color.opacity(0.14), in: Circle())
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    OnboardingView {}
}
