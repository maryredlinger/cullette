import Testing
import Foundation
import Photos
@testable import Cull

/// The Cullette Pro filters: which dates and types get searched, and how the
/// filter is described to the user.
struct PhotoFilterTests {

    private let calendar = Calendar.current

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    // MARK: - Active / summary

    @Test func noFilterIsInactive() {
        #expect(PhotoFilter.none.isActive == false)
        #expect(PhotoFilter.none.summary == "All photos")
        #expect(PhotoFilter.none.dateRange() == nil)
    }

    @Test func anyChangeMakesFilterActive() {
        var byYear = PhotoFilter()
        byYear.date = .year(2020)
        #expect(byYear.isActive)

        var byType = PhotoFilter()
        byType.types = [.selfies]
        #expect(byType.isActive)

        var noFavorites = PhotoFilter()
        noFavorites.skipFavorites = true
        #expect(noFavorites.isActive)
    }

    @Test func summaryCombinesSectionsInOrder() {
        var filter = PhotoFilter()
        filter.date = .year(2020)
        // Picked out of order; summary follows the order shown in Filters.
        filter.types = [.selfies, .screenshots]
        filter.skipFavorites = true

        #expect(filter.summary == "2020 · Screenshots, Selfies · No favorites")
    }

    @Test func summaryWithOnlyTypes() {
        var filter = PhotoFilter()
        filter.types = [.bursts, .livePhotos]
        #expect(filter.summary == "Live Photos, Bursts")
    }

    // MARK: - Dates

    @Test func yearCoversTheWholeYear() throws {
        var filter = PhotoFilter()
        filter.date = .year(2020)

        let range = try #require(filter.dateRange())
        #expect(range.start == date(2020, 1, 1))
        #expect(range.end == date(2021, 1, 1))
    }

    @Test func customRangeIncludesTheWholeLastDay() throws {
        var filter = PhotoFilter()
        // Times of day shouldn't matter: whole days are included.
        filter.date = .custom(start: date(2023, 6, 1, hour: 15), end: date(2023, 6, 30, hour: 9))

        let range = try #require(filter.dateRange())
        #expect(range.start == date(2023, 6, 1))
        #expect(range.end == date(2023, 7, 1))

        // A photo taken late on the last day is inside the window.
        let lateOnLastDay = date(2023, 6, 30, hour: 23)
        #expect(lateOnLastDay >= range.start && lateOnLastDay < range.end)
    }

    @Test func customRangeWorksWhenDatesAreBackwards() throws {
        var filter = PhotoFilter()
        filter.date = .custom(start: date(2023, 6, 30), end: date(2023, 6, 1))

        let range = try #require(filter.dateRange())
        #expect(range.start == date(2023, 6, 1))
        #expect(range.end == date(2023, 7, 1))
    }

    @Test func singleDayRange() throws {
        var filter = PhotoFilter()
        filter.date = .custom(start: date(2024, 2, 29), end: date(2024, 2, 29))

        let range = try #require(filter.dateRange())
        #expect(range.start == date(2024, 2, 29))
        #expect(range.end == date(2024, 3, 1))
    }

    // MARK: - Types

    @Test func typesMapToApplesPhotoTags() {
        #expect(PhotoType.screenshots.subtype == .photoScreenshot)
        #expect(PhotoType.livePhotos.subtype == .photoLive)
        #expect(PhotoType.portrait.subtype == .photoDepthEffect)
        #expect(PhotoType.panoramas.subtype == .photoPanorama)
        // These are found another way (an album / burst ID), not a tag.
        #expect(PhotoType.selfies.subtype == nil)
        #expect(PhotoType.bursts.subtype == nil)
    }

    @Test func everyTypeHasATitleAndIcon() {
        for type in PhotoType.allCases {
            #expect(!type.title.isEmpty)
            #expect(!type.systemImage.isEmpty)
        }
    }
}
