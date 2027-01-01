import SwiftUI

/// Shown on first launch (and from the ? button) to explain how Cullette works.
struct OnboardingView: View {
    /// First launch says "Let's go"; reopening from ? just says "Got it".
    var isFirstLaunch = true
    /// Pro owners don't need the "✨ Cullette Pro" tag on paid features.
    var isPro = false
    let onDone: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        GeometryReader { geometry in
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                Text("How Cullette works")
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
                        systemImage: "chevron.left.circle.fill",
                        color: accentTeal,
                        title: "Tap the arrow for more",
                        detail: "Share a photo, add it to Favorites, or drop it in an album." + (isPro ? "" : " ✨ Cullette Pro")
                    )
                    step(
                        systemImage: "line.3.horizontal.decrease.circle.fill",
                        color: .cullOrange,
                        title: "Filter the deck",
                        detail: "Only see one year, a date range, or just screenshots, selfies and more. Skip your Favorites too." + (isPro ? "" : "\u{00A0}✨\u{00A0}Cullette\u{00A0}Pro")
                    )
                    step(
                        systemImage: "arrow.uturn.backward",
                        color: accentTeal,
                        title: "Changed your mind?",
                        detail: "Tap Undo to bring back the last photo."
                    )
                    step(
                        systemImage: "checklist",
                        color: .cullOrange,
                        title: "Review before deleting",
                        detail: "Check the photos you marked, then delete them. They go to Recently Deleted in Photos, where you can recover them for 30 days."
                    )
                }

                Button {
                    onDone()
                } label: {
                    Text(isFirstLaunch ? "Let's go" : "Got it")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 50)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.cullTeal)
                // Extra room so the button sits lower, apart from the steps.
                .padding(.top, 44)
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
