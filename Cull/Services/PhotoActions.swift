import Foundation
import Photos
import UniformTypeIdentifiers

/// Cullette Pro actions on a single photo: favorite, albums, and sharing.
/// All changes go through the Photos library, so they show up in the
/// Photos app too.
enum PhotoActions {

    // MARK: - Favorite

    /// Sets the same heart as the Photos app. Returns the new state.
    static func setFavorite(_ asset: PHAsset, to isFavorite: Bool) async throws {
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest(for: asset).isFavorite = isFavorite
        }
    }

    // MARK: - Albums

    /// The user's own albums, alphabetical. (Smart albums like Favorites
    /// and shared iCloud albums can't be added to by apps.)
    nonisolated static func userAlbums() -> [PHAssetCollection] {
        let result = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .albumRegular, options: nil)
        var albums: [PHAssetCollection] = []
        result.enumerateObjects { album, _, _ in
            if album.canPerform(.addContent) {
                albums.append(album)
            }
        }
        return albums.sorted {
            ($0.localizedTitle ?? "").localizedCaseInsensitiveCompare($1.localizedTitle ?? "") == .orderedAscending
        }
    }

    /// IDs of the albums this photo is already in.
    nonisolated static func albumIDs(containing asset: PHAsset) -> Set<String> {
        let result = PHAssetCollection.fetchAssetCollectionsContaining(asset, with: .album, options: nil)
        var ids = Set<String>()
        result.enumerateObjects { album, _, _ in ids.insert(album.localIdentifier) }
        return ids
    }

    nonisolated static func photoCount(in album: PHAssetCollection) -> Int {
        PHAsset.fetchAssets(in: album, options: nil).count
    }

    /// Most recent photo in the album, for its thumbnail.
    nonisolated static func coverAsset(of album: PHAssetCollection) -> PHAsset? {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.fetchLimit = 1
        return PHAsset.fetchAssets(in: album, options: options).firstObject
    }

    static func add(_ asset: PHAsset, to album: PHAssetCollection) async throws {
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetCollectionChangeRequest(for: album)?.addAssets([asset] as NSArray)
        }
    }

    static func createAlbum(named title: String, with asset: PHAsset) async throws {
        try await PHPhotoLibrary.shared().performChanges {
            let request = PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: title)
            request.addAssets([asset] as NSArray)
        }
    }

    // MARK: - Share

    /// Saves the original photo (full quality, original format) to a
    /// temporary file so the share sheet can send it.
    static func exportFile(for asset: PHAsset) async throws -> URL {
        let options = PHImageRequestOptions()
        options.isNetworkAccessAllowed = true
        options.deliveryMode = .highQualityFormat
        options.version = .current

        let (data, typeIdentifier): (Data, String?) = try await withCheckedThrowingContinuation { continuation in
            PHImageManager.default().requestImageDataAndOrientation(for: asset, options: options) { data, uti, _, info in
                if let data {
                    continuation.resume(returning: (data, uti))
                } else {
                    let error = (info?[PHImageErrorKey] as? Error) ?? CocoaError(.fileReadUnknown)
                    continuation.resume(throwing: error)
                }
            }
        }

        let resource = PHAssetResource.assetResources(for: asset).first
        var name = resource?.originalFilename ?? "Photo"
        if (name as NSString).pathExtension.isEmpty,
           let ext = typeIdentifier.flatMap({ UTType($0)?.preferredFilenameExtension }) {
            name += ".\(ext)"
        }

        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("Share-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(name)
        try data.write(to: url)
        return url
    }
}
