import Testing
@testable import Cull

/// The silly line on the "photos deleted" celebration card.
struct CelebrationTests {

    private func celebration(photos: Int, bytes: Int64) -> Celebration {
        Celebration(photoCount: photos, bytes: bytes, sessionBytes: bytes)
    }

    @Test func overAGigabyteGetsAHugeLine() {
        let line = celebration(photos: 5, bytes: 1_500_000_000).quip
        #expect(Celebration.huge.contains(line))
    }

    @Test func gigabyteWinsOverPhotoCount() {
        let line = celebration(photos: 300, bytes: 2_000_000_000).quip
        #expect(Celebration.huge.contains(line))
    }

    @Test func aHundredPhotosGetsAManyLine() {
        let line = celebration(photos: 100, bytes: 300_000_000).quip
        #expect(Celebration.many.contains(line))
    }

    @Test func onePhotoGetsASingleLine() {
        let line = celebration(photos: 1, bytes: 3_000_000).quip
        #expect(Celebration.single.contains(line))
    }

    @Test func aFewPhotosGetARegularLine() {
        let line = celebration(photos: 12, bytes: 40_000_000).quip
        #expect(Celebration.regular.contains(line))
    }

    @Test func everyListHasLines() {
        for lines in [Celebration.huge, Celebration.many, Celebration.single, Celebration.regular] {
            #expect(!lines.isEmpty)
            #expect(lines.allSatisfy { !$0.isEmpty })
        }
    }

    @Test func eachCelebrationIsUnique() {
        // A new delete always shows a fresh card, even with the same numbers.
        #expect(celebration(photos: 3, bytes: 9).id != celebration(photos: 3, bytes: 9).id)
    }
}
