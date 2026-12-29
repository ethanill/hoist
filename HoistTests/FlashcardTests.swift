import XCTest
@testable import Hoist

final class FlashcardTests: XCTestCase {
    func testThreeRightInARowIsKnownAndAMissStartsAgain() {
        let p = Progress(store: UserDefaults(suiteName: "test-\(UUID())")!)
        p.answer("fr", knew: true); p.answer("fr", knew: true)
        XCTAssertEqual([p.learningCount, p.knownCount], [1, 0])
        p.answer("fr", knew: true)
        XCTAssertEqual([p.learningCount, p.knownCount], [0, 1])
        p.answer("fr", knew: false)
        XCTAssertEqual([p.learningCount, p.knownCount], [0, 0])
    }
}
