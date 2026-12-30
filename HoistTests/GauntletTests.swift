import XCTest
@testable import Hoist

final class GauntletTests: XCTestCase {
    private func store(_ saved: String? = nil) -> UserDefaults {
        let store = UserDefaults(suiteName: "test-\(UUID())")!
        if let saved { store.set(Data(saved.utf8), forKey: "progress") }
        return store
    }

    func testTheGauntletOpensAfterHardAndHalfTheMaps() {
        XCTAssertEqual([Gauntlet.maps, Gauntlet.chances, Gauntlet.flags, PairRound.few], [12, 10, 45, 10])
        XCTAssertEqual(Gauntlet.Leg.allCases.map(\.time), [300, 120, 90])
        let p = Progress(store: store()), quick = Score(seconds: 60, mistakes: 0)
        XCTAssertEqual(p.gauntletLocked, "Locked. Finish Flaggle on Hard and 12 Orienteering maps.")
        for r in Region.all.prefix(11) { p.record(quick, r) }
        p.record(quick, Region.all[0])
        XCTAssertEqual(p.gauntletLocked, "Locked. Finish Flaggle on Hard and 1 more Orienteering map.", "the same map again is no further")
        p.record(quick, .medium)
        p.record(quick, .hard)
        XCTAssertEqual(p.gauntletLocked, "Locked. Finish 1 more Orienteering map to open it.")
        XCTAssertEqual(p.gauntletBadge, "padlock")
        p.record(quick, Region.all[11])
        XCTAssertNil(p.gauntletLocked)
        XCTAssertNil(p.gauntletBadge, "the padlock comes off")
        p.record(gauntlet: Score(seconds: 900, mistakes: 3))
        XCTAssertEqual(p.gauntletBadge, "cleared")
        XCTAssertEqual(Gauntlet.locked(hard: false, maps: 23), "Locked. Finish Flaggle on Hard to open it.")
    }

    func testOneLotOfChancesForAllThreeRounds() {
        func ended(_ got: Int, _ mistakes: Int, late: Bool = false) -> Gauntlet.Ended {
            .init(sheet: [], got: got, mistakes: mistakes, isLate: late)
        }
        var run = Gauntlet(on: Region.all[0])
        XCTAssertEqual([run.next, run.last], [.flaggle, nil])
        run.end(ended(25, 4), at: 300)
        XCTAssertEqual([run.next, run.last], [.map, .flaggle])
        XCTAssertEqual(run.left, 6)
        run.end(ended(10, 5), at: 80)
        XCTAssertEqual([run.next, run.last], [.pairs, .map])
        XCTAssertNil(run.score, "not over yet")
        var lost = run
        var late = run
        late.end(ended(7, 0, late: true), at: 90)
        XCTAssertEqual([late.isLate, late.isLost, late.left == 1], [true, true, true], "time runs out even with a chance left")
        XCTAssertNil(late.next)
        XCTAssertNil(late.score)
        lost.end(ended(3, 1), at: 20)
        XCTAssertTrue(lost.isLost)
        XCTAssertNil(lost.next)
        XCTAssertNil(lost.score, "the tenth mistake ends it, even on the last pair")
        XCTAssertEqual([lost.got, lost.left], [38, 0])
        run.end(ended(10, 0), at: 40)
        XCTAssertEqual(run.score?.total, 510)
        XCTAssertNil(run.next)
        // The rounds themselves are dealt with what is left.
        XCTAssertEqual(
            [
                FlaggleRound(.hard, from: Atlas.shared.countries, limit: 3).limit, FlaggleRound(Region.all[0], limit: 9).limit,
                FlaggleRound(Region.all[0]).limit
            ], [3, 9, 5])
    }

    func testARoundThatRunsOutOfTimeIsLost() {
        var round = FlaggleRound(Region.all[0]), pairs = PairRound(limit: 9, closest: true)
        round.place(round.flags[0], on: round.flags[0])
        XCTAssertFalse(round.isLost || pairs.isLost)
        round.runOut()
        pairs.runOut()
        XCTAssertTrue(round.isLost && pairs.isLost)
        XCTAssertFalse(round.place(round.flags[1], on: round.flags[1]), "it is over")
        pairs.pick(pairs.questions[0].asked)
        XCTAssertEqual([round.matched.count, round.mistakes, pairs.got, round.sheet.count { $0.mark == .missed }], [1, 0, 0, 9])
        XCTAssertTrue(Gauntlet.Ended(round).isLate && Gauntlet.Ended(pairs).isLate)
    }

    func testAFullRoundOfFalseFlagHasEveryPairOnce() {
        let all = Set(LookAlike.all.map { Set([$0.a, $0.b]) })
        XCTAssertEqual([all.count, PairRound.limit], [40, 10])
        var orders: Set<[String]> = []
        for _ in 0..<100 {
            var r = PairRound()
            XCTAssertEqual([r.size, r.limit], [40, 10])
            XCTAssertEqual(Set(r.questions.map { Set($0.flags) }), all)
            XCTAssertEqual(Set(r.questions.map(\.asked)).count, 40, "nobody's flag is asked for twice")
            orders.insert(r.questions.map { $0.flags.sorted().joined() })
            for (i, q) in r.questions.enumerated() {
                let wrong = i == 3 || i == 20
                r.pick(wrong ? q.flags.first { $0 != q.asked }! : q.asked)
                XCTAssertEqual(r.streak, i < 3 ? i + 1 : i < 20 ? i - 3 : i - 20)
                XCTAssertEqual(r.isOver, i == 39)
            }
            XCTAssertEqual([r.got, r.mistakes], [38, 2])
            XCTAssertFalse(r.isLost)
        }
        XCTAssertGreaterThan(orders.count, 95, "in any order")
    }

    func testTenOfTheClosestPairs() {
        XCTAssertEqual(LookAlike.close.count, 24)
        for _ in 0..<200 {
            var r = PairRound(limit: 2, closest: true)
            XCTAssertEqual([r.questions.count, Set(r.questions.map(\.asked)).count], [10, 10], "nobody's flag is asked for twice")
            for q in r.questions {
                XCTAssertTrue(q.flags.contains(q.asked) && Set(q.flags).count == 2)
                XCTAssertTrue(LookAlike.close.contains { Set([$0.a, $0.b]) == Set(q.flags) })
            }
            let wrong = r.questions[1].flags.first { $0 != r.questions[1].asked }!
            r.pick(r.questions[0].asked)
            r.pick("nowhere")
            r.pick(wrong)
            XCTAssertEqual([r.got, r.mistakes, r.picked.count], [1, 1, 2])
            XCTAssertEqual(
                r.sheet.prefix(3),
                [
                    .init(flag: r.questions[0].asked, mark: .right, said: []),
                    .init(flag: r.questions[1].asked, mark: .mixed, said: [wrong]),
                    .init(flag: r.questions[2].asked, mark: .missed, said: [])
                ])
            r.pick(r.questions[2].flags.first { $0 != r.questions[2].asked }!)
            XCTAssertTrue(r.isLost && !r.isOver)
            r.pick(r.questions[3].asked)
            XCTAssertEqual(r.picked.count, 3, "it is over")
        }
    }

    /// A flag may come up in more than one round. It is listed once, with the worst it did, but every mistake is shown.
    func testResultsOfSeveralRoundsAreGroupedTogether() {
        func m(_ flag: String, _ mark: FlaggleRound.Mark, _ said: [String] = []) -> FlaggleRound.Marked {
            .init(flag: flag, mark: mark, said: said)
        }
        let sheets = [
            RoundResult.Sheet(marks: [m("ki", .right), m("lc", .mixed, ["vc"]), m("to", .right), m("ws", .right)], tried: "You said"),
            .init(marks: [m("ki", .mixed, ["to"]), m("lc", .mixed, ["gd"]), m("ws", .right)], tried: "You tried"),
            .init(marks: [m("to", .missed), m("ki", .missed)], tried: "You picked")
        ]
        XCTAssertEqual(RoundResult.sorted(sheets, .mixed).map { "\($0.sheet)\($0.marked.flag)" }, ["0lc", "1ki", "1lc"])
        XCTAssertEqual(RoundResult.sorted(sheets, .missed).map(\.marked.flag), ["to"])
        XCTAssertEqual(RoundResult.sorted(sheets, .right).map(\.marked.flag), ["ws"])
    }
}
