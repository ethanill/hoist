import SwiftUI
import XCTest
@testable import Hoist

final class StampTests: XCTestCase {
    private func store(_ saved: String? = nil) -> UserDefaults {
        let store = UserDefaults(suiteName: "test-\(UUID())")!
        if let saved { store.set(Data(saved.utf8), forKey: "progress") }
        return store
    }

    func testProgressFromBeforeThePassportIsKeptAndCounts() {
        let old = store(#"{"painted":["fr","ke"],"boxes":{"de":3},"best":{"1":{"seconds":36,"mistakes":3}},"designs":[]}"#)
        let p = Progress(store: old)
        XCTAssertEqual(p.painted, ["fr", "ke"])
        XCTAssertEqual(p.best(.easy)?.total, 66)
        XCTAssertEqual(p.knownCount, 1)
        XCTAssertEqual(p.stamps, ["easy": "", "first": ""], "no day is made up for them")
        XCTAssertEqual(Set(p.freshStamps), ["easy", "first"])
        XCTAssertEqual(p.news, [])
        XCTAssertEqual(Progress(store: old).stamps, p.stamps)
    }

    func testDamagedProgressCostsOnlyWhatWasDamaged() {
        for bad in ["", "5", "[]", "null", "{", #"{"painted":3}"#] {
            let p = Progress(store: store(bad))
            XCTAssertTrue(p.painted.isEmpty && p.stamps.isEmpty && p.designs.isEmpty && p.best(.easy) == nil, bad)
        }
        let kept = store(
            #"{"painted":["fr"],"boxes":5,"best":{"1":{"seconds":36,"mistakes":0}},"designs":[{}],"stamps":{"easy":"2026-12-28"},"#
                + #""routes":{"baltic":{"seconds":34,"mistakes":0}},"cleanRoutes":null,"gauntlet":"won","later":{"a":1}}"#)
        let p = Progress(store: kept)
        XCTAssertEqual(p.painted, ["fr"])
        XCTAssertEqual(
            [p.best(.easy), p.best(Region.all.first { $0.id == "baltic" }!)],
            [Score(seconds: 36, mistakes: 0), Score(seconds: 34, mistakes: 0)])
        XCTAssertEqual(p.stamps["easy"], "2026-12-28")
        XCTAssertEqual(p.knownCount, 0)
        XCTAssertTrue(p.designs.isEmpty)
        XCTAssertNil(p.gauntlet)
        p.markPainted("jp")
        XCTAssertEqual(Progress(store: kept).painted, ["fr", "jp"], "and it is sound once it is saved again")
    }

    func testARoundIsStampedOnceAndABetterTimeIsStampedAgain() {
        let kept = store(), p = Progress(store: kept)
        XCTAssertTrue(p.stamps.isEmpty)
        p.record(Score(seconds: 80, mistakes: 4), .easy)
        XCTAssertEqual(p.news, ["easy", "close"])
        XCTAssertNotNil(Stamp.day(p.stamps["easy"]!), "the day can be read back")
        p.sawPassport()
        XCTAssertEqual([p.news, p.freshStamps], [[], []])
        p.record(Score(seconds: 200, mistakes: 0), .easy)
        XCTAssertEqual([p.news, p.freshStamps], [["clean"], ["clean"]], "a round counts even when it is not the best")
        p.sawNews()
        p.record(Score(seconds: 59, mistakes: 1), .easy)
        XCTAssertEqual([p.news, p.freshStamps], [["easy"], ["clean", "easy"]], "a better time shows the stamp again")
        p.sawNews()
        p.record(Score(seconds: 59, mistakes: 1), .easy)
        XCTAssertEqual(p.news, [], "as fast is not faster")
        p.record(Score(seconds: 59, mistakes: 0), .easy)
        XCTAssertEqual(p.news, ["easy", "minute"])
        XCTAssertEqual(Set(Progress(store: kept).stamps.keys), ["easy", "close", "clean", "minute"])
    }

    func testAFlawlessRoundIsRememberedForItsLevel() {
        let kept = store(), p = Progress(store: kept)
        p.record(Score(seconds: 40, mistakes: 1), .easy)
        XCTAssertEqual(Difficulty.allCases.map(p.flawless), [false, false, false])
        p.record(Score(seconds: 300, mistakes: 0), .easy)
        XCTAssertEqual(p.best(.easy)?.mistakes, 1, "it was not the best time")
        XCTAssertEqual(Difficulty.allCases.map(p.flawless), [true, false, false], "and counts all the same")
        XCTAssertTrue(Progress(store: kept).flawless(.easy), "even next time")
        // One saved before this was kept is known by its best time, and stays after a faster round with a mistake.
        let
            older = store(
                #"{"painted":[],"boxes":{},"best":{"2":{"seconds":90,"mistakes":0},"3":{"seconds":300,"mistakes":2}},"designs":[],"stamps":{},"fresh":[]}"#
            ), q = Progress(store: older)
        XCTAssertEqual(Difficulty.allCases.map(q.flawless), [false, true, false])
        q.record(Score(seconds: 30, mistakes: 1), .medium)
        XCTAssertEqual(q.best(.medium)?.mistakes, 1)
        XCTAssertEqual(Difficulty.allCases.map(q.flawless), [false, true, false])
    }

    func testTheTopPrizeIsForFinishingTheGauntlet() {
        let p = Progress(store: store())
        p.record(Score(seconds: 3000, mistakes: 9), .hard)
        XCTAssertEqual(p.news, ["hard", "close"], "it used to be for this")
        p.sawNews()
        XCTAssertTrue(p.record(gauntlet: Score(seconds: 4000, mistakes: 9)))
        XCTAssertEqual(p.news, ["prize"], "slow and full of mistakes still counts")
        XCTAssertEqual([Stamp.heading(p.news), Stamp.soFar("prize", p.done)], ["Top prize", "Your best time gets stamped here."])
        XCTAssertEqual(p.best(Stamp.find("prize")!)?.total, 4090)
        // It shows the best time, so a better one is stamped again, and a worse one changes nothing.
        p.sawNews()
        XCTAssertFalse(p.record(gauntlet: Score(seconds: 4080, mistakes: 1)), "as fast is not faster")
        XCTAssertEqual(p.news, [])
        XCTAssertTrue(p.record(gauntlet: Score(seconds: 900, mistakes: 0)))
        XCTAssertEqual([p.news, [p.best(Stamp.find("prize")!)!.total.clock]], [["prize"], ["15:00"]])
        XCTAssertEqual(p.best(.hard)?.seconds, 3000, "none of it counts for the games it is made of")
    }

    func testTheTopPrizeIsTakenBackFromThoseWhoWonItOnHard() {
        let kept = store(
            #"{"painted":[],"boxes":{},"best":{"3":{"seconds":300,"mistakes":2}},"designs":[],"stamps":{"hard":"2026-12-20","prize":"2026-12-20"},"fresh":["hard","prize"]}"#
        )
        for _ in 0..<2 {
            let p = Progress(store: kept)
            XCTAssertEqual(p.stamps, ["hard": "2026-12-20"], "all but that one stays")
            XCTAssertEqual([p.freshStamps, p.news], [["hard"], []])
            XCTAssertEqual(p.best(.hard)?.total, 320)
        }
        let p = Progress(store: kept)
        p.record(gauntlet: Score(seconds: 900, mistakes: 3))
        XCTAssertNotNil(Progress(store: kept).stamps["prize"], "won in The Gauntlet, it is there for good")
    }

    func testStampsForLearningAndMaking() {
        let p = Progress(store: store()),
            one = Set(Atlas.shared.countries.map(\.continent)).map { k in Atlas.shared.countries.first { $0.continent == k }!.code }
        XCTAssertEqual(one.count, 6)
        for c in one { p.markPainted(c) }
        XCTAssertEqual(p.news, ["first", "continents"])
        for c in Atlas.shared.countries.prefix(60) where !p.painted.contains(c.code) && p.painted.count < 49 { p.markPainted(c.code) }
        XCTAssertNil(p.stamps["fifty"])
        p.markPainted(Atlas.shared.countries.first { !p.painted.contains($0.code) }!.code)
        XCTAssertNotNil(p.stamps["fifty"])
        for (i, c) in Atlas.shared.countries.prefix(25).enumerated() {
            XCTAssertNil(p.stamps["cards"], "\(i) known")
            for _ in 0..<3 { p.answer(c.code, knew: true) }
        }
        XCTAssertNotNil(p.stamps["cards"])
        p.answer("af", knew: false)
        XCTAssertNotNil(p.stamps["cards"], "a stamp is never taken back")
        p.save(Recipe(layout: "fr", colours: "ie", emblem: nil, turn: 0))
        XCTAssertNotNil(p.stamps["maker"])
    }

    func testABestTimeInFalseFlagIsStampedAgain() {
        let p = Progress(store: store())
        XCTAssertTrue(p.record(pairs: Score(seconds: 200, mistakes: 0)))
        XCTAssertEqual(p.news, ["spotter", "fool"])
        p.sawNews()
        XCTAssertFalse(p.record(pairs: Score(seconds: 200, mistakes: 1)))
        XCTAssertEqual(p.news, [])
        XCTAssertFalse(p.record(pairs: Score(seconds: 300, mistakes: 9)))
        XCTAssertEqual(p.news, ["dove"], "a game counts even when it is not the best")
        p.sawNews()
        XCTAssertTrue(p.record(pairs: Score(seconds: 169, mistakes: 1)))
        XCTAssertEqual(p.news, ["spotter", "eagle"], "stamped again with the better time")
        XCTAssertEqual(p.best(Stamp.find("spotter")!)?.total, 179)
        XCTAssertTrue(p.flawlessPairs, "whether or not that was the best time")
    }

    /// Those who played before there were stamps for it have what their best score shows.
    func testNewStampsForFalseFlagCountWhatWasDoneBefore() {
        let p = Progress(
            store: store(#"{"pairs":{"seconds":80,"mistakes":9},"cleanPairs":true,"stamps":{"spotter":"2026-12-30"},"fresh":[]}"#))
        XCTAssertEqual([p.freshStamps, p.news], [["fool", "eagle", "dove"], []])
        XCTAssertEqual(p.stamps["spotter"], "2026-12-30")
    }

    func testStampsForWhatHappensOnTheWayThroughFalseFlag() {
        /// Plays a round and says at which answer each stamp came.
        func play(_ p: Hoist.Progress, _ wrong: (PairRound.Question) -> Bool) -> (came: [String: Int], round: PairRound) {
            var round = PairRound(), came: [String: Int] = [:]
            for (i, q) in round.questions.enumerated() where !round.isLost {
                round.pick(wrong(q) ? q.flags.first { $0 != q.asked }! : q.asked)
                p.spotted(round)
                for id in p.news where came[id] == nil { came[id] = i }
            }
            p.sawNews()
            return (came, round)
        }
        let chad = { (q: PairRound.Question) in Set(q.flags) == ["td", "ro"] }
        let p = Progress(store: store()), first = play(p, chad)
        XCTAssertNil(first.came["chad"], "not for mixing them up")
        XCTAssertNotNil(first.came["pairs"])
        let second = play(p) { _ in false }
        XCTAssertEqual(second.came, ["chad": second.round.questions.firstIndex(where: chad)!])
        XCTAssertEqual(
            play(Progress(store: store())) { _ in true }.came, ["plank": PairRound.limit - 1], "with the last chance, and no sooner")
    }

    /// The games were renamed. The stamps must say what the games are called now, and old addresses and launch arguments must still find
    /// them.
    func testGamesAreCalledTheSameEverywhere() {
        for (id, name) in [
            "cards": "Name That Flag", "pairs": "False Flag", "spotter": "False Flag", "maker": "New Nation", "prize": "The Gauntlet"
        ] {
            XCTAssertTrue(Stamp.find(id)!.task.contains(name), id)
        }
        XCTAssertEqual(
            Stamp.pages,
            [
                "Flaggle", "False Flag", "Orienteering: Europe", "Orienteering: Asia", "Orienteering: Africa",
                "Orienteering: Americas and oceans", "The other games", "The Gauntlet"
            ])
        XCTAssertEqual(Stamp.pages.count % 2, 0, "pages come in pairs")
        XCTAssertEqual(
            Stamp.all.filter { $0.task.contains("False Flag") }.map(\.id), Stamp.all.filter { $0.page == 1 }.map(\.id), "all on its page")
        XCTAssertEqual(
            Set(Stamp.all.filter { Stamp.pages[$0.page].hasPrefix("Orienteering") }.map(\.id)),
            Set(Region.all.map(\.id) + ["straight", "world"]), "a stamp for every map")
        XCTAssertEqual(
            ["flaggle", "orienteering", "learn", "cards", "pairs", "generator", "gauntlet", "passport"].compactMap(Game.init).count, 8)
        XCTAssertEqual(["learn", "cards", "pairs"].compactMap(Game.init).map(\.fillsScreen), [false, true, true])
        let games = ["flaggle", "orienteering", "learn", "cards", "pairs", "generator", "gauntlet", "padlock", "cleared"].map {
            "games/\($0)"
        }
        for p in games + (Difficulty.allCases.map(\.stamp) + ["flawless"]).map({ "levels/\($0)" }) {
            XCTAssertGreaterThan(UIImage.bundled(p).size.width, 100, "no picture for \(p)")
        }
        for n in Beast.names { XCTAssertGreaterThan(Beast.part(n).size.width, 20, "no \(n) for the beast") }
    }

    /// At rest two pages lie flat and the rest are out of sight. Halfway over, a page stands on its edge.
    func testThePagesOfThePassportTurnAboutTheFold() {
        for one in [true, false] {
            for p in stride(from: 0, to: Stamp.pages.count, by: one ? 1 : 2) {
                XCTAssertEqual(
                    Stamp.pages.indices.map { Fold.angle(of: $0, at: Double(p), one: one) },
                    Stamp.pages.indices.map { $0 / 2 == p / 2 ? 0 : nil }, "\(p)")
            }
        }
        XCTAssertEqual((0..<4).map { Fold.angle(of: $0, at: 0.5, one: false) }, [0, -45, nil, 0])
        XCTAssertEqual((0..<4).map { Fold.angle(of: $0, at: 1.5, one: false) }, [0, nil, 45, 0])
        XCTAssertEqual((0..<4).map { Fold.angle(of: $0, at: 0.5, one: true) }, [0, 0, nil, nil], "a phone goes across first")
        XCTAssertEqual((0..<4).map { Fold.angle(of: $0, at: 1.25, one: true) }, [0, -45, nil, 0])
        XCTAssertEqual([0, 0.5, 1, 1.5, 2, 5].map(Fold.across), [0, 0.5, 1, 0.5, 0, 1])
    }

    func testEveryStampCanBeDrawn() {
        XCTAssertEqual(Set(Stamp.all.map(\.id)).count, 44)
        XCTAssertEqual(Stamp.pages.indices.map { p in Stamp.all.count { $0.page == p } }, [6, 7, 6, 6, 6, 7, 5, 1])
        XCTAssertEqual(Stamp.all.first?.id, Stamp.prize)
        XCTAssertEqual(Stamp.all.dropFirst().map(\.page), Stamp.all.dropFirst().map(\.page).sorted(), "and the rest page by page")
        XCTAssertEqual(Stamp.all.filter { $0.ink == .gold }.map(\.id), ["prize"], "only the top prize is gold")
        for d in Difficulty.allCases { XCTAssertNotNil(Stamp.find(d.stamp)) }
        for s in Stamp.all {
            let size = CGSize(width: s.width, height: s.height), ink = CGColor(gray: 0, alpha: 1)
            let empty = Render.image(size: size, width: 200) { s.draw(in: $0, colour: ink, entry: nil) }.pngData()
            let done = Render.image(size: size, width: 200) { s.draw(in: $0, colour: ink, entry: .init(time: "1:23", date: "26 DEC 2026")) }
                .pngData()
            XCTAssertNotNil(done, s.id)
            XCTAssertNotEqual(empty, done, s.id)
        }
    }
}
