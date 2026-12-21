import SwiftUI
import Photos

/// Full-screen view of one photo. Pinch or double-tap to zoom.
///
/// When `isMarkedForDeletion` is given (from the review screen) a button at
/// the bottom lets the user switch the photo between Delete and Keep.
///
/// When `store` is given (from the swipe screen) the bottom shows the
/// Cullette Pro actions: share, favorite, and add to album. Without Pro,
/// they open the Cullette Pro screen instead.
struct PhotoPreviewView: View {
    let asset: PHAsset
    var isMarkedForDeletion: Binding<Bool>? = nil
    var store: SubscriptionStore? = nil

    @Environment(\.dismiss) private var dismiss

    // Pro actions
    @State private var isFavorite = false
    @State private var shareURL: URL?
    @State private var showingPaywall = false
    @State private var showingAlbums = false
    @State private var hudMessage: String?
    @State private var favoriteCount = 0

    @State private var image: UIImage?
    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1
    @State private var pan: CGSize = .zero
    @State private var lastPan: CGSize = .zero

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .scaleEffect(scale)
                    .offset(pan)
                    .gesture(zoomGesture.simultaneously(with: panGesture))
                    .onTapGesture(count: 2) {
                        withAnimation(.spring(response: 0.3)) {
                            if scale > 1 {
                                resetZoom()
                            } else {
                                scale = 2.5
                                lastScale = 2.5
                            }
                        }
                    }
                    .accessibilityLabel(asset.accessibilityDescription)
                    .accessibilityAddTraits(.isImage)
                    .ignoresSafeArea()
            } else {
                ProgressView()
                    .tint(.white)
                    .controlSize(.large)
            }
        }
        .overlay(alignment: .topTrailing) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(.black.opacity(0.5), in: Circle())
            }
            .padding()
            .accessibilityLabel("Close")
        }
        .overlay(alignment: .bottom) {
            if let isMarkedForDeletion {
                Button {
                    isMarkedForDeletion.wrappedValue.toggle()
                } label: {
                    Label(
                        isMarkedForDeletion.wrappedValue ? "Marked for deletion — tap to keep" : "Keeping — tap to delete",
                        systemImage: isMarkedForDeletion.wrappedValue ? "trash.fill" : "heart.fill"
                    )
                    .font(.headline)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 14)
                    .frame(minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .tint(isMarkedForDeletion.wrappedValue ? Color.cullOrange : Color.cullTeal)
                .padding(.bottom, 24)
                .sensoryFeedback(.selection, trigger: isMarkedForDeletion.wrappedValue)
            } else if let store {
                // Free users see the same buttons, greyed out; tapping one
                // slides up the Cullette Pro screen.
                proActionBar(store: store)
            }
        }
        .overlay(alignment: .top) {
            if let hudMessage {
                Text(hudMessage)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.ultraThinMaterial, in: Capsule())
                    .padding(.top, 64)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .id(hudMessage)
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: hudMessage)
        .task(id: hudMessage) {
            guard hudMessage != nil else { return }
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { hudMessage = nil }
        }
        .sensoryFeedback(.success, trigger: favoriteCount)
        .sheet(isPresented: $showingPaywall) {
            if let store {
                PaywallView(store: store) {}
            }
        }
        .sheet(isPresented: $showingAlbums) {
            AlbumPickerView(asset: asset) { message in
                hudMessage = message
            }
        }
        .task(id: store?.isPro) {
            // Get the full-quality file ready so Share opens instantly.
            guard store?.isPro == true, shareURL == nil else { return }
            shareURL = try? await PhotoActions.exportFile(for: asset)
        }
        .onAppear {
            isFavorite = asset.isFavorite
        }
        .onDisappear {
            if let shareURL {
                try? FileManager.default.removeItem(at: shareURL.deletingLastPathComponent())
            }
        }
        .statusBarHidden()
        .task(id: asset.localIdentifier) {
            let options = PHImageRequestOptions()
            options.deliveryMode = .opportunistic
            options.isNetworkAccessAllowed = true

            PhotoLoader.manager.requestImage(
                for: asset,
                targetSize: PHImageManagerMaximumSize,
                contentMode: .aspectFit,
                options: options
            ) { result, info in
                let degraded = (info?[PHImageResultIsDegradedKey] as? Bool) ?? false
                guard let result else { return }
                DispatchQueue.main.async {
                    if image == nil || !degraded {
                        image = result
                    }
                }
            }
        }
    }

    // MARK: - Pro actions

    private func proActionBar(store: SubscriptionStore) -> some View {
        HStack(spacing: 28) {
            // Share (Messages, AirDrop, Mail…)
            if store.isPro, let shareURL {
                ShareLink(item: shareURL) {
                    ProActionLabel(systemImage: "square.and.arrow.up", title: "Share")
                }
                .buttonStyle(.plain)
            } else {
                Button {
                    if !store.isPro { showingPaywall = true }
                } label: {
                    ProActionLabel(
                        systemImage: "square.and.arrow.up",
                        title: "Share",
                        isLocked: !store.isPro,
                        isLoading: store.isPro
                    )
                }
                .buttonStyle(.plain)
            }

            // Favorite
            Button {
                guard store.isPro else {
                    showingPaywall = true
                    return
                }
                toggleFavorite()
            } label: {
                ProActionLabel(
                    systemImage: isFavorite ? "heart.fill" : "heart",
                    title: isFavorite ? "Favorited" : "Favorite",
                    tint: isFavorite ? .cullOrange : .white,
                    isLocked: !store.isPro
                )
            }
            .buttonStyle(.plain)

            // Album
            Button {
                if store.isPro {
                    showingAlbums = true
                } else {
                    showingPaywall = true
                }
            } label: {
                ProActionLabel(
                    systemImage: "rectangle.stack.badge.plus",
                    title: "Album",
                    isLocked: !store.isPro
                )
            }
            .buttonStyle(.plain)
        }
        .padding(.bottom, 24)
    }

    private func toggleFavorite() {
        let newValue = !isFavorite
        isFavorite = newValue
        Task {
            do {
                try await PhotoActions.setFavorite(asset, to: newValue)
                favoriteCount += 1
                hudMessage = newValue ? "Added to Favorites" : "Removed from Favorites"
            } catch {
                isFavorite = !newValue
                hudMessage = "Couldn't update Favorites"
            }
        }
    }

    // MARK: - Zoom

    private var zoomGesture: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                scale = min(max(lastScale * value.magnification, 1), 6)
            }
            .onEnded { _ in
                lastScale = scale
                if scale <= 1 {
                    withAnimation(.spring(response: 0.3)) { resetZoom() }
                }
            }
    }

    private var panGesture: some Gesture {
        DragGesture()
            .onChanged { value in
                guard scale > 1 else { return }
                pan = CGSize(
                    width: lastPan.width + value.translation.width,
                    height: lastPan.height + value.translation.height
                )
            }
            .onEnded { value in
                if scale > 1 {
                    lastPan = pan
                } else if value.translation.height > 120 {
                    // Pull down to close when not zoomed in.
                    dismiss()
                }
            }
    }

    private func resetZoom() {
        scale = 1
        lastScale = 1
        pan = .zero
        lastPan = .zero
    }
}

// MARK: - Pro Action Label

private struct ProActionLabel: View {
    let systemImage: String
    let title: String
    var tint: Color = .white
    /// Shows the Cullette Pro sparkle.
    var isLocked = false
    var isLoading = false

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                if isLoading {
                    ProgressView().tint(.white)
                } else {
                    Image(systemName: systemImage)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(tint)
                }
            }
            .frame(width: 56, height: 56)
            .background(.ultraThinMaterial, in: Circle())
            .overlay(Circle().stroke(.white.opacity(0.12), lineWidth: 1))
            // Greyed out for free users; the sparkle stays bright.
            .opacity(isLocked ? 0.4 : 1)
            .overlay(alignment: .topTrailing) {
                if isLocked {
                    Image(systemName: "sparkles")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Color.cullYellow)
                        .shadow(color: .black.opacity(0.5), radius: 2)
                        .offset(x: 2, y: -2)
                }
            }

            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white.opacity(isLocked ? 0.4 : 0.9))
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isLocked ? "\(title), Cullette Pro feature" : title)
        .accessibilityHint(isLocked ? "Opens Cullette Pro" : "")
    }
}
