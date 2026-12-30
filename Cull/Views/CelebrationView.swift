import SwiftUI

/// What just got deleted, for the celebration card.
struct Celebration: Identifiable, Equatable {
    let id = UUID()
    let photoCount: Int
    /// Estimated space freed by this delete.
    let bytes: Int64
    /// Everything freed since the app was opened, including this delete.
    let sessionBytes: Int64

    /// A silly line that fits the size of the cleanup.
    var quip: String {
        if bytes >= 1_000_000_000 { return Self.pick(Self.huge) }
        if photoCount >= 100 { return Self.pick(Self.many) }
        if photoCount == 1 { return Self.pick(Self.single) }
        return Self.pick(Self.regular)
    }

    private static func pick(_ lines: [String]) -> String {
        lines.randomElement() ?? lines[0]
    }

    static let huge = [
        "Your phone just exhaled.",
        "That's a whole lot of nope.",
        "Storage: liberated.",
        "Big storage energy.",
        "Your phone is so back.",
        "Gigabytes gone. Iconic.",
    ]

    static let many = [
        "So many thumbs-in-frame. Gone.",
        "Your camera roll owes you dinner.",
        "You ate. No crumbs.",
        "This is your purge era.",
        "Unhinged cleanup. Respect.",
        "Ruthless. We love that.",
    ]

    static let single = [
        "Small purge, big energy.",
        "One down. Many to go.",
        "That one had to go.",
        "Respectfully, bye.",
        "It wasn't giving.",
        "No notes. Just gone.",
    ]

    static let regular = [
        "Fewer photos. Same memories.",
        "Your camera roll thanks you.",
        "Judged and deleted.",
        "Nobody needed those.",
        "Clean roll energy.",
        "That was the move.",
    ]
}

/// Shown once after photos are deleted, then gets out of the way.
struct CelebrationView: View {
    let celebration: Celebration
    let onDismiss: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false
    @State private var quip = ""

    private var photosText: String {
        "\(celebration.photoCount) photo\(celebration.photoCount == 1 ? "" : "s") deleted"
    }

    /// Only mention the session total once there's more than this delete.
    private var showsSessionTotal: Bool {
        celebration.sessionBytes > celebration.bytes
    }

    var body: some View {
        ZStack {
            Color.black.opacity(appeared ? 0.55 : 0)
                .ignoresSafeArea()

            VStack(spacing: 10) {
                if celebration.bytes > 0 {
                    Text("\(PhotoLoader.formattedBytes(celebration.bytes)) freed")
                        .font(.system(size: 34, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .contentTransition(.numericText())
                }

                Text(quip)
                    .font(.headline)
                    .foregroundStyle(Color.cullYellow)
                    .multilineTextAlignment(.center)

                Text(photosText + (showsSessionTotal
                    ? " · \(PhotoLoader.formattedBytes(celebration.sessionBytes)) this session"
                    : ""))
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.75))
                    .multilineTextAlignment(.center)

                Button(action: onDismiss) {
                    Text("Keep going")
                        .font(.headline)
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(Color.cullYellow, in: Capsule())
                }
                .padding(.top, 10)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 28)
            .frame(maxWidth: 340)
            .background(Color.cullDarkSurface, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .strokeBorder(.white.opacity(0.08))
            )
            .shadow(color: .black.opacity(0.4), radius: 24, y: 10)
            .scaleEffect(appeared ? 1 : 0.85)
            .opacity(appeared ? 1 : 0)
            .padding(.horizontal, 24)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isModal)

            if !reduceMotion {
                ConfettiRain()
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onDismiss)
        .sensoryFeedback(.success, trigger: appeared) { _, isShown in isShown }
        .onAppear {
            quip = celebration.quip
            withAnimation(.spring(response: 0.45, dampingFraction: 0.7)) {
                appeared = true
            }
        }
        .task {
            try? await Task.sleep(for: .seconds(5))
            if !Task.isCancelled { onDismiss() }
        }
    }
}

// MARK: - Confetti

/// Brand-colored confetti that rains down once, then stops drawing.
private struct ConfettiRain: View {

    private struct Piece {
        let x: CGFloat          // 0...1 across the screen
        let delay: Double       // seconds before it starts falling
        let speed: CGFloat      // screen heights per second
        let drift: CGFloat      // sideways sway, points
        let swayRate: Double
        let spin: Double        // radians per second
        let flipRate: Double    // 3D-ish tumble
        let size: CGSize
        let color: Color
        let isCircle: Bool
    }

    private static let colors: [Color] = [.cullOrange, .cullYellow, .cullTeal, .cullSeafoam, .cullSand, .white]

    private let pieces: [Piece] = (0..<140).map { _ in
        Piece(
            x: .random(in: 0...1),
            delay: .random(in: 0...0.9),
            speed: .random(in: 0.35...0.6),
            drift: .random(in: 10...40),
            swayRate: .random(in: 1.5...3.5),
            spin: .random(in: -6...6),
            flipRate: .random(in: 3...9),
            size: CGSize(width: .random(in: 6...10), height: .random(in: 10...16)),
            color: colors.randomElement()!,
            isCircle: .random(in: 0...1) < 0.2
        )
    }

    @State private var start = Date()

    var body: some View {
        TimelineView(.animation) { context in
            Canvas { canvas, size in
                let elapsed = context.date.timeIntervalSince(start)
                for piece in pieces {
                    let t = elapsed - piece.delay
                    guard t > 0 else { continue }

                    let y = -20 + CGFloat(t) * piece.speed * size.height
                    guard y < size.height + 20 else { continue }

                    let x = piece.x * size.width + sin(t * piece.swayRate) * piece.drift
                    // Fade out over the last bit of the fall.
                    let fade = min(1, max(0, (size.height + 20 - y) / 120))

                    var ctx = canvas
                    ctx.opacity = fade
                    ctx.translateBy(x: x, y: y)
                    ctx.rotate(by: .radians(t * piece.spin))
                    // Squash the width to look like it's tumbling.
                    ctx.scaleBy(x: CGFloat(abs(cos(t * piece.flipRate))) * 0.8 + 0.2, y: 1)

                    let rect = CGRect(
                        x: -piece.size.width / 2, y: -piece.size.height / 2,
                        width: piece.size.width, height: piece.isCircle ? piece.size.width : piece.size.height
                    )
                    let path = piece.isCircle
                        ? Path(ellipseIn: rect)
                        : Path(roundedRect: rect, cornerRadius: 1.5)
                    ctx.fill(path, with: .color(piece.color))
                }
            }
        }
        .onAppear { start = Date() }
    }
}

#Preview {
    ZStack {
        Color.black.ignoresSafeArea()
        CelebrationView(
            celebration: Celebration(photoCount: 212, bytes: 1_400_000_000, sessionBytes: 3_100_000_000),
            onDismiss: {}
        )
    }
}
