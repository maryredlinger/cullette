import SwiftUI
import Photos
import UIKit

/// Share, Favorite and Album buttons stacked on the right of the swipe
/// screen, for the photo currently on top.
///
/// They start tucked away behind a small arrow. Tapping it slides them out
/// (and they stay out); tapping again tucks them back. The choice is
/// remembered between launches.
///
/// Cullette Pro only: free users see them greyed out with a sparkle, and a
/// tap opens the Cullette Pro screen instead.
struct DeckActionRail: View {
    let asset: PHAsset
    let store: SubscriptionStore
    /// A free user tapped a locked button.
    let onLocked: () -> Void
    /// Short confirmation to show, e.g. "Added to Favorites".
    let onMessage: (String) -> Void

    @State private var favoriteOverrides: [String: Bool] = [:]
    @State private var isExporting = false
    @State private var shareItem: ShareItem?
    @State private var showingAlbums = false
    @State private var favoriteCount = 0
    @AppStorage("deckActionsExpanded") private var isExpanded = false

    private var isLocked: Bool { !store.isPro }

    private var isFavorite: Bool {
        favoriteOverrides[asset.localIdentifier] ?? asset.isFavorite
    }

    var body: some View {
        VStack(spacing: 14) {
            actionButtons

            Button {
                isExpanded.toggle()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
                    .rotationEffect(.degrees(isExpanded ? 180 : 0))
                    .animation(.spring(response: 0.38, dampingFraction: 0.8), value: isExpanded)
                    .frame(width: 36, height: 36)
                    .background(.black.opacity(0.28), in: Circle())
                    .background(.ultraThinMaterial.opacity(0.6), in: Circle())
                    .overlay(Circle().stroke(.white.opacity(0.15), lineWidth: 1))
                    .opacity(0.85)
                    .frame(width: 56, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(isExpanded ? "Hide photo actions" : "Show photo actions")
            .accessibilityHint("Share, Favorite and Add to Album")
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: isExpanded)
        .sensoryFeedback(.success, trigger: favoriteCount)
        .sheet(item: $shareItem, onDismiss: cleanUpShareFile) { item in
            ShareSheet(items: [item.url])
                .presentationDetents([.medium, .large])
                .ignoresSafeArea()
        }
        .sheet(isPresented: $showingAlbums) {
            AlbumPickerView(asset: asset) { message in
                onMessage(message)
            }
        }
        #if DEBUG
        .task { await previewAlbumsIfAsked() }
        #endif
    }

    #if DEBUG
    private static var didPreviewAlbums = false

    /// Launch with -CullPreviewAlbums "Hikes:9,10,11|Pup:7" to make those
    /// albums from library positions (counting from 1), if they don't exist
    /// yet, and open Add to Album. For App Store screenshots.
    private func previewAlbumsIfAsked() async {
        guard !Self.didPreviewAlbums,
              let spec = UserDefaults.standard.string(forKey: "CullPreviewAlbums") else { return }
        Self.didPreviewAlbums = true

        let all = PHAsset.fetchAssets(with: .image, options: nil)
        let existing = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .albumRegular, options: nil)
        var titles = Set<String>()
        existing.enumerateObjects { album, _, _ in titles.insert(album.localizedTitle ?? "") }

        for entry in spec.split(separator: "|") {
            let parts = entry.split(separator: ":", maxSplits: 1)
            let title = String(parts[0])
            guard !titles.contains(title) else { continue }
            let positions = parts.count > 1
                ? parts[1].split(separator: ",").compactMap { Int($0) }.map { $0 - 1 }.filter { (0..<all.count).contains($0) }
                : []
            let assets = all.objects(at: IndexSet(positions))
            try? await PHPhotoLibrary.shared().performChanges {
                let request = PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: title)
                request.addAssets(assets as NSArray)
            }
        }
        showingAlbums = true
    }
    #endif

    /// How far off to the right the buttons wait when tucked away: past
    /// the screen edge.
    private let hiddenOffset: CGFloat = 130

    /// Slides one button in from the right (or back out). `position` counts
    /// up from the arrow, so the nearest button moves first when opening
    /// and the farthest moves first when closing.
    private func slide(_ position: Int, of count: Int) -> some ViewModifier {
        SlideFromEdge(
            isShown: isExpanded,
            offset: hiddenOffset,
            delay: Double(isExpanded ? position : count - 1 - position) * 0.05
        )
    }

    private var actionButtons: some View {
        VStack(spacing: 14) {
            Button(action: share) {
                RailButtonLabel(
                    systemImage: "square.and.arrow.up",
                    title: "Share",
                    isLocked: isLocked,
                    isLoading: isExporting
                )
            }
            .modifier(slide(2, of: 3))

            Button(action: toggleFavorite) {
                RailButtonLabel(
                    systemImage: isFavorite ? "heart.fill" : "heart",
                    title: isFavorite ? "Remove from Favorites" : "Add to Favorites",
                    tint: isFavorite && !isLocked ? .cullOrange : .white,
                    isLocked: isLocked
                )
            }
            .modifier(slide(1, of: 3))

            Button {
                if isLocked { onLocked() } else { showingAlbums = true }
            } label: {
                RailButtonLabel(
                    systemImage: "rectangle.stack.badge.plus",
                    title: "Add to Album",
                    isLocked: isLocked
                )
            }
            .modifier(slide(0, of: 3))
        }
    }

    // MARK: - Actions

    private func share() {
        guard !isLocked else { return onLocked() }
        guard !isExporting else { return }

        // The full-quality file is only prepared when Share is tapped, so
        // swiping never pays the cost of exporting every photo.
        isExporting = true
        let target = asset
        Task {
            defer { isExporting = false }
            do {
                let url = try await PhotoActions.exportFile(for: target)
                shareItem = ShareItem(url: url)
            } catch {
                onMessage("Couldn't prepare this photo")
            }
        }
    }

    private func cleanUpShareFile() {
        // exportFile writes into its own temporary folder.
        if let url = shareItem?.url {
            try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
        }
        shareItem = nil
    }

    private func toggleFavorite() {
        guard !isLocked else { return onLocked() }

        let id = asset.localIdentifier
        let newValue = !isFavorite
        favoriteOverrides[id] = newValue
        let target = asset
        Task {
            do {
                try await PhotoActions.setFavorite(target, to: newValue)
                favoriteCount += 1
                onMessage(newValue ? "Added to Favorites" : "Removed from Favorites")
            } catch {
                favoriteOverrides[id] = !newValue
                onMessage("Couldn't update Favorites")
            }
        }
    }
}

// MARK: - Pieces

/// Keeps a button in place but slides it off the right edge when hidden,
/// so it glides in right to left and back out left to right.
private struct SlideFromEdge: ViewModifier {
    let isShown: Bool
    let offset: CGFloat
    let delay: Double

    func body(content: Content) -> some View {
        content
            .offset(x: isShown ? 0 : offset)
            .animation(.spring(response: 0.42, dampingFraction: 0.78).delay(delay), value: isShown)
            .allowsHitTesting(isShown)
            .accessibilityHidden(!isShown)
    }
}

private struct ShareItem: Identifiable {
    let id = UUID()
    let url: URL
}

/// The standard iPhone share sheet (Messages, AirDrop, Save, …).
private struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

/// A see-through round button that sits over the photo.
private struct RailButtonLabel: View {
    let systemImage: String
    /// Spoken by VoiceOver; not shown, to keep the screen clean.
    let title: String
    var tint: Color = .white
    var isLocked = false
    var isLoading = false

    var body: some View {
        ZStack {
            if isLoading {
                ProgressView().tint(.white)
            } else {
                Image(systemName: systemImage)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(tint)
                    .contentTransition(.symbolEffect(.replace))
            }
        }
        .frame(width: 50, height: 50)
        .background(.black.opacity(0.28), in: Circle())
        .background(.ultraThinMaterial.opacity(0.6), in: Circle())
        .overlay(Circle().stroke(.white.opacity(0.15), lineWidth: 1))
        .shadow(color: .black.opacity(0.25), radius: 6, y: 2)
        // Slightly see-through so the photo shows behind; more so when
        // locked. The sparkle stays bright.
        .opacity(isLocked ? 0.5 : 0.85)
        .overlay(alignment: .topTrailing) {
            if isLocked {
                Image(systemName: "sparkles")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Color.cullYellow)
                    .shadow(color: .black.opacity(0.6), radius: 2)
                    .offset(x: 2, y: -2)
            }
        }
        .frame(width: 56, height: 56)
        .contentShape(Circle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isLocked ? "\(title), Cullette Pro feature" : title)
        .accessibilityHint(isLocked ? "Opens Cullette Pro" : "")
        .accessibilityAddTraits(.isButton)
    }
}
