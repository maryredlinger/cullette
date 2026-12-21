import SwiftUI
import Photos

/// Cullette Pro: add the current photo to a new or existing album.
struct AlbumPickerView: View {
    let asset: PHAsset
    /// Called with a confirmation like "Added to Italy 2020".
    let onAdded: (String) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var albums: [PHAssetCollection] = []
    @State private var containingIDs: Set<String> = []
    @State private var isLoading = true
    @State private var showingNewAlbum = false
    @State private var newAlbumName = ""
    @State private var errorMessage: String?
    @State private var isSaving = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        newAlbumName = ""
                        showingNewAlbum = true
                    } label: {
                        Label("New Album…", systemImage: "plus.rectangle.on.rectangle")
                            .font(.headline)
                            .foregroundStyle(Color.cullSeafoam)
                            .frame(minHeight: 44)
                    }
                }

                Section("My Albums") {
                    if isLoading {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                    } else if albums.isEmpty {
                        Text("No albums yet. Make one above.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(albums, id: \.localIdentifier) { album in
                            AlbumRow(
                                album: album,
                                alreadyIn: containingIDs.contains(album.localIdentifier)
                            ) {
                                add(to: album)
                            }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.cullDarkBackground.ignoresSafeArea())
            .navigationTitle("Add to Album")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .disabled(isSaving)
            .alert("New Album", isPresented: $showingNewAlbum) {
                TextField("Album name", text: $newAlbumName)
                Button("Cancel", role: .cancel) {}
                Button("Create") { createAlbum() }
                    .disabled(newAlbumName.trimmingCharacters(in: .whitespaces).isEmpty)
            } message: {
                Text("This photo will be added to it.")
            }
            .alert(
                "Couldn't Add Photo",
                isPresented: Binding(
                    get: { errorMessage != nil },
                    set: { if !$0 { errorMessage = nil } }
                )
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
        }
        .tint(Color.cullSeafoam)
        .task {
            let asset = asset
            let (found, containing) = await Task.detached {
                (PhotoActions.userAlbums(), PhotoActions.albumIDs(containing: asset))
            }.value
            albums = found
            containingIDs = containing
            isLoading = false
        }
    }

    private func add(to album: PHAssetCollection) {
        let title = album.localizedTitle ?? "album"
        guard !containingIDs.contains(album.localIdentifier) else {
            onAdded("Already in \(title)")
            dismiss()
            return
        }

        isSaving = true
        Task {
            do {
                try await PhotoActions.add(asset, to: album)
                onAdded("Added to \(title)")
                dismiss()
            } catch {
                errorMessage = "Cullette couldn't add the photo to \(title). Please try again."
            }
            isSaving = false
        }
    }

    private func createAlbum() {
        let name = newAlbumName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }

        isSaving = true
        Task {
            do {
                try await PhotoActions.createAlbum(named: name, with: asset)
                onAdded("Added to new album \(name)")
                dismiss()
            } catch {
                errorMessage = "Cullette couldn't create the album. Please try again."
            }
            isSaving = false
        }
    }
}

// MARK: - Album Row

private struct AlbumRow: View {
    let album: PHAssetCollection
    let alreadyIn: Bool
    let action: () -> Void

    @State private var cover: PHAsset?
    @State private var count: Int?

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Group {
                    if let cover {
                        ReviewPhotoView(asset: cover)
                    } else {
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color.cullDarkSurface)
                            .overlay {
                                Image(systemName: "photo.on.rectangle")
                                    .foregroundStyle(.secondary)
                            }
                    }
                }
                .frame(width: 52, height: 52)

                VStack(alignment: .leading, spacing: 2) {
                    Text(album.localizedTitle ?? "Untitled")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.cullSand)
                    if let count {
                        Text("\(count.formatted()) photo\(count == 1 ? "" : "s")")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                if alreadyIn {
                    Label("Added", systemImage: "checkmark.circle.fill")
                        .labelStyle(.iconOnly)
                        .font(.title3)
                        .foregroundStyle(Color.cullSeafoam)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(album.localizedTitle ?? "Untitled album")
        .accessibilityValue(alreadyIn ? "Already contains this photo" : "")
        .task {
            let album = album
            let (cover, count) = await Task.detached {
                (PhotoActions.coverAsset(of: album), PhotoActions.photoCount(in: album))
            }.value
            self.cover = cover
            self.count = count
        }
    }
}
