import XCTest
@testable import PitchWingmanCore

@MainActor
final class DeckStoreTests: XCTestCase {
    private func store() -> DeckStore {
        let slides = (0..<5).map { Slide(title: "S\($0)") }
        return DeckStore(deck: Deck(title: "t", slides: slides))
    }

    func testPatchAheadApplies() {
        let s = store()                       // currentIndex = 0
        let r = s.apply(SlidePatch(targetIndex: 2, op: .addBullet("x"), receipt: "r"))
        XCTAssertEqual(r, .applied)
        XCTAssertEqual(s.slides[2].bullets, ["x"])
        XCTAssertTrue(s.slides[2].wasPatched)
    }

    func testPatchCurrentSlideRejected() {
        let s = store()
        XCTAssertEqual(s.apply(SlidePatch(targetIndex: 0, op: .addBullet("x"), receipt: "r")), .rejectedNotAhead)
        XCTAssertTrue(s.slides[0].bullets.isEmpty)
    }

    func testPatchPastSlideRejected() {
        let s = store(); s.next(); s.next()   // currentIndex = 2
        XCTAssertEqual(s.apply(SlidePatch(targetIndex: 1, op: .addBullet("x"), receipt: "r")), .rejectedNotAhead)
    }

    func testInsertBackupNeverShiftsLiveSlide() {
        let s = store(); s.next()             // currentIndex = 1, live slide = "S1"
        let liveTitle = s.current.title
        XCTAssertEqual(s.apply(SlidePatch(targetIndex: 3, op: .insertBackupSlide(Slide(title: "B")), receipt: "r")), .applied)
        XCTAssertEqual(s.current.title, liveTitle)   // unchanged
        XCTAssertTrue(s.slides[3].isBackup)
    }

    func testBundledDeckDecodes() {
        let deck = Deck.bundled()          // traps if deck.json fails to decode
        XCTAssertFalse(deck.slides.isEmpty)
        XCTAssertTrue(deck.slides.contains { !$0.stats.isEmpty })   // exercises Stat decoding
    }

    func testBulletOverflowRejected() {
        let s = store()
        for _ in 0..<6 { _ = s.apply(SlidePatch(targetIndex: 4, op: .addBullet("b"), receipt: "r")) }
        XCTAssertEqual(s.apply(SlidePatch(targetIndex: 4, op: .addBullet("b"), receipt: "r")), .rejectedTooFull)
    }
}
