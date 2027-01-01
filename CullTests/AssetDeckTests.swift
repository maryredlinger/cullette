import Testing
@testable import Cull

/// The shuffled order of photos in the swipe deck.
struct AssetDeckTests {

    @Test func everyPhotoAppearsExactlyOnce() {
        let order = AssetDeck.shuffledOrder(count: 500)

        #expect(order.count == 500)
        #expect(Set(order) == Set(0..<500))
    }

    @Test func firstPickedIsTheFirstPhotoShown() {
        var picked: Int?
        let order = AssetDeck.shuffledOrder(count: 50) { picked = $0 }

        #expect(picked == order.first)
    }

    @Test func firstPhotoNeverRepeats() {
        for _ in 0..<50 {
            let order = AssetDeck.shuffledOrder(count: 20)
            #expect(order.dropFirst().contains(order[0]) == false)
        }
    }

    @Test func photosWaitingInReviewAreLeftOut() {
        let skipped: Set<Int> = [0, 3, 7, 9]
        for _ in 0..<50 {
            var picked: Int?
            let order = AssetDeck.shuffledOrder(count: 10, skipping: skipped) { picked = $0 }

            #expect(Set(order) == Set(0..<10).subtracting(skipped))
            #expect(order.count == 6)
            #expect(!skipped.contains(picked ?? -1))
        }
    }

    @Test func emptyLibraryGivesEmptyDeck() {
        var called = false
        let order = AssetDeck.shuffledOrder(count: 0) { _ in called = true }

        #expect(order.isEmpty)
        #expect(called == false)
    }

    @Test func everythingSkippedGivesEmptyDeck() {
        let order = AssetDeck.shuffledOrder(count: 3, skipping: [0, 1, 2])
        #expect(order.isEmpty)
    }

    @Test func singlePhoto() {
        #expect(AssetDeck.shuffledOrder(count: 1) == [0])
    }

    @Test func orderIsActuallyShuffled() {
        // 20 photos coming out in library order by chance is ~1 in 2.4
        // quintillion, so this never fails by accident.
        let order = AssetDeck.shuffledOrder(count: 20)
        #expect(order != Array(0..<20))
    }

    @Test func preferredFirstComesFirst() {
        let order = AssetDeck.shuffledOrder(count: 10, preferredFirst: 7)
        #expect(order.first == 7)
        #expect(Set(order) == Set(0..<10))
    }

    @Test func preferredFirstIgnoredWhenSkippedOrOutOfRange() {
        #expect(AssetDeck.shuffledOrder(count: 5, skipping: [2], preferredFirst: 2).first != 2)
        #expect(AssetDeck.shuffledOrder(count: 5, preferredFirst: 9).count == 5)
    }

    @Test func thenPreferredComeNextInOrder() {
        let order = AssetDeck.shuffledOrder(count: 10, preferredFirst: 4, thenPreferred: [8, 2])
        #expect(Array(order.prefix(3)) == [4, 8, 2])
        #expect(Set(order) == Set(0..<10))
    }

    @Test func emptyDeckHasNoPhotos() {
        #expect(AssetDeck.empty.isEmpty)
        #expect(AssetDeck.empty.count == 0)
    }
}
