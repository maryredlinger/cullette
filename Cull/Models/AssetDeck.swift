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
    init(fetchResult: PHFetchResult<PHAsset>, excluding excluded: [PHAsset] = []) {
        source = .fetchResult(fetchResult)

        var skip = Set<Int>()
        for asset in excluded {
            let index = fetchResult.index(of: asset)
            if index != NSNotFound { skip.insert(index) }
        }

        let all = 0..<fetchResult.count
        order = skip.isEmpty
            ? Array(all).shuffled()
            : all.filter { !skip.contains($0) }.shuffled()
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
