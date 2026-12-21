import SwiftUI
import Photos

/// The swipeable, full-screen photo card.
///
/// Portrait photos fill the whole screen edge to edge. Landscape photos
/// would lose most of the picture if filled, so they're shown whole and
/// centered. Only the picture itself moves when swiped (no background goes
/// with it), revealing the next photo waiting underneath.
struct PhotoView: View {
    let asset: PHAsset

    /// Only the top card responds to swipes and buttons. The one underneath
    /// is the next photo, already loaded and waiting.
    let isTop: Bool

    /// Set by the X / heart buttons so taps animate the same way as swipes.
    @Binding var requestedSwipe: SwipeDirection?

    let onSwipe: (SwipeDirection) -> Void
    let onTap: () -> Void
    let onSkip: () -> Void

    /// Tells the parent when the card starts / stops moving, so it can
    /// reveal the next photo underneath only while swiping.
    let onMovingChange: (Bool) -> Void

    @State private var image: UIImage?
    @State private var requestID: PHImageRequestID?
    @State private var isSlow = false
    @State private var didFail = false

    @State private var offset: CGSize = .zero
    @State private var isFlyingOut = false
    @State private var pastThreshold = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    /// How far you have to drag before letting go counts as a decision.
    /// It was 30pt, which made accidental swipes easy.
    private let swipeThreshold: CGFloat = 110
    /// Square edges at rest (full screen); rounded while being swiped so
    /// it reads as a card lifting off.
    private var cornerRadius: CGFloat {
        offset == .zero && !isFlyingOut ? 0 : 36
    }

    var body: some View {
        ZStack {
            if let image {
                card(for: image)
            } else if didFail || isSlow {
                loadProblem
            } else {
                SkeletonCard(cornerRadius: 0)
            }
        }
        .task(id: asset.localIdentifier) {
            await loadImage()
        }
        .onDisappear {
            if let requestID {
                PhotoLoader.manager.cancelImageRequest(requestID)
            }
        }
        .onChange(of: requestedSwipe) { _, direction in
            guard isTop, let direction else { return }
            requestedSwipe = nil
            swipe(direction)
        }
        .sensoryFeedback(.selection, trigger: pastThreshold) { _, isPast in
            isPast
        }
    }

    // MARK: - Card

    private func card(for image: UIImage) -> some View {
        GeometryReader { geometry in
            let isLandscape = image.size.width > image.size.height

            Group {
                if isLandscape {
                    // Rounded corners hug the photo itself, not the screen.
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                } else {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .animation(.easeOut(duration: 0.2), value: cornerRadius)
        .offset(reduceMotion ? .zero : offset)
        .rotationEffect(.degrees(reduceMotion ? 0 : Double(offset.width / 22)))
        .opacity(reduceMotion && isFlyingOut ? 0 : 1)
        .contentShape(Rectangle())
        .onTapGesture {
            guard isTop, !isFlyingOut else { return }
            onTap()
        }
        .gesture(dragGesture, isEnabled: isTop)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(asset.accessibilityDescription)
        .accessibilityHint("Swipe left to mark for deletion, or right to keep. Double-tap to see the full photo.")
        .accessibilityAddTraits(.isImage)
        .accessibilityAction(named: "Keep") { swipe(.right) }
        .accessibilityAction(named: "Mark for deletion") { swipe(.left) }
        .accessibilityAction { onTap() }
    }

    private var dragGesture: some Gesture {
        DragGesture()
            .onChanged { value in
                guard !isFlyingOut else { return }
                if offset == .zero { onMovingChange(true) }
                offset = value.translation
                pastThreshold = abs(value.translation.width) > swipeThreshold
            }
            .onEnded { value in
                guard !isFlyingOut else { return }

                // Count a quick flick even if it's a little short.
                let projected = value.predictedEndTranslation.width
                let distance = value.translation.width

                if abs(distance) > swipeThreshold || abs(projected) > swipeThreshold * 2.2 {
                    let towards = abs(distance) > swipeThreshold ? distance : projected
                    swipe(towards < 0 ? .left : .right)
                } else {
                    pastThreshold = false
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) {
                        offset = .zero
                    } completion: {
                        if offset == .zero { onMovingChange(false) }
                    }
                }
            }
    }

    // MARK: - Loading problems

    private var loadProblem: some View {
        VStack(spacing: 14) {
            if didFail {
                Image(systemName: "exclamationmark.icloud")
                    .font(.system(size: 40))
                    .foregroundStyle(Color.cullOrange)
                    .accessibilityHidden(true)

                Text("Couldn't load this photo")
                    .font(.headline)

                Text("It may be stored in iCloud and unavailable right now.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            } else {
                ProgressView()
                    .tint(Color.cullTeal)
                    .controlSize(.large)

                Text("Still loading…")
                    .font(.headline)

                Text("This photo may be downloading from iCloud.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            Button("Skip this photo") {
                onSkip()
            }
            .buttonStyle(.bordered)
            .tint(Color.cullTeal)
            .padding(.top, 4)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(colorScheme == .dark ? Color.cullDarkSurface : Color.cullSand)
    }

    private func loadImage() async {
        image = nil
        isSlow = false
        didFail = false

        #if DEBUG
        let started = Date()
        #endif

        requestID = PhotoLoader.manager.requestImage(
            for: asset,
            targetSize: PhotoLoader.cardTargetSize,
            contentMode: .aspectFit,
            options: PhotoLoader.cardOptions
        ) { result, info in
            let cancelled = (info?[PHImageCancelledKey] as? Bool) ?? false
            let failed = info?[PHImageErrorKey] != nil
            let degraded = (info?[PHImageResultIsDegradedKey] as? Bool) ?? false

            DispatchQueue.main.async {
                if let result {
                    #if DEBUG
                    if image == nil && isTop {
                        print("⏱ Photo shown in \(String(format: "%.2f", Date().timeIntervalSince(started)))s\(degraded ? " (quick preview)" : "")")
                    }
                    #endif
                    // Don't replace a sharp image with a blurry one.
                    if image == nil || !degraded {
                        image = result
                    }
                } else if failed && !cancelled {
                    didFail = true
                }
            }
        }

        // If nothing has shown up after a while, say so instead of
        // leaving the user staring at a spinner.
        try? await Task.sleep(for: .seconds(6))
        if image == nil && !Task.isCancelled {
            withAnimation { isSlow = true }
        }
    }

    // MARK: - Swipe

    private func swipe(_ direction: SwipeDirection) {
        guard !isFlyingOut else { return }
        isFlyingOut = true
        onMovingChange(true)
        pastThreshold = false

        let duration = reduceMotion ? 0.15 : 0.25

        withAnimation(.easeIn(duration: duration)) {
            offset = CGSize(
                width: direction == .left ? -900 : 900,
                height: offset.height + 40
            )
        }

        // The parent swaps in the next card (a fresh view), so there's no
        // need to snap this one back to the middle first.
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) {
            onSwipe(direction)
        }
    }
}

// MARK: - Skeleton

/// Placeholder shown for the brief moment before a photo arrives.
struct SkeletonCard: View {
    var cornerRadius: CGFloat = 18

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// One sweep across the card, in seconds.
    private let period: Double = 1.2

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(colorScheme == .dark ? Color.cullDarkSurface : Color.cullSand)
            .overlay {
                if !reduceMotion {
                    // Driven by the clock rather than a one-time animation
                    // started in onAppear, which SwiftUI can drop when the
                    // screen appears while a sheet is still closing.
                    TimelineView(.animation) { context in
                        GeometryReader { geometry in
                            let width = geometry.size.width
                            let progress = context.date.timeIntervalSinceReferenceDate
                                .truncatingRemainder(dividingBy: period) / period
                            LinearGradient(
                                colors: [.clear, .white.opacity(colorScheme == .dark ? 0.14 : 0.35), .clear],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                            .frame(width: width * 0.6)
                            .offset(x: -width * 0.6 + progress * width * 1.6)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                    .allowsHitTesting(false)
                }
            }
            .overlay {
                Image(systemName: "photo")
                    .font(.system(size: 36))
                    .foregroundStyle(Color.cullTeal.opacity(0.35))
            }
            .accessibilityLabel("Loading photo")
    }
}
