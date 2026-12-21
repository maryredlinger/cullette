import SwiftUI

/// The "Cullette" name shown in the header, as styled text.
/// Stands in for a logo image until there's a final one.
struct CulletteWordmark: View {
    var size: CGFloat = 28

    var body: some View {
        Text("Cullette")
            .font(.system(size: size, weight: .heavy, design: .rounded))
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.35), radius: 4)
            .lineLimit(1)
            .fixedSize()
            .accessibilityLabel("Cullette")
    }
}

#Preview {
    CulletteWordmark()
        .padding()
        .background(Color.cullDarkBackground)
}
