import SwiftUI
import Photos

/// Final check before anything is deleted.
///
/// Every photo starts marked for deletion. Tapping the badge switches it to
/// Keep (and back); tapping the photo opens it full screen. Nothing changes
/// in the user's library until they tap Delete and confirm the iOS prompt.
struct ReviewView: View {
    @Binding var markedForDeletion: [PHAsset]
    let onDeleted: (_ deleted: [PHAsset], _ bytes: Int64) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    /// Photos switched back to Keep while on this screen. They stay visible
    /// (dimmed) so the user can change their mind again, and are taken off
    /// the deletion list when the screen closes.
    @State private var keptIDs: Set<String> = []
    @State private var previewAsset: IdentifiedAsset?
    @State private var isDeleting = false
    @State private var deletionError: String?
    @State private var bytesToFree: Int64 = 0

    /// Snapshot of what was marked when the screen opened, so the grid
    /// doesn't reshuffle while the user is toggling.
    @State private var gridPhotos: [PHAsset] = []

    private var photosToDelete: [PHAsset] {
        gridPhotos.filter { !keptIDs.contains($0.localIdentifier) }
    }

    private var deleteCount: Int { photosToDelete.count }

    private var tealAccent: Color {
        colorScheme == .dark ? .cullSeafoam : .cullTeal
    }

    var body: some View {
        NavigationStack {
            Group {
                if gridPhotos.isEmpty {
                    emptyState
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            instructions
                            grid
                        }
                        .padding(16)
                    }
                    .safeAreaInset(edge: .bottom) {
                        deletePanel
                    }
                }
            }
            .background(
                (colorScheme == .dark ? Color.cullDarkBackground : Color.cullBackground)
                    .ignoresSafeArea()
            )
            .navigationTitle("Review")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                        .disabled(isDeleting)
                }
                if !gridPhotos.isEmpty {
                    ToolbarItem(placement: .primaryAction) {
                        Button(keptIDs.count == gridPhotos.count ? "Mark All" : "Keep All") {
                            withAnimation(.snappy) {
                                if keptIDs.count == gridPhotos.count {
                                    keptIDs.removeAll()
                                } else {
                                    keptIDs = Set(gridPhotos.map(\.localIdentifier))
                                }
                            }
                        }
                        .disabled(isDeleting)
                    }
                }
            }
            .alert(
                "Couldn't Delete Photos",
                isPresented: Binding(
                    get: { deletionError != nil },
                    set: { if !$0 { deletionError = nil } }
                )
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(deletionError ?? "")
            }
            .fullScreenCover(item: $previewAsset) { item in
                PhotoPreviewView(
                    asset: item.asset,
                    isMarkedForDeletion: markedBinding(for: item.asset)
                )
            }
        }
        .interactiveDismissDisabled(isDeleting)
        .onAppear {
            gridPhotos = markedForDeletion
        }
        .onDisappear {
            commitKeptPhotos()
        }
        .task(id: photosToDelete.map(\.localIdentifier)) {
            bytesToFree = await PhotoLoader.estimatedBytes(of: photosToDelete)
        }
    }

    // MARK: - Sections

    private var instructions: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(deleteCount) of \(gridPhotos.count) photo\(gridPhotos.count == 1 ? "" : "s") will be deleted")
                .font(.headline)
                .contentTransition(.numericText())
            Text("Tap a photo to see it full size. Tap its badge to switch between Delete and Keep.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private var grid: some View {
        LazyVGrid(
            // Two columns on most phones, three on larger screens.
            columns: [GridItem(.adaptive(minimum: 150), spacing: 12)],
            spacing: 12
        ) {
            ForEach(gridPhotos, id: \.localIdentifier) { asset in
                ReviewTile(
                    asset: asset,
                    isMarked: !keptIDs.contains(asset.localIdentifier),
                    onToggle: { toggle(asset) },
                    onOpen: { previewAsset = IdentifiedAsset(asset: asset) }
                )
            }
        }
        .sensoryFeedback(.selection, trigger: keptIDs)
    }

    private var deletePanel: some View {
        VStack(spacing: 10) {
            Group {
                if deleteCount == 0 {
                    Text("Nothing will be deleted. Tap Done to go back.")
                } else {
                    Text("\(deleteCount) photo\(deleteCount == 1 ? "" : "s")\(bytesToFree > 0 ? " (about \(PhotoLoader.formattedBytes(bytesToFree)))" : "") will move to **Recently Deleted** in the Photos app. You can recover them there for 30 days. iOS will ask you to confirm.")
                }
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)

            Button {
                deletePhotos()
            } label: {
                HStack(spacing: 8) {
                    if isDeleting {
                        ProgressView().tint(.white)
                    } else {
                        Image(systemName: "trash")
                    }
                    Text(deleteCount == 0
                         ? "No Photos to Delete"
                         : "Delete \(deleteCount) Photo\(deleteCount == 1 ? "" : "s")")
                }
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 50)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color.cullOrange)
            .disabled(deleteCount == 0 || isDeleting)
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background(.regularMaterial)
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "checkmark.circle")
                .font(.system(size: 44, weight: .semibold))
                .foregroundStyle(tealAccent)
                .accessibilityHidden(true)

            Text("Nothing to delete")
                .font(.title2.weight(.semibold))

            Text("Photos you swipe left on will show up here so you can check them before deleting.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Selection

    private func toggle(_ asset: PHAsset) {
        withAnimation(.snappy) {
            let id = asset.localIdentifier
            if keptIDs.contains(id) {
                keptIDs.remove(id)
            } else {
                keptIDs.insert(id)
            }
        }
    }

    private func markedBinding(for asset: PHAsset) -> Binding<Bool> {
        Binding(
            get: { !keptIDs.contains(asset.localIdentifier) },
            set: { marked in
                if marked {
                    keptIDs.remove(asset.localIdentifier)
                } else {
                    keptIDs.insert(asset.localIdentifier)
                }
            }
        )
    }

    /// Photos switched to Keep leave the deletion list for good.
    private func commitKeptPhotos() {
        guard !keptIDs.isEmpty else { return }
        markedForDeletion.removeAll { keptIDs.contains($0.localIdentifier) }
    }

    // MARK: - Delete

    private func deletePhotos() {
        let toDelete = photosToDelete
        let bytes = bytesToFree
        guard !toDelete.isEmpty else { return }

        isDeleting = true

        // iOS always shows its own "Allow Cull to delete…" prompt here. That
        // is the final confirmation, so we no longer show a second alert of
        // our own first — the panel above explains what will happen instead.
        PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest.deleteAssets(toDelete as NSArray)
        } completionHandler: { success, error in
            DispatchQueue.main.async {
                isDeleting = false

                if success {
                    let deletedIDs = Set(toDelete.map(\.localIdentifier))
                    markedForDeletion.removeAll {
                        deletedIDs.contains($0.localIdentifier) || keptIDs.contains($0.localIdentifier)
                    }
                    onDeleted(toDelete, bytes)
                    dismiss()
                } else if isUserCancellation(error) {
                    // They tapped "Don't Allow" on the iOS prompt. That's a
                    // choice, not an error: stay here with selections intact.
                } else {
                    deletionError = """
                    Cullette couldn't delete these photos right now.

                    Nothing was removed and your selections are still here. Please try again in a moment.
                    """
                }
            }
        }
    }

    private func isUserCancellation(_ error: Error?) -> Bool {
        guard let nsError = error as NSError? else { return false }
        return nsError.domain == PHPhotosErrorDomain
            && nsError.code == PHPhotosError.userCancelled.rawValue
    }
}

// MARK: - Review Tile

private struct ReviewTile: View {
    let asset: PHAsset
    let isMarked: Bool
    let onToggle: () -> Void
    let onOpen: () -> Void

    var body: some View {
        ReviewPhotoView(asset: asset)
            .opacity(isMarked ? 1 : 0.45)
            .saturation(isMarked ? 1 : 0.3)
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(isMarked ? Color.cullOrange : Color.clear, lineWidth: 3)
            )
            .contentShape(Rectangle())
            .onTapGesture(perform: onOpen)
            .overlay(alignment: .bottomTrailing) {
                Button(action: onToggle) {
                    Label(isMarked ? "Delete" : "Keep", systemImage: isMarked ? "trash.fill" : "heart.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            Capsule().fill(isMarked ? Color.cullOrange : Color.cullTeal)
                        )
                        .overlay(Capsule().stroke(.white.opacity(0.9), lineWidth: 1.5))
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(4)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(asset.accessibilityDescription)
            .accessibilityValue(isMarked ? "Will be deleted" : "Will be kept")
            .accessibilityHint("Double-tap to switch between delete and keep.")
            .accessibilityAction { onToggle() }
            .accessibilityAction(named: "View full screen") { onOpen() }
    }
}

// MARK: - Review Photo

struct ReviewPhotoView: View {
    let asset: PHAsset

    @State private var image: UIImage?

    var body: some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    SkeletonCard(cornerRadius: 0)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Color.cullPhotoBorder.opacity(0.5), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.15), radius: 2, x: 0, y: 1)
            .task(id: asset.localIdentifier) {
                PhotoLoader.manager.requestImage(
                    for: asset,
                    targetSize: PhotoLoader.thumbnailTargetSize,
                    contentMode: .aspectFill,
                    options: PhotoLoader.thumbnailOptions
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
}

#Preview {
    ReviewView(markedForDeletion: .constant([])) { _, _ in }
}
