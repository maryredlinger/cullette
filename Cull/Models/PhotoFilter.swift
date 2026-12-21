import Foundation
import Photos

/// Cull Pro: which photos to swipe through.
///
/// Filters in different sections combine ("Screenshots from 2020").
/// Several types together mean "any of these" ("Screenshots or Selfies").
nonisolated struct PhotoFilter: Equatable {

    enum DateOption: Equatable {
        case anyTime
        case year(Int)
        case custom(start: Date, end: Date)
    }

    var date: DateOption = .anyTime
    var types: Set<PhotoType> = []
    var skipFavorites = false

    static let none = PhotoFilter()

    var isActive: Bool { self != .none }

    /// Short description, e.g. "2020 · Screenshots, Selfies · No favorites".
    var summary: String {
        var parts: [String] = []

        switch date {
        case .anyTime:
            break
        case .year(let year):
            parts.append(String(year))
        case .custom(let start, let end):
            let style = Date.FormatStyle(date: .abbreviated, time: .omitted)
            parts.append("\(start.formatted(style)) – \(end.formatted(style))")
        }

        if !types.isEmpty {
            parts.append(
                PhotoType.allCases
                    .filter { types.contains($0) }
                    .map(\.title)
                    .joined(separator: ", ")
            )
        }

        if skipFavorites {
            parts.append("No favorites")
        }

        return parts.isEmpty ? "All photos" : parts.joined(separator: " · ")
    }

    // MARK: - Fetching

    /// The shuffled deck to swipe through. Run off the main thread.
    ///
    /// With no type chosen (the common case) this stays fast even for huge
    /// libraries: photos are looked up one at a time as they're shown.
    func makeDeck(
        excluding marked: [PHAsset],
        excludingIDs excludedIDs: Set<String>,
        firstPicked: (PHAsset) -> Void = { _ in }
    ) -> AssetDeck {
        if types.isEmpty {
            let result = PHAsset.fetchAssets(with: .image, options: options(basePredicate()))
            return AssetDeck(fetchResult: result, excluding: marked, firstPicked: firstPicked)
        }
        let markedIDs = Set(marked.map(\.localIdentifier))
        return AssetDeck(assets: fetchAssets(), excludingIDs: excludedIDs.union(markedIDs))
    }

    /// How many photos match, for the "Show 240 photos" button.
    func matchCount() -> Int {
        if types.isEmpty {
            // Apple counts without loading each photo.
            return PHAsset.fetchAssets(with: .image, options: options(basePredicate())).count
        }
        return fetchAssets().count
    }

    /// The photos that match, in library order. Run off the main thread.
    func fetchAssets() -> [PHAsset] {
        let base = basePredicate()

        // No type chosen: every photo in the date range.
        guard !types.isEmpty else {
            return Self.assets(in: PHAsset.fetchAssets(with: .image, options: options(base)))
        }

        var seen = Set<String>()
        var matches: [PHAsset] = []

        func add(_ result: PHFetchResult<PHAsset>) {
            result.enumerateObjects { asset, _, _ in
                if seen.insert(asset.localIdentifier).inserted {
                    matches.append(asset)
                }
            }
        }

        // Types Apple tags on the photo itself.
        var typePredicates = types.compactMap(\.subtype).map {
            NSPredicate(format: "(mediaSubtypes & %d) != 0", $0.rawValue)
        }
        if types.contains(.bursts) {
            typePredicates.append(NSPredicate(format: "burstIdentifier != nil"))
        }

        if !typePredicates.isEmpty {
            let anyType = NSCompoundPredicate(orPredicateWithSubpredicates: typePredicates)
            let opts = options(combine(base, anyType))
            // Normally a burst shows as one photo; when culling bursts,
            // show every shot in it.
            opts.includeAllBurstAssets = types.contains(.bursts)
            add(PHAsset.fetchAssets(with: .image, options: opts))
        }

        // Selfies have no tag; Apple keeps them in a built-in album.
        if types.contains(.selfies),
           let album = PHAssetCollection.fetchAssetCollections(
               with: .smartAlbum,
               subtype: .smartAlbumSelfPortraits,
               options: nil
           ).firstObject {
            add(PHAsset.fetchAssets(in: album, options: options(combine(base, NSPredicate(format: "mediaType == %d", PHAssetMediaType.image.rawValue)))))
        }

        return matches
    }

    /// The range of years that have photos, newest first.
    static func availableYears() -> [Int] {
        func edgeDate(ascending: Bool) -> Date? {
            let options = PHFetchOptions()
            options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: ascending)]
            options.fetchLimit = 1
            return PHAsset.fetchAssets(with: .image, options: options).firstObject?.creationDate
        }

        guard let oldest = edgeDate(ascending: true),
              let newest = edgeDate(ascending: false) else { return [] }

        let calendar = Calendar.current
        let first = calendar.component(.year, from: oldest)
        let last = calendar.component(.year, from: newest)
        return Array((first...last).reversed())
    }

    // MARK: - Helpers

    private func basePredicate() -> NSPredicate? {
        var predicates: [NSPredicate] = []

        if let range = dateRange() {
            predicates.append(NSPredicate(
                format: "creationDate >= %@ AND creationDate < %@",
                range.start as NSDate,
                range.end as NSDate
            ))
        }

        if skipFavorites {
            predicates.append(NSPredicate(format: "isFavorite == NO"))
        }

        return predicates.isEmpty ? nil : NSCompoundPredicate(andPredicateWithSubpredicates: predicates)
    }

    /// The exact window searched: start is included, end is not.
    func dateRange() -> (start: Date, end: Date)? {
        let calendar = Calendar.current

        switch date {
        case .anyTime:
            return nil
        case .year(let year):
            guard let start = calendar.date(from: DateComponents(year: year, month: 1, day: 1)),
                  let end = calendar.date(from: DateComponents(year: year + 1, month: 1, day: 1)) else { return nil }
            return (start, end)
        case .custom(let start, let end):
            let from = calendar.startOfDay(for: min(start, end))
            let to = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: max(start, end))) ?? max(start, end)
            return (from, to)
        }
    }

    private func combine(_ a: NSPredicate?, _ b: NSPredicate) -> NSPredicate {
        guard let a else { return b }
        return NSCompoundPredicate(andPredicateWithSubpredicates: [a, b])
    }

    private func options(_ predicate: NSPredicate?) -> PHFetchOptions {
        let options = PHFetchOptions()
        options.predicate = predicate
        return options
    }

    private static func assets(in result: PHFetchResult<PHAsset>) -> [PHAsset] {
        result.objects(at: IndexSet(integersIn: 0..<result.count))
    }
}

// MARK: - Photo Type

nonisolated enum PhotoType: String, CaseIterable, Identifiable {
    case screenshots
    case selfies
    case livePhotos
    case portrait
    case panoramas
    case bursts

    var id: String { rawValue }

    var title: String {
        switch self {
        case .screenshots: "Screenshots"
        case .selfies: "Selfies"
        case .livePhotos: "Live Photos"
        case .portrait: "Portrait"
        case .panoramas: "Panoramas"
        case .bursts: "Bursts"
        }
    }

    var systemImage: String {
        switch self {
        case .screenshots: "camera.viewfinder"
        case .selfies: "person.crop.square"
        case .livePhotos: "livephoto"
        case .portrait: "cube"
        case .panoramas: "pano"
        case .bursts: "square.stack.3d.down.right"
        }
    }

    /// The tag Apple puts on the photo, when there is one.
    var subtype: PHAssetMediaSubtype? {
        switch self {
        case .screenshots: .photoScreenshot
        case .livePhotos: .photoLive
        case .portrait: .photoDepthEffect
        case .panoramas: .photoPanorama
        case .selfies, .bursts: nil
        }
    }
}
