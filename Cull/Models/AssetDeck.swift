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

        var skip = Set<Int>()
        for asset in excluded {
            let index = fetchResult.index(of: asset)
            if index != NSNotFound { skip.insert(index) }
        }

        order = Self.shuffledOrder(count: fetchResult.count, skipping: skip, preferredFirst: Self.debugPhotos.first, thenPreferred: Array(Self.debugPhotos.dropFirst())) { first in
            firstPicked(fetchResult.object(at: first))
        }
    }

    /// Positions `0..<count`, minus `skip`, in random order.
    ///
    /// 1. A random first position is picked and handed to `firstPicked`
    ///    right away (so its photo can start loading).
    /// 2. Everything else is shuffled behind it. The first never repeats.
    static func shuffledOrder(
        count: Int,
        skipping skip: Set<Int> = [],
        preferredFirst: Int? = nil,
        thenPreferred: [Int] = [],
        firstPicked: (Int) -> Void = { _ in }
    ) -> [Int] {
        let available = skip.isEmpty ? count : (0..<count).filter { !skip.contains($0) }.count
        guard available > 0 else { return [] }

        var first = Int.random(in: 0..<count)
        while skip.contains(first) {
            first = Int.random(in: 0..<count)
        }
        if let preferredFirst, (0..<count).contains(preferredFirst), !skip.contains(preferredFirst) {
            first = preferredFirst
        }
        firstPicked(first)

        var rest = (0..<count).filter { $0 != first && !skip.contains($0) }
        rest.shuffle()
        // Positions asked to come next go right after the first, in order.
        let next = thenPreferred.filter { rest.contains($0) }
        rest.removeAll { next.contains($0) }
        return [first] + next + rest
    }

    /// Debug builds only: launch with `-CullFirstPhoto 15,9` to start on
    /// library position 15 with 9 next (counting from 1). Used for App
    /// Store screenshots, so the photo behind a swipe can be chosen too.
    private static var debugPhotos: [Int] {
        #if DEBUG
        let spec = UserDefaults.standard.string(forKey: "CullFirstPhoto") ?? ""
        return spec.split(separator: ",").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
            .filter { $0 > 0 }.map { $0 - 1 }
        #else
        return []
        #endif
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
