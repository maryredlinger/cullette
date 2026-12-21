import Foundation
import Photos

/// The shuffled stack of photos to swipe through.
///
/// For speed, a big library is never turned into thousands of photo
/// objects up front. The deck keeps Apple's fetch result (which loads
/// photos on demand) plus a shuffled list of plain numbers, and looks each
/// photo up only when it's about to be shown. That's what makes the first
/// photo appear right away instead of after several seconds.
nonisolated struct AssetDeck: RandomAccessCollection, @unchecked Sendable {

    private enum Source {
        case fetchResult(PHFetchResult<PHAsset>)
        case assets([PHAsset])
    }

    private let source: Source
    /// Shuffled positions into `source`.
    private let order: [Int]

    static let empty = AssetDeck(assets: [])

    /// A whole fetch result, shuffled, minus a few photos to leave out
    /// (ones already waiting in Review).
    ///
    /// The first photo is picked at random before anything else, and
    /// `firstPicked` is called with it right away, so its image can start
    /// loading while the rest of the deck is shuffled. It never repeats
    /// later in the deck.
    init(
        fetchResult: PHFetchResult<PHAsset>,
        excluding excluded: [PHAsset] = [],
        firstPicked: (PHAsset) -> Void = { _ in }
    ) {
        source = .fetchResult(fetchResult)

        let count = fetchResult.count
        guard count > 0 else {
            order = []
            return
        }

        var skip = Set<Int>()
        for asset in excluded {
            let index = fetchResult.index(of: asset)
            if index != NSNotFound { skip.insert(index) }
        }
        guard skip.count < count else {
            order = []
            return
        }

        // 1. Random first photo, available immediately.
        var first = Int.random(in: 0..<count)
        while skip.contains(first) {
            first = Int.random(in: 0..<count)
        }
        firstPicked(fetchResult.object(at: first))

        // 2. Everything else, shuffled, behind it.
        skip.insert(first)
        var rest = skip.count == 1
            ? Array(0..<count).filter { $0 != first }
            : (0..<count).filter { !skip.contains($0) }
        rest.shuffle()
        order = [first] + rest
    }

    /// A list of photos that's already been gathered (e.g. type filters).
    init(assets: [PHAsset], excludingIDs excluded: Set<String> = []) {
        let kept = excluded.isEmpty ? assets : assets.filter { !excluded.contains($0.localIdentifier) }
        source = .assets(kept)
        order = Array(kept.indices).shuffled()
    }

    // MARK: - Collection

    var startIndex: Int { 0 }
    var endIndex: Int { order.count }

    subscript(position: Int) -> PHAsset {
        switch source {
        case .fetchResult(let result):
            result.object(at: order[position])
        case .assets(let assets):
            assets[order[position]]
        }
    }
}
