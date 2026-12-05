import SwiftUI
import Photos

enum SwipeDirection {
    case left
    case right
}

/// What the user decided about one photo in the deck.
enum Decision {
    case keep
    case delete
    case skip
}

/// Lets a PHAsset drive `.sheet(item:)` / `.fullScreenCover(item:)`.
struct IdentifiedAsset: Identifiable {
    let asset: PHAsset
    var id: String { asset.localIdentifier }
}
