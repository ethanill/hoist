import SwiftUI
import XCTest
@testable import Hoist

final class FlaggleTests: XCTestCase {
    private let all = Atlas.shared.countries

    func testLevelsGoByPopulation() {
        let ranked = all.sorted { $0.population > $1.population }.map(\.code)
        XCTAssertTrue(all.allSatisfy { $0.population > 0 })
        XCTAssertEqual(ranked.prefix(3), ["in", "cn", "us"])
        XCTAssertEqual(ranked.last, "va")
        XCTAssertEqual(Difficulty.allCases.map(\.count), [10, 25, 25])
        for d in Difficulty.allCases {
            XCTAssertTrue(d.note.contains(" \(d.groups(of: all).joined().count) "), "the page says how many countries \(d.name) picks from")
        }
        var hardest = Set<Int>()
        for seed in 0..<60 {
            var rng = Seeded(UInt64(seed))
            func places(_ d: Difficulty) -> [Int] {
                FlaggleRound(d, from: all, using: &rng).flags.map { ranked.firstIndex(of: $0)! }.sorted()
            }
            XCTAssertLessThan(places(.easy).last!, 99, "easy keeps to the more populous half")
            let hard = places(.hard)
            XCTAssertGreaterThanOrEqual(hard.first!, 147, "hard keeps to the 50 least populous")
            hardest.formUnion(hard)
            let medium = places(.medium)
            XCTAssertLessThan(medium.last!, 148, "medium keeps to the top three quarters")
            for (i, p) in medium.enumerated() { XCTAssertTrue((i * 148 / 25..<(i + 1) * 148 / 25).contains(p), "medium is spread evenly") }
        }
        XCTAssertEqual(hardest, Set(147..<197), "every one of the 50 turns up sooner or later")
    }

    /// Medium is picked from most to least populous, which the board must not give away.
    func testTheBoardIsNotInOrderOfPopulation() {
        for d in Difficulty.allCases {
            let people = FlaggleRound(d, from: all).flags.map { Atlas.shared[$0].population }
            XCTAssertNotEqual(people, people.sorted(by: >))
        }
    }

    func testScoresFromTheOldLevelsAreNotShown() {
        let store = UserDefaults(suiteName: "test-\(UUID())")!
        store.set(
            Data(
                #"{"painted":["fr"],"boxes":{},"best":{"6":{"seconds":9,"mistakes":0},"15":{"seconds":30,"mistakes":0},"50":{"seconds":90,"mistakes":0}},"designs":[]}"#
                    .utf8), forKey: "progress")
        let p = Progress(store: store)
        XCTAssertEqual(p.painted, ["fr"], "everything else is kept")
        for d in Difficulty.allCases { XCTAssertNil(p.best(d)) }
        p.record(Score(seconds: 80, mistakes: 0), .medium)
        XCTAssertNil(p.best(.hard), "medium and hard have the same number of flags, but scores of their own")
    }

    func testRoundsHaveTheRightSizeAndNoTwins() {
        for d in Difficulty.allCases {
            for seed in 0..<60 {
                var rng = Seeded(UInt64(seed))
                let r = FlaggleRound(d, from: all, using: &rng)
                XCTAssertEqual(r.flags.count, d.count)
                XCTAssertEqual(Set(r.flags), Set(r.names))
                XCTAssertNotEqual(r.flags, r.names)
                for t in LookAlike.twins { XCTAssertFalse(t.isSubset(of: r.flags)) }
            }
        }
    }

    func testMatchingAndMistakes() {
        var r = FlaggleRound(.easy, from: all)
        let a = r.flags[0], b = r.flags[1]
        XCTAssertFalse(r.place(a, on: b))
        XCTAssertEqual(r.mixups, [.init(name: a, flag: b)])
        XCTAssertTrue(r.place(a, on: a))
        XCTAssertFalse(r.place(b, on: a), "a matched flag takes no more names")
        XCTAssertEqual(r.mistakes, 1)
        for f in r.flags.dropFirst() { XCTAssertTrue(r.place(f, on: f)) }
        XCTAssertTrue(r.isOver)
    }

    func testTooManyMistakesEndTheRound() {
        for d in Difficulty.allCases {
            var r = FlaggleRound(d, from: all)
            let a = r.flags[0], b = r.flags[1], c = r.flags[2]
            XCTAssertTrue(r.place(c, on: c))
            for _ in 0..<d.limit { XCTAssertFalse(r.isLost); XCTAssertFalse(r.place(a, on: b)) }
            XCTAssertTrue(r.isLost)
            XCTAssertFalse(r.isOver)
            XCTAssertFalse(r.place(a, on: a), "nothing more can be matched")
            XCTAssertEqual(r.matched, [c])
            XCTAssertEqual(r.mistakes, d.limit)
        }
    }

    func testSheetMarksEveryFlagOnceInOrder() {
        var r = FlaggleRound(.easy, from: all)
        let a = r.flags[0], b = r.flags[1], c = r.flags[2], d = r.flags[3]
        _ = r.place(a, on: a)
        for name in [c, d, c, b] { _ = r.place(name, on: b) }
        _ = r.place(d, on: c)
        XCTAssertEqual(r.sheet.map(\.flag), r.flags)
        XCTAssertEqual(r.sheet[0], .init(flag: a, mark: .right, said: []))
        XCTAssertEqual(
            r.sheet[1], .init(flag: b, mark: .mixed, said: [c, d]), "still marked once it is matched, and each wrong name shown once")
        XCTAssertEqual(r.sheet[2], .init(flag: c, mark: .mixed, said: [d]))
        XCTAssertTrue(r.sheet.dropFirst(3).allSatisfy { $0.mark == .missed && $0.said.isEmpty })
    }

    func testNamesRunFromAToZAndFlagsDoNot() {
        for d in Difficulty.allCases {
            var r = FlaggleRound(d, from: all)
            let shown = r.names.map { Atlas.shared[$0].spokenName }
            XCTAssertEqual(shown, shown.sorted { $0.compare($1, options: [.diacriticInsensitive, .caseInsensitive]) == .orderedAscending })
            XCTAssertEqual(Set(r.names), Set(r.flags))
            XCTAssertNotEqual(r.names, r.flags)
            let taken = r.names[3], rest = r.names.filter { $0 != taken }
            XCTAssertTrue(r.place(taken, on: taken))
            XCTAssertEqual(r.names, rest)
        }
        let names = FlaggleRound.aToZ(all).map { Atlas.shared[$0].spokenName }
        XCTAssertEqual(names.count, 197)
        XCTAssertLessThan(names.firstIndex(of: "Dominica")!, names.firstIndex(of: "DR Congo")!)
        XCTAssertLessThan(names.firstIndex(of: "Qatar")!, names.firstIndex(of: "Republic of the Congo")!)
    }

    /// Every name is in view, in order and clear of the others, on the smallest phone as on an iPad.
    @MainActor func testEveryNameFitsBesideTheFlags() {
        for (width, height, least) in [(375, 599, 12), (375, 680, 13), (402, 730, 14), (440, 808, 15), (620, 1100, 17), (620, 700, 17)]
            as [(CGFloat, CGFloat, CGFloat)]
        {
            for turn in 0..<60 {
                let names = FlaggleRound(turn.isMultiple(of: 2) ? .medium : .hard, from: all).names.map { Atlas.shared[$0].spokenName }
                let boxes = NameBoxes(names, in: CGSize(width: width, height: height), most: 17)
                XCTAssertEqual(boxes.frames.count, 25)
                XCTAssertGreaterThanOrEqual(boxes.size, least, "\(width) by \(height)")
                XCTAssertGreaterThanOrEqual(boxes.flags, width == 620 ? 268 : width * 0.43 - 1)
                let room = CGRect(x: 0, y: 0, width: width - boxes.flags - 20, height: height - 24)
                for (a, b) in zip(boxes.frames, boxes.frames.dropFirst()) {
                    XCTAssertTrue(b.minX > a.maxX && b.minY == a.minY || b.minY > a.maxY && b.minX == 0)
                }
                XCTAssertTrue(boxes.frames.allSatisfy { room.insetBy(dx: -0.5, dy: -0.5).contains($0) && $0.height >= 24 })
            }
        }
        // The ten of an easy round have a line each, evenly spread from the top to the bottom.
        for (width, height) in [(375, 599), (375, 680), (402, 730), (440, 808), (620, 1100), (620, 700)] as [(CGFloat, CGFloat)] {
            for _ in 0..<40 {
                let boxes = NameBoxes(
                    FlaggleRound(.easy, from: all).names.map { Atlas.shared[$0].spokenName }, in: CGSize(width: width, height: height),
                    most: 17)
                XCTAssertEqual(boxes.size, 17)
                XCTAssertTrue(boxes.frames.allSatisfy { $0.minX == 0 && $0.maxX <= width - boxes.flags - 19.5 && $0.height >= 40 })
                XCTAssertEqual(boxes.frames.last!.maxY, height - 24, accuracy: 0.5)
                let gaps = zip(boxes.frames, boxes.frames.dropFirst()).map { $1.minY - $0.maxY }
                XCTAssertGreaterThanOrEqual(gaps[0], 8)
                XCTAssertEqual(gaps.max()!, gaps.min()!, accuracy: 0.01)
                XCTAssertLessThanOrEqual(boxes.reach, gaps[0] / 2 + 0.01, "one drop must not land on two names")
            }
        }
        // The longest names that one round could ever hold, on the smallest phone.
        for d in [Difficulty.medium, .hard] {
            let each = d == .hard ? 25 : 1
            let worst = d.groups(of: all).flatMap { $0.map { Atlas.shared[$0].spokenName }.sorted { $0.count > $1.count }.prefix(each) }
            let boxes = NameBoxes(worst, in: CGSize(width: 375, height: 599), most: 20)
            XCTAssertEqual(boxes.frames.count, 25)
            XCTAssertLessThanOrEqual(boxes.frames.last!.maxY, 575)
            XCTAssertGreaterThanOrEqual(boxes.size, 11)
        }
    }

    func testBestScoreCountsMistakesAndPersists() {
        let store = UserDefaults(suiteName: "test-\(UUID())")!
        let p = Progress(store: store)
        XCTAssertTrue(p.record(Score(seconds: 60, mistakes: 0), .easy))
        XCTAssertFalse(p.record(Score(seconds: 55, mistakes: 1), .easy))
        p.markPainted("fr")
        let again = Progress(store: store)
        XCTAssertEqual(again.best(.easy)?.total, 60)
        XCTAssertEqual(again.painted, ["fr"])
    }
}
