import SwiftUI
import Photos

/// Shared image loading for Cull.
///
/// Uses a caching image manager so the next few photos in the deck are
/// already decoded by the time the user swipes to them. That removes the
/// blank-spinner gap that happened when every photo was requested at full
/// resolution only once it reached the screen.
enum PhotoLoader {

    /// Thread-safe per Apple, so it's used from background threads too.
    nonisolated(unsafe) static let manager = PHCachingImageManager()

    /// Large enough to look sharp full-screen on any iPhone, small enough
    /// to decode quickly. (The old code asked for the original file.)
    nonisolated static let cardTargetSize = CGSize(width: 2000, height: 2000)

    static let thumbnailTargetSize = CGSize(width: 500, height: 500)

    nonisolated static var cardOptions: PHImageRequestOptions {
        let options = PHImageRequestOptions()
        // Opportunistic delivers a quick low-res version first, then the
        // sharp one, so there is always something on screen.
        options.deliveryMode = .opportunistic
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = true
        return options
    }

    static var thumbnailOptions: PHImageRequestOptions {
        let options = PHImageRequestOptions()
        options.deliveryMode = .opportunistic
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = true
        return options
    }

    // MARK: - Prefetch

    private static var cachedAssets: [PHAsset] = []

    /// Keep the next few cards warm and let go of the ones we've passed.
    /// The caching calls run in the background so they never stall
    /// swiping or animations.
    static func prefetch(_ assets: [PHAsset]) {
        let newIDs = Set(assets.map(\.localIdentifier))
        let stale = cachedAssets.filter { !newIDs.contains($0.localIdentifier) }
        cachedAssets = assets

        Task.detached(priority: .utility) {
            if !stale.isEmpty {
                manager.stopCachingImages(
                    for: stale,
                    targetSize: cardTargetSize,
                    contentMode: .aspectFit,
                    options: cardOptions
                )
            }
            warmUp(assets)
        }
    }

    /// Starts loading these photos' images. Safe to call off the main thread.
    nonisolated static func warmUp(_ assets: [PHAsset]) {
        manager.startCachingImages(
            for: assets,
            targetSize: cardTargetSize,
            contentMode: .aspectFit,
            options: cardOptions
        )
    }

    // MARK: - Storage Estimate

    /// Rough on-disk size of a set of photos, used for the
    /// "space you'll free up" figures. Runs off the main thread.
    nonisolated static func estimatedBytes(of assets: [PHAsset]) async -> Int64 {
        await Task.detached(priority: .utility) {
            assets.reduce(Int64(0)) { total, asset in
                let resources = PHAssetResource.assetResources(for: asset)
                let size = resources.reduce(Int64(0)) { sum, resource in
                    sum + ((resource.value(forKey: "fileSize") as? Int64) ?? 0)
                }
                return total + size
            }
        }.value
    }

    static func formattedBytes(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}

// MARK: - Accessibility description

extension PHAsset {
    /// "Photo from March 4, 2024" — used as the VoiceOver label.
    var accessibilityDescription: String {
        guard let creationDate else { return "Photo" }
        let date = creationDate.formatted(date: .long, time: .omitted)
        return "Photo from \(date)"
    }
}
