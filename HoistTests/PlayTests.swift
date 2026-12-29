import XCTest
@testable import Hoist

/// What Flaggle, Orienteering and The Gauntlet share: the clock and the end of a round.
@MainActor
final class PlayTests: XCTestCase {
    private func fresh() -> Hoist.Progress { Progress(store: UserDefaults(suiteName: "test-\(UUID())")!) }

    private func round(wrong: Int = 0) -> FlaggleRound {
        var r = FlaggleRound(Region.all[0]), flags = r.flags
        for i in 0..<wrong { r.place(flags[1 + i % 9], on: flags[0]) }
        while !r.isLost, let f = flags.popLast() { r.place(f, on: f) }
        return r
    }

    /// Waits for something that happens a moment later.
    private func wait(for what: String, _ done: () -> Bool) async throws {
        for _ in 0..<60 where !done() { try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertTrue(done(), what)
    }

    func testARoundThatIsWonIsRecordedOnceAndThenShown() async throws {
        let play = Play(nil), progress = fresh()
        var saved: [Score] = []
        play.win(round(wrong: 2), last: "fr", pause: .milliseconds(10), progress) {
            saved.append($0); return progress.record($0, .easy)
        }
        XCTAssertEqual(saved.map(\.mistakes), [2], "it is saved at once, whatever becomes of the page")
        XCTAssertNil(play.ending, "and shown after a pause")
        try await wait(for: "the results") { play.ending != nil }
        XCTAssertEqual(play.ending?.score, saved[0])
        XCTAssertEqual([play.ending?.isBest, play.ending?.opens], [true, false])
        XCTAssertEqual(play.ending?.stamps, ["easy", "minute"], "as quick as this, it is under a minute too")
        XCTAssertTrue(progress.news.isEmpty, "the results have told of the stamps")
        play.again {}
        XCTAssertNil(play.ending)
        XCTAssertGreaterThan(play.since, .now.addingTimeInterval(-1))
    }

    func testTheRoundThatOpensTheGauntletSaysSo() async throws {
        let progress = fresh(), play = Play(nil)
        for r in Region.all.prefix(Gauntlet.maps) { progress.record(Score(seconds: 60, mistakes: 1), r) }
        XCTAssertNotNil(progress.gauntletLocked)
        play.win(round(), last: "fr", pause: .zero, progress) { progress.record($0, .hard) }
        try await wait(for: "the results") { play.ending != nil }
        XCTAssertEqual(play.ending?.opens, true)
    }

    func testARoundThatIsLostHasNoScore() async throws {
        let play = Play(nil), lost = round(wrong: 5)
        XCTAssertTrue(lost.isLost)
        play.lose(lost)
        XCTAssertNil(play.ending)
        try await wait(for: "the results") { play.ending != nil }
        XCTAssertNil(play.ending?.score)
        XCTAssertEqual(play.ending?.stamps, [])
    }

    func testARoundOfTheGauntletHandsOverItsClockAndIsNotSaved() async throws {
        var ended: [(Gauntlet.Ended, Double)] = []
        let relay = Relay(seconds: 372, left: 6, of: 10, leave: {}, done: { ended.append(($0, $1)) })
        for won in [true, false] {
            let play = Play(relay), r = round(wrong: won ? 1 : 5)
            XCTAssertEqual(play.before, 372)
            if won {
                play.win(r, last: "fr", pause: .zero, fresh()) { _ in
                    XCTFail("it is not a score of its own"); return false
                }
            } else {
                play.lose(r)
            }
            try await wait(for: "the next round") { ended.count == (won ? 1 : 2) }
            XCTAssertNil(play.ending)
        }
        XCTAssertEqual(ended.map(\.0.mistakes), [1, 5])
        XCTAssertEqual(ended.map(\.0.got), [10, 0])
        for (_, seconds) in ended { XCTAssertEqual(seconds, 372, accuracy: 3, "the clock runs on from the round before") }
    }

    func testNumbersAreSaidProperly() {
        XCTAssertEqual([0, 1, 4].map(Count.chances), ["No chances left", "1 chance left", "4 chances left"])
        XCTAssertEqual([0, 1, 4].map(Count.mistakes), ["no mistakes", "1 mistake", "4 mistakes"])
        XCTAssertEqual([0, 9.9, 83.4, 600].map(\.clock), ["0:00", "0:09", "1:23", "10:00"])
    }
}
