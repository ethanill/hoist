import Metal
import simd
import SwiftUI
import XCTest
@testable import Hoist

final class ContentTests: XCTestCase {
    private let atlas = Atlas.shared

    func testEveryCountryIsPresentAndComplete() {
        XCTAssertEqual(atlas.countries.count, 197)
        XCTAssertEqual(Set(atlas.countries.map(\.code)).count, 197)
        for c in atlas.countries {
            XCTAssertGreaterThan(c.history.count, 90, c.name)
            XCTAssertFalse(c.parts.isEmpty, c.name)
            XCTAssertNotNil(atlas.kit[c.code], c.name)
            XCTAssertNotNil(Atlas.url("thumbs/\(c.code)", "png"), c.name)
        }
    }

    func testEveryFlagHasSources() {
        let s = Sources.shared
        XCTAssertFalse(s.about.isEmpty)
        XCTAssertEqual([s.by.about, s.by.title, s.by.url.absoluteString], ["Built by", "Ethan Illingworth", "https://github.com/ethanill/hoist"])
        XCTAssertTrue(s.main.allSatisfy { $0.about?.isEmpty == false })
        XCTAssertEqual(Set(s.flags.keys), Set(atlas.countries.map(\.code)))
        for (code, links) in s.flags { XCTAssertTrue(!links.isEmpty && links.allSatisfy { $0.url.scheme == "https" }, code) }
    }

    func testIndexIsAlphabetical() {
        let names = atlas.countries.map { $0.name.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil) }
        XCTAssertEqual(names, names.sorted())
    }

    func testHighlightsAndRegionsPointAtRealShapes() {
        for c in atlas.countries {
            let art = atlas.drawing(c.code).art
            for p in c.parts { XCTAssertTrue(p.paths.allSatisfy(art.paths.indices.contains), "\(c.name): \(p.title)") }
            for r in art.regions { XCTAssertTrue(r.paths.allSatisfy(art.paths.indices.contains), c.name) }
            XCTAssertGreaterThanOrEqual(art.regions.count, 2, c.name)
        }
    }

    func testLookAlikesNameRealFlags() {
        for p in LookAlike.all {
            XCTAssertNotNil(atlas.find(p.a), p.id)
            XCTAssertNotNil(atlas.find(p.b), p.id)
        }
        XCTAssertEqual(Set(LookAlike.all.map { Set([$0.a, $0.b]) }).count, LookAlike.all.count)
    }
}

final class ColouringTests: XCTestCase {
    /// Every area must be reachable with a finger, or a flag could never be finished.
    func testEveryAreaOfEveryFlagCanBeTapped() {
        for c in Atlas.shared.countries {
            let sheet = PaintSheet(Atlas.shared.drawing(c.code))
            let slop = 9 * sheet.drawing.art.width / 335 // as the colouring screen does it on a phone
            for r in sheet.regions.indices {
                XCTAssertEqual(sheet.region(at: sheet.anchor(r), slop: slop), r, "\(c.name), area \(r)")
            }
        }
    }

    func testPaletteHoldsEveryTrueColourPlusDecoys() {
        for c in Atlas.shared.countries {
            let sheet = PaintSheet(Atlas.shared.drawing(c.code)), palette = sheet.palette(seed: 7)
            let truth = Set(sheet.regions.map(\.color))
            XCTAssertTrue(truth.isSubset(of: palette), c.name)
            XCTAssertGreaterThan(palette.count, truth.count, c.name)
            XCTAssertLessThanOrEqual(palette.count, 8, c.name)
        }
    }
}

final class SearchTests: XCTestCase {
    private func on(_ text: String) -> Set<String> { Set(FlagSearch.shared.find(text).showing.map(\.country.code)) }
    private func named(_ text: String) -> [String] { FlagSearch.shared.find(text).named.map(\.code) }
    private func why(_ text: String, _ code: String) -> [String]? { FlagSearch.shared.find(text).showing.first { $0.country.code == code }?.why }

    func testBirdFindsEveryBirdAndOnlyBirds() {
        XCTAssertEqual(on("bird"), ["al", "bo", "dm", "ec", "eg", "fj", "gt", "kz", "ki", "mx", "md", "me", "pg", "rs", "ug", "zm", "zw"])
        XCTAssertEqual(on("eagle"), ["al", "eg", "kz", "mx", "md", "me", "rs", "zm"], "eagles in the text of Poland and Kosovo are not on their flags")
        XCTAssertTrue(on("animal").isSuperset(of: on("bird").union(["bt", "lk", "ad", "hr", "pe"])))
        XCTAssertEqual(why("bird", "mx"), ["Brown eagle"])
        XCTAssertEqual(named("bird"), [])
    }

    func testColoursBelongToTheThingTheyDescribe() {
        XCTAssertEqual(on("green star"), ["dm", "ma", "sn"])
        XCTAssertEqual(on("red crescent"), ["bn", "dz", "tn"])
        XCTAssertEqual(on("gold star"), on("yellow star"))
        XCTAssertTrue(on("red flag with a star").contains("vn"), "the star need not be red")
        XCTAssertTrue(on("red white blue").isSuperset(of: ["fr", "nl", "us", "ru", "gb"]))
        XCTAssertTrue(on("red white blue").isDisjoint(with: ["it", "ad"]), "a tiny white mitre does not make Andorra a red, white and blue flag")
        XCTAssertTrue(on("red white blue").contains("kh"), "but a large white temple counts")
        XCTAssertFalse(on("black").contains("sm"), "outlines are not colours of the flag")
        XCTAssertEqual(on("red, white and blue"), on("blue white red"))
        XCTAssertEqual(on("maroon"), on("dark red"))
        XCTAssertTrue(on("maroon").isSuperset(of: ["qa", "lv"]))
        XCTAssertTrue(on("light blue").contains("ar"))
        XCTAssertFalse(on("light blue").contains("fr"))
        XCTAssertEqual(on("purple"), ["dm", "es"], "no flag is mainly purple, so small things count")
        XCTAssertEqual(on("purple star"), ["dm"], "no star is purple, so offer the flag that has both")
        XCTAssertEqual(why("red white blue", "fr"), [])
    }

    func testOrdinaryWordsNumbersAndPluralsWork() {
        for (a, b) in [("moons", "moon"), ("birds", "bird"), ("crosses", "cross"), ("volcanoes", "volcano"), ("leaves", "leaf"), ("gun", "rifle"),
                       ("snake", "serpent"), ("3 stars", "three stars"), ("Stars", "star"), ("6-pointed star", "six pointed star"), ("STAR  and CRESCENT", "crescent star")] {
            XCTAssertEqual(on(a), on(b), a)
            XCTAssertFalse(on(a).isEmpty, a)
        }
        XCTAssertEqual(on("moon").isSuperset(of: ["tr", "pw", "la", "np"]), true)
        XCTAssertTrue(on("weapon").isSuperset(of: ["sa", "mz", "ke", "om", "lk", "ao", "bb", "gt"]))
        XCTAssertEqual(on("fifty stars"), ["us"])
        XCTAssertEqual(on("union jack"), ["au", "fj", "gb", "nz", "tv"])
        XCTAssertEqual(on("nordic cross"), ["dk", "fi", "is", "no", "se"])
        XCTAssertEqual(on("map"), ["cy", "xk"])
        XCTAssertEqual(on("dragon"), ["bt", "mt"])
    }

    func testTypingMistakesAreForgiven() {
        for (typed, meant) in [("egle", "eagle"), ("eagel", "eagle"), ("brids", "bird"), ("cresent", "crescent"), ("yelow", "yellow"), ("traingle", "triangle"),
                               ("dragn", "dragon"), ("gren star", "green star"), ("kross", "cross"), ("elehpant", "")] {
            let r = FlagSearch.shared.find(typed)
            XCTAssertEqual(Set(r.showing.map(\.country.code)), meant.isEmpty ? [] : on(meant), typed)
            XCTAssertEqual(r.insteadOf, meant.isEmpty ? nil : meant, typed)
        }
        XCTAssertEqual(named("columbia"), ["co"])
        XCTAssertEqual(named("phillipines"), ["ph"])
        XCTAssertEqual(named("Turkey"), ["tr"])
        XCTAssertNil(FlagSearch.shared.find("bird").insteadOf)
        XCTAssertTrue(FlagSearch.shared.find("qwxz").isEmpty)
        XCTAssertTrue(FlagSearch.shared.find("  ").isEmpty)
    }

    func testTheWaySomeoneTypesNeverGoesBlank() {
        for word in ["bird", "crescent", "coat of arms", "palm tree", "green star", "union jack"] {
            for n in 3...word.count {
                XCTAssertFalse(FlagSearch.shared.find(String(word.prefix(n))).isEmpty, String(word.prefix(n)))
            }
        }
    }

    func testEveryCountryIsStillFoundByNameAndCapital() {
        for c in Atlas.shared.countries {
            for t in [c.name, c.spokenName, c.capital, c.name.folding(options: .diacriticInsensitive, locale: nil), String(c.name.prefix(3))] {
                XCTAssertTrue(named(t).contains(c.code), "\(t) should find \(c.name)")
            }
        }
        XCTAssertEqual(on("key"), ["va"])
        XCTAssertEqual(named("key"), [], "not Reykjavík")
        XCTAssertTrue(Set(named("stan")).isSuperset(of: ["pk", "kz", "uz"]))
    }

    func testEveryFlagHasColoursAndEveryThingFindsItsFlag() {
        for c in Atlas.shared.countries {
            XCTAssertTrue(c.elements.contains { $0.names.isEmpty }, "\(c.name) has no colours")
            XCTAssertTrue(c.elements.contains { !$0.names.isEmpty }, "\(c.name) has nothing on it")
            for e in c.elements { XCTAssertTrue(on(e.name).contains(c.code), "\(e.name) should find \(c.name)") }
        }
    }

    func testSearchingKeepsUpWithTyping() {
        _ = FlagSearch.shared
        let start = Date()
        for t in ["b", "bi", "bird", "green star", "red white blue", "zzzzzz", "phillipines", "traingel"] { _ = FlagSearch.shared.find(t) }
        XCTAssertLessThan(Date().timeIntervalSince(start) / 8, 0.03)
    }
}

final class FlaggleTests: XCTestCase {
    private let all = Atlas.shared.countries

    func testLevelsGoByPopulation() {
        let ranked = all.sorted { $0.population > $1.population }.map(\.code)
        XCTAssertTrue(all.allSatisfy { $0.population > 0 })
        XCTAssertEqual(ranked.prefix(3), ["in", "cn", "us"])
        XCTAssertEqual(ranked.last, "va")
        XCTAssertEqual(Difficulty.allCases.map(\.count), [10, 25, 25])
        for d in Difficulty.allCases { XCTAssertTrue(d.note.contains(" \(d.groups(of: all).joined().count) "), "the page says how many countries \(d.name) picks from") }
        var hardest = Set<Int>()
        for seed in 0..<60 {
            var rng = Seeded(UInt64(seed))
            func places(_ d: Difficulty) -> [Int] { FlaggleRound(d, from: all, using: &rng).flags.map { ranked.firstIndex(of: $0)! }.sorted() }
            XCTAssertLessThan(places(.easy).last!, 99, "easy keeps to the more populous half")
            let hard = places(.hard)
            XCTAssertGreaterThanOrEqual(hard.first!, 147, "hard keeps to the 50 least populous")
            hardest.formUnion(hard)
            let medium = places(.medium)
            XCTAssertLessThan(medium.last!, 148, "medium keeps to the top three quarters")
            for (i, p) in medium.enumerated() { XCTAssertTrue((i * 148 / 25 ..< (i + 1) * 148 / 25).contains(p), "medium is spread evenly") }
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
        store.set(Data(#"{"painted":["fr"],"boxes":{},"best":{"6":{"seconds":9,"mistakes":0},"15":{"seconds":30,"mistakes":0},"50":{"seconds":90,"mistakes":0}},"designs":[]}"#.utf8), forKey: "progress")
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
        XCTAssertEqual(r.sheet[1], .init(flag: b, mark: .mixed, said: [c, d]), "still marked once it is matched, and each wrong name shown once")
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
        for (width, height, least) in [(375, 599, 12), (375, 680, 13), (402, 730, 14), (440, 808, 15), (620, 1100, 17), (620, 700, 17)] as [(CGFloat, CGFloat, CGFloat)] {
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
                let boxes = NameBoxes(FlaggleRound(.easy, from: all).names.map { Atlas.shared[$0].spokenName }, in: CGSize(width: width, height: height), most: 17)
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

final class OrienteeringTests: XCTestCase {
    private let maps = Region.all.map { ($0, Atlas.load("maps/\($0.id)", RegionMap.self)) }

    func testEveryCountryIsOnAMapAndARoundIsTenOfOne() {
        XCTAssertEqual(Set(Region.all.flatMap(\.codes)), Set(Atlas.shared.countries.map(\.code)))
        for (region, map) in maps {
            XCTAssertGreaterThanOrEqual(region.codes.count, 10, region.id)
            for c in region.codes { XCTAssertNotNil(map.lands[c], "\(c) is not drawn in \(region.id)") }
            let r = FlaggleRound(region)
            XCTAssertEqual([r.flags.count, Set(r.flags).count, r.names.count, r.limit], [10, 10, 10, 5], region.id)
            XCTAssertTrue(Set(r.flags).isSubset(of: region.codes))
        }
        // More than ten are never all dealt, so there is another mix each time.
        let west = Region.all.first { $0.id == "west-africa" }!
        XCTAssertGreaterThan(Set((0..<30).map { _ in Set(FlaggleRound(west).flags) }).count, 1)
    }

    /// On the screens of phones and an iPad. A country has to be found from where its flag goes, however small, and nothing may hang off the map.
    func testEveryCountryCanBePointedAtAndEveryFlagStaysOnTheMap() {
        for (region, map) in maps { for size in [CGSize(width: 375, height: 400), CGSize(width: 402, height: 590), CGSize(width: 560, height: 300), CGSize(width: 780, height: 700)] {
            let codes = Array(region.codes.suffix(10)), laid = LaidChart(map, codes, in: size, type: 15.5), room = CGRect(origin: .zero, size: size)
            for s in laid.spots {
                XCTAssertEqual(laid.aim(at: CGPoint(x: s.x, y: s.y), done: []), s.code, "\(s.code) in \(region.id) at \(size)")
                XCTAssertNotEqual(laid.aim(at: CGPoint(x: s.x, y: s.y), done: [s.code]), s.code, "it has its flag")
            }
            XCTAssertNil(laid.aim(at: CGPoint(x: -5, y: 40), done: []), "off the map")
            for (c, w) in zip(codes, laid.ways) { XCTAssertTrue(room.contains(w.flag) && room.contains(w.name), "\(c) in \(region.id) at \(size)") }
            for (i, a) in laid.ways.enumerated() { for (j, b) in laid.ways.enumerated() where i < j && size.width < 420 && size.height > 380 {
                let o = a.name.intersection(b.name); XCTAssertLessThan(o.isNull ? 0 : o.width * o.height, 60, "the names of \(codes[i]) and \(codes[j]) run into each other in \(region.id)")
            } }
        } }
    }

    func testMistakesAreMarkedAgainstTheFlag() {
        var r = FlaggleRound(Region.all[0])
        let (a, b) = (r.flags[0], r.flags[1])
        XCTAssertFalse(r.place(b, on: a))
        XCTAssertTrue(r.place(a, on: a))
        XCTAssertEqual(r.sheet[0], .init(flag: a, mark: .mixed, said: [b]))
        for _ in 0..<4 { _ = r.place(a, on: b); _ = r.place(r.flags[2], on: b) }
        XCTAssertTrue(r.isLost)
    }

    /// The results page says how to tell a flag from the one it was taken for, whichever way round they were mixed up.
    func testLookAlikesAreToldApartEitherWayRound() {
        for p in LookAlike.all { XCTAssertEqual([LookAlike.tell(p.a, p.b), LookAlike.tell(p.b, p.a)], [p.tell, p.tell]) }
        XCTAssertNil(LookAlike.tell("ke", "jp"))
    }

    func testABestTimeAndACleanRoundAreKeptForEachMapAndEarnItsStamp() {
        let store = UserDefaults(suiteName: "test-\(UUID())")!, p = Progress(store: store), a = Region.all[0], b = Region.all[1]
        XCTAssertTrue(p.record(Score(seconds: 40, mistakes: 1), a))
        XCTAssertFalse(p.flawless(a))
        XCTAssertFalse(p.record(Score(seconds: 60, mistakes: 0), a), "slower")
        XCTAssertEqual(p.news, [a.id, "straight"])
        p.sawNews()
        XCTAssertTrue(p.record(Score(seconds: 45, mistakes: 0), a))
        let again = Progress(store: store)
        XCTAssertEqual(again.best(a)?.total, 45)
        XCTAssertEqual([again.flawless(a), again.flawless(b)], [true, false])
        XCTAssertNil(again.best(b))
        XCTAssertEqual(Set(again.stamps.keys), [a.id, "straight"])
        XCTAssertEqual(p.news, [a.id], "a faster time shows the stamp again")
        XCTAssertEqual(again.best(Stamp.find(a.id)!)?.total, 45)
        XCTAssertNil(again.best(Stamp.find("straight")!), "only the stamp of a map has a time on it")
    }
}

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
        let older = store(#"{"painted":[],"boxes":{},"best":{"2":{"seconds":90,"mistakes":0},"3":{"seconds":300,"mistakes":2}},"designs":[],"stamps":{},"fresh":[]}"#), q = Progress(store: older)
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
        let kept = store(#"{"painted":[],"boxes":{},"best":{"3":{"seconds":300,"mistakes":2}},"designs":[],"stamps":{"hard":"2026-12-20","prize":"2026-12-20"},"fresh":["hard","prize"]}"#)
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

    // MARK: The Gauntlet

    func testTheGauntletOpensAfterHardAndHalfTheMaps() {
        XCTAssertEqual([Gauntlet.maps, Gauntlet.chances, Gauntlet.flags, PairRound.count], [12, 10, 45, 10])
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
        func ended(_ got: Int, _ mistakes: Int) -> Gauntlet.Ended { .init(sheet: [], got: got, mistakes: mistakes) }
        var run = Gauntlet(on: Region.all[0])
        XCTAssertEqual([run.next, run.last], [.flaggle, nil])
        run.end(ended(25, 4), at: 300)
        XCTAssertEqual([run.next, run.last], [.map, .flaggle])
        XCTAssertEqual(run.left, 6)
        run.end(ended(10, 5), at: 380)
        XCTAssertEqual([run.next, run.last], [.pairs, .map])
        XCTAssertNil(run.score, "not over yet")
        var lost = run
        lost.end(ended(3, 1), at: 400)
        XCTAssertTrue(lost.isLost)
        XCTAssertNil(lost.next)
        XCTAssertNil(lost.score, "the tenth mistake ends it, even on the last pair")
        XCTAssertEqual([lost.got, lost.left], [38, 0])
        run.end(ended(10, 0), at: 420)
        XCTAssertEqual(run.score?.total, 510)
        XCTAssertNil(run.next)
        // The rounds themselves are dealt with what is left.
        XCTAssertEqual([FlaggleRound(.hard, from: Atlas.shared.countries, limit: 3).limit, FlaggleRound(Region.all[0], limit: 9).limit, FlaggleRound(Region.all[0]).limit], [3, 9, 5])
    }

    func testTenOfTheClosestPairs() {
        XCTAssertEqual(LookAlike.close.count, 24)
        for _ in 0..<200 {
            var r = PairRound(limit: 2)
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
            XCTAssertEqual(r.sheet.prefix(3), [.init(flag: r.questions[0].asked, mark: .right, said: []), .init(flag: r.questions[1].asked, mark: .mixed, said: [wrong]), .init(flag: r.questions[2].asked, mark: .missed, said: [])])
            r.pick(r.questions[2].flags.first { $0 != r.questions[2].asked }!)
            XCTAssertTrue(r.isLost && !r.isOver)
            r.pick(r.questions[3].asked)
            XCTAssertEqual(r.picked.count, 3, "it is over")
        }
    }

    /// A flag may come up in more than one round. It is listed once, with the worst it did, but every mistake is shown.
    func testResultsOfSeveralRoundsAreGroupedTogether() {
        func m(_ flag: String, _ mark: FlaggleRound.Mark, _ said: [String] = []) -> FlaggleRound.Marked { .init(flag: flag, mark: mark, said: said) }
        let sheets = [RoundResult.Sheet(marks: [m("ki", .right), m("lc", .mixed, ["vc"]), m("to", .right), m("ws", .right)], tried: "You said"),
                      .init(marks: [m("ki", .mixed, ["to"]), m("lc", .mixed, ["gd"]), m("ws", .right)], tried: "You tried"), .init(marks: [m("to", .missed), m("ki", .missed)], tried: "You picked")]
        XCTAssertEqual(RoundResult.sorted(sheets, .mixed).map { "\($0.sheet)\($0.marked.flag)" }, ["0lc", "1ki", "1lc"])
        XCTAssertEqual(RoundResult.sorted(sheets, .missed).map(\.marked.flag), ["to"])
        XCTAssertEqual(RoundResult.sorted(sheets, .right).map(\.marked.flag), ["ws"])
    }

    func testStampsForLearningAndMaking() {
        let p = Progress(store: store()), one = Set(Atlas.shared.countries.map(\.continent)).map { k in Atlas.shared.countries.first { $0.continent == k }!.code }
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
        p.ran(9)
        XCTAssertNil(p.stamps["pairs"])
        p.ran(10)
        XCTAssertNotNil(p.stamps["pairs"])
        p.save(Recipe(layout: "fr", colours: "ie", emblem: nil, turn: 0))
        XCTAssertNotNil(p.stamps["maker"])
    }

    /// The games were renamed. The stamps must say what the games are called now, and old addresses and launch arguments must still find them.
    func testGamesAreCalledTheSameEverywhere() {
        for (id, name) in ["cards": "Name That Flag", "pairs": "False Flag", "maker": "New Nation", "prize": "The Gauntlet"] { XCTAssertTrue(Stamp.find(id)!.task.contains(name), id) }
        XCTAssertEqual(Stamp.pages, ["Flaggle and The Gauntlet", "Orienteering: Europe", "Orienteering: Asia", "Orienteering: Africa", "Orienteering: Americas and oceans", "The other games"])
        XCTAssertEqual(Set(Stamp.all.filter { Stamp.pages[$0.page].hasPrefix("Orienteering") }.map(\.id)), Set(Region.all.map(\.id) + ["straight", "world"]), "a stamp for every map")
        XCTAssertEqual(["flaggle", "orienteering", "learn", "cards", "pairs", "generator", "gauntlet", "passport"].compactMap(Game.init).count, 8)
        XCTAssertEqual(["learn", "cards", "pairs"].compactMap(Game.init).map(\.fillsScreen), [false, true, true])
        for g in ["flaggle", "orienteering", "learn", "cards", "pairs", "generator", "gauntlet", "padlock", "cleared"] { XCTAssertNotNil(Atlas.url("games/\(g)", "png").flatMap { UIImage(contentsOfFile: $0.path) }, "no patch for \(g)") }
        for n in Beast.names { XCTAssertGreaterThan(Beast.part(n).size.width, 20, "no \(n) for the beast") }
    }

    /// At rest two pages lie flat and the rest are out of sight. Halfway over, a page stands on its edge.
    func testThePagesOfThePassportTurnAboutTheFold() {
        for one in [true, false] {
            for p in stride(from: 0, to: Stamp.pages.count, by: one ? 1 : 2) {
                XCTAssertEqual(Stamp.pages.indices.map { Fold.angle(of: $0, at: Double(p), one: one) }, Stamp.pages.indices.map { $0 / 2 == p / 2 ? 0 : nil }, "\(p)")
            }
        }
        XCTAssertEqual((0..<4).map { Fold.angle(of: $0, at: 0.5, one: false) }, [0, -45, nil, 0])
        XCTAssertEqual((0..<4).map { Fold.angle(of: $0, at: 1.5, one: false) }, [0, nil, 45, 0])
        XCTAssertEqual((0..<4).map { Fold.angle(of: $0, at: 0.5, one: true) }, [0, 0, nil, nil], "a phone goes across first")
        XCTAssertEqual((0..<4).map { Fold.angle(of: $0, at: 1.25, one: true) }, [0, -45, nil, 0])
        XCTAssertEqual([0, 0.5, 1, 1.5, 2, 5].map(Fold.across), [0, 0.5, 1, 0.5, 0, 1])
    }

    func testEveryStampCanBeDrawn() {
        XCTAssertEqual(Set(Stamp.all.map(\.id)).count, 38)
        XCTAssertEqual(Stamp.pages.indices.map { p in Stamp.all.count { $0.page == p } }, [7, 6, 6, 6, 7, 6])
        XCTAssertEqual(Stamp.all.map(\.page), Stamp.all.map(\.page).sorted(), "listed page by page")
        XCTAssertEqual(Stamp.all.filter { $0.ink == .gold }.map(\.id), ["prize"], "only the top prize is gold")
        for d in Difficulty.allCases { XCTAssertNotNil(Stamp.find(d.stamp)) }
        for s in Stamp.all {
            let size = CGSize(width: s.width, height: s.height), ink = CGColor(gray: 0, alpha: 1)
            let empty = Render.image(size: size, width: 200) { s.draw(in: $0, colour: ink, entry: nil) }.pngData()
            let done = Render.image(size: size, width: 200) { s.draw(in: $0, colour: ink, entry: .init(time: "1:23", date: "26 DEC 2026")) }.pngData()
            XCTAssertNotNil(done, s.id)
            XCTAssertNotEqual(empty, done, s.id)
        }
    }
}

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

final class MixerTests: XCTestCase {
    func testShuffleKeepsLockedParts() {
        var rng = Seeded(1)
        let start = Mixer.shuffled(nil, using: &rng)
        for _ in 0..<50 {
            let r = Mixer.shuffled(start, keeping: [.layout, .emblem], using: &rng)
            XCTAssertEqual(r.layout, start.layout)
            XCTAssertEqual(r.emblem, start.emblem)
        }
    }

    func testDesignsUseOnlyBorrowedColoursAndHaveNames() {
        var rng = Seeded(2)
        for _ in 0..<300 {
            let r = Mixer.shuffled(nil, using: &rng)
            let palette = Atlas.shared.kit[r.colours]!.palette
            XCTAssertTrue(Mixer.dye(r).allSatisfy { palette.contains($0.to) })
            XCTAssertGreaterThanOrEqual(Mixer.name(r).count, 3)
            XCTAssertFalse(Atlas.shared.countries.contains { $0.spokenName == Mixer.name(r) }, Mixer.name(r))
        }
    }

    /// Compares finished pictures, so it does not lean on the generator's own check.
    func testDesignsAreNeverRealFlags() {
        func picture(_ size: CGSize, _ draw: (CGContext) -> Void) -> [UInt8] {
            var px = [UInt8](repeating: 0, count: 24 * 16 * 4)
            px.withUnsafeMutableBytes { b in
                let c = CGContext(data: b.baseAddress, width: 24, height: 16, bitsPerComponent: 8, bytesPerRow: 96,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
                c.translateBy(x: 0, y: 16); c.scaleBy(x: 24 / size.width, y: -16 / size.height); draw(c)
            }
            return px
        }
        let real = Atlas.shared.countries.map { c -> (String, [UInt8]) in
            let d = Atlas.shared.drawing(c.code)
            return (c.name, picture(d.art.size) { d.draw(in: $0) })
        }
        func twin(_ r: Recipe) -> String? {
            let mine = picture(Mixer.size(r), Mixer.compose(r))
            // An emblem from elsewhere makes a new flag even on familiar stripes, so there only a near-exact copy counts.
            let allowance = r.emblem == nil ? 8 : 1
            return real.first { flag in
                var off = 0
                for i in stride(from: 0, to: mine.count, by: 4) {
                    if abs(Int(mine[i]) - Int(flag.1[i])) > 60 || abs(Int(mine[i + 1]) - Int(flag.1[i + 1])) > 60 || abs(Int(mine[i + 2]) - Int(flag.1[i + 2])) > 60 { off += 1 }
                    if off > allowance { return false }
                }
                return true
            }?.0
        }
        XCTAssertEqual(twin(Recipe(layout: "fr", colours: "fr", emblem: nil, turn: turn(of: "fr"))), "France")
        var rng = Seeded(4), plain = 0
        while plain < 100 { // Designs without an emblem are the ones at risk.
            let r = Mixer.shuffled(nil, using: &rng)
            if r.emblem == nil { plain += 1 } else if Int.random(in: 0..<8, using: &rng) > 0 { continue }
            XCTAssertNil(twin(r), "\(Mixer.name(r)) \(r)")
        }
    }

    /// The deal that puts a flag's own colours back where they belong.
    private func turn(of code: String) -> UInt64 {
        (0..<200).first { t in Mixer.dye(Recipe(layout: code, colours: code, emblem: nil, turn: t)).allSatisfy { $0.from.distance(to: $0.to) < 0.1 } }!
    }

    /// Every layout and every emblem must turn up, so all of the real flags feed the generator.
    func testEveryPartIsUsed() {
        var rng = Seeded(3)
        var layouts = Set<Int>(), emblems = Set<String>()
        let every = Set(Atlas.shared.kit.values.map(\.layout)).count
        for _ in 0..<4000 where layouts.count < every || emblems.count < Mixer.emblems.count {
            let r = Mixer.shuffled(nil, using: &rng)
            layouts.insert(Atlas.shared.kit[r.layout]!.layout)
            if let e = r.emblem { emblems.insert(e) }
        }
        XCTAssertEqual(layouts.count, every)
        XCTAssertEqual(emblems, Set(Mixer.emblems))
    }
}

@MainActor
final class PaintingTests: XCTestCase {
    private static var painter: Painter?
    /// How long the last frame took to draw.
    private var seconds = 0.0

    private func painter() async throws -> Painter {
        if Self.painter == nil { Self.painter = await Painter.load() }
        return try XCTUnwrap(Self.painter, "the brush did not compile")
    }

    /// Paints one frame and returns its pixels, premultiplied, as red, green, blue and alpha from 0 to 1.
    private func pixels(_ p: Painter, _ paint: FlagPaint, head: Float = Painter.far, tail: Float = -1, width w: Int = 200, height h: Int = 140) throws -> [SIMD4<Float>] {
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: Painter.format, width: w, height: h, mipmapped: false)
        d.usage = .renderTarget
        let out = try XCTUnwrap(p.device.makeTexture(descriptor: d))
        d.textureType = .type2DMultisample
        d.sampleCount = Painter.samples
        d.storageMode = .private
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = p.device.makeTexture(descriptor: d)
        pass.colorAttachments[0].resolveTexture = out
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0)
        pass.colorAttachments[0].storeAction = .multisampleResolve
        let row = w * 4, buffer = try XCTUnwrap(p.device.makeBuffer(length: row * h, options: .storageModeShared))
        let b = try XCTUnwrap(p.queue.makeCommandBuffer()), e = try XCTUnwrap(b.makeRenderCommandEncoder(descriptor: pass))
        var f = Painter.Frame()
        f.view = [Float(w), Float(h)]
        f.size = [Float(80 * paint.aspect), 80]
        f.origin = [8, 29]
        f.time = 0.6
        f.head = head
        f.tail = tail
        p.draw(paint, f, with: e)
        e.endEncoding()
        let blit = try XCTUnwrap(b.makeBlitCommandEncoder())
        blit.copy(from: out, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(), sourceSize: MTLSize(width: w, height: h, depth: 1),
                  to: buffer, destinationOffset: 0, destinationBytesPerRow: row, destinationBytesPerImage: row * h)
        blit.endEncoding()
        let begun = Date.now
        b.commit()
        b.waitUntilCompleted()
        seconds = Date.now.timeIntervalSince(begun)
        XCTAssertNil(b.error)
        let raw = buffer.contents().assumingMemoryBound(to: UInt8.self)
        return (0..<w * h).map { i in SIMD4(Float(raw[i * 4 + 2]), Float(raw[i * 4 + 1]), Float(raw[i * 4]), Float(raw[i * 4 + 3])) / 255 }
    }

    /// The share of paint whose hue is nowhere in a country's flag. Shading and paleness do not count.
    private func strangeness(_ solid: [SIMD3<Float>], for code: String) -> Double {
        func hue(_ v: SIMD3<Float>) -> (angle: Float, strength: Float) { (atan2(1.732 * (v.y - v.z), 2 * v.x - v.y - v.z), v.max() - v.min()) }
        let own = (PaintSheet(Atlas.shared.drawing(code)).regions.map(\.color) + Atlas.shared.kit[code]!.palette)
            .map { hue(SIMD3(Float($0.r), Float($0.g), Float($0.b))) }.filter { $0.strength > 0.25 }
        let odd = solid.map(hue).filter { s in s.strength > 0.45 && !own.contains { abs(remainder(Double(s.angle - $0.angle), 2 * .pi)) < 0.5 } }
        return Double(odd.count) / Double(max(solid.count, 1))
    }

    func testEveryFlagIsPaintedInItsOwnColours() async throws {
        let p = try await painter()
        func solid(_ code: String) throws -> [SIMD3<Float>] {
            let paint = try XCTUnwrap(FlagPaint(XCTUnwrap(Cloth.country(code).image, code), seed: 1, painter: p), code)
            return try pixels(p, paint).filter { $0.w > 0.85 }.map { SIMD3($0.x, $0.y, $0.z) / $0.w }
        }
        for c in Atlas.shared.countries {
            let s = try solid(c.code)
            XCTAssertGreaterThan(s.count, c.code == "np" ? 700 : 1200, "\(c.name) is barely there") // Nepal's is two pennants
            XCTAssertLessThan(strangeness(s, for: c.code), 0.06, "\(c.name) has colours that are not its own")
        }
        // The check itself works: Ukraine's paint is not Japan's.
        XCTAssertGreaterThan(strangeness(try solid("ua"), for: "jp"), 0.5)
    }

    func testAFlagIsPaintedOnAndBlowsAwayCompletely() async throws {
        let p = try await painter()
        let paint = try XCTUnwrap(FlagPaint(XCTUnwrap(Cloth.country("ke").image), seed: 1, painter: p))
        func ink(_ head: Float, _ tail: Float) throws -> Float { try pixels(p, paint, head: head, tail: tail).reduce(0) { $0 + $1.w } }
        func at(_ age: Double, _ leaving: Double?) throws -> Float {
            let s = FlagStage.progress(age: age, leaving: leaving, brushTime: 0.75, blowTime: 0.5)
            return try ink(s.head, s.tail)
        }
        let whole = try ink(Painter.far, -1)
        XCTAssertEqual(try at(0, nil), 0, accuracy: 1)
        XCTAssertGreaterThan(try at(0.35, nil), whole * 0.1)
        XCTAssertLessThan(try at(0.35, nil), whole * 0.95)
        XCTAssertEqual(try at(0.75, nil), whole, accuracy: whole * 0.01)
        XCTAssertEqual(try at(5, 0), whole, accuracy: whole * 0.02, "it must not jump as it starts to leave")
        XCTAssertLessThan(try at(5, 0.25), whole * 0.8)
        XCTAssertEqual(try at(5, 0.5), 0, accuracy: whole * 0.002)
    }

    /// Painted at random, today's flag would give away the one the reader is asked to colour.
    func testAnyFlagIsNeverTodaysNorTheSameTwice() {
        var last: Cloth?
        for _ in 0..<600 {
            let next = Cloth.any(besides: last)
            XCTAssertNotEqual(next, .country(Atlas.shared.today().code))
            XCTAssertNotEqual(next, last)
            last = next
        }
    }

    func testTurningAPageGoesThereAtOnceAndCleansUp() async throws {
        var visits = 0
        Passage.turn { visits += 1 }
        XCTAssertEqual(visits, 1, "the page must change straight away")
        let over = try XCTUnwrap(Passage.window)
        XCTAssertFalse(over.isUserInteractionEnabled, "touches must reach the page underneath")
        XCTAssertFalse(over.isKeyWindow)
        XCTAssertGreaterThan(Passage.clears.timeIntervalSinceNow, 0.7, "a game's clock waits until the board can be seen")

        Passage.turn { visits += 1 }
        XCTAssertEqual(visits, 2)
        XCTAssertTrue(Passage.window === over, "a second turn in a hurry is not painted")

        for _ in 0..<60 where Passage.window != nil { try await Task.sleep(for: .milliseconds(100)) }
        XCTAssertNil(Passage.window)
        XCTAssertTrue(over.isHidden)
        XCTAssertLessThan(Passage.clears.timeIntervalSinceNow, 0.2)
    }

    func testTheBrushIsFastEnoughForEveryFrame() async throws {
        let p = try await painter()
        let paint = try XCTUnwrap(FlagPaint(XCTUnwrap(Cloth.country("ke").image), seed: 1, painter: p))
        _ = try pixels(p, paint)
        var times: [Double] = []
        for _ in 0..<12 { _ = try pixels(p, paint, width: 804, height: 840); times.append(seconds) }
        let usual = times.sorted()[6]
        XCTAssertLessThan(usual, 1.0 / 120, "\(usual * 1000) ms leaves too little of a frame for the rest of the app")
    }
}

@Observable private final class Steps { var path: [FlagStep] = [] }
private struct Pages: View {
    @Bindable var steps: Steps
    var body: some View {
        NavigationStack(path: $steps.path) { Color.clear.navigationDestination(for: FlagStep.self) { FlagStepPage(step: $0, path: $steps.path) } }
    }
}

@MainActor
final class GlobeTests: XCTestCase {
    private func world() async throws -> World {
        guard let w = await World.load() else { throw XCTSkip("no Metal here") }
        return w
    }

    func testEveryCountryHasAPlaceAndAQuarterStepAsideFromFarOff() {
        let places = GlobePlace.all
        XCTAssertEqual(places.map(\.code).sorted(), Atlas.shared.countries.map(\.code).sorted())
        XCTAssertEqual(places.filter { $0.far == nil }.count, 49)
        XCTAssertNotNil(places.first { $0.code == "ki" }?.far, "the opening ends with the flag it began with")
        for p in places {
            for v in [p.home, p.near, p.far ?? p.near] { XCTAssertEqual(simd_length(SIMD3(v)), 1, accuracy: 1e-3, p.code) }
            XCTAssertEqual([p.inks.count, p.night.count], [4, 4], p.code)
        }
    }

    func testTheNameStandsClearOfTheGlobeOnAnyScreen() throws {
        let font = try XCTUnwrap(UIFont(name: "BodoniSvtyTwoITCTT-Book", size: 100)), wide = ("Hoist" as NSString).size(withAttributes: [.font: font]).width
        for (w, h) in [(320, 568), (375, 667), (393, 852), (440, 956), (744, 1133), (1133, 744), (1024, 1366), (1366, 1024)] as [(CGFloat, CGFloat)] {
            let p = World.Opening(CGSize(width: w, height: h)), size = 100 * p.word / wide
            XCTAssertGreaterThan(p.base.y - size * font.ascender / 100, p.world.maxY, "\(w) × \(h)")
            XCTAssertGreaterThanOrEqual(p.world.minY, 0)
            XCTAssertLessThan(p.base.y + p.word * 0.08, h)
            XCTAssertLessThan(p.word, w)
        }
    }

    func testAFlagGoesUpHandOverHandAndNeverFallsFar() {
        XCTAssertEqual([Figure.raised(-1), Figure.raised(Figure.pulls)], [0, 1])
        var top = 0.0
        for i in 0...500 {
            let x = Double(i) / 100, up = Figure.raised(x), h = Figure.hands(x), pulling = h.pulling == 0 ? h.0 : h.1
            XCTAssertGreaterThan(up, top - 0.02, "a slip of the grip, and no more")
            top = max(top, up)
            XCTAssertEqual(pulling.x, 0.455, accuracy: 1e-9, "the pulling hand is on the rope")
        }
    }

    /// Loaded once, as it takes far longer than drawing with it.
    private var art: World.Art?
    /// Draws the whole world without a screen, then touches it.
    private func draw(_ w: World, _ held: World.Held, _ size: CGSize) throws {
        if art == nil { art = w.art(dark: false) }
        let art = try XCTUnwrap(art), c = try XCTUnwrap(World.canvas(w.painter.device, Int(size.width * 2), Int(size.height * 2))), b = try XCTUnwrap(w.painter.queue.makeCommandBuffer())
        w.draw(w.held(held, time: 1, size: size, scale: 2, dark: false, dock: .zero), art, paint: nil, in: World.pass(c), b)
        b.commit()
        b.waitUntilCompleted()
        XCTAssertNil(b.error)
    }

    func testTouchingAFlagFindsItsCountry() async throws {
        let w = try await world(), size = CGSize(width: 393, height: 852)
        // As close as you can be, every one of them can be picked, however small its country.
        for (i, place) in GlobePlace.all.enumerated() {
            let code = place.code, at = w.men[i].home
            var h = World.Held(latitude: at.latitude, longitude: at.longitude, zoom: World.Held.closest)
            h.keep()
            try draw(w, h, size)
            let hit = try XCTUnwrap(w.hits.first { $0.man == i }, code), a = w.place(hit.hoist, in: size), b = w.place(hit.fly, in: size)
            XCTAssertEqual(w.find(CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2), in: size, slack: 24), i, code)
        }
        try draw(w, World.Held(), size)
        XCTAssertTrue(w.hits.allSatisfy { !w.men[$0.man].shy }, "the ones that have stepped aside cannot be touched")
        XCTAssertNil(w.find(CGPoint(x: 5, y: 840), in: size, slack: 24))
    }

    /// What a picture of the map says about a place, from 0 to 255. Half way is on the line.
    private func chart(_ name: String) throws -> (Double, Double) -> Int {
        let url = try XCTUnwrap(Atlas.url("globe/" + name, "webp")), source = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, nil)), image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
        let w = image.width, h = image.height
        var grey = [UInt8](repeating: 0, count: w * h)
        try XCTUnwrap(CGContext(data: &grey, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)).draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return { latitude, longitude in Int(grey[Int((90 - latitude) / 180 * Double(h)) * w + Int((longitude + 180) / 360 * Double(w))]) }
    }

    func testTheMapHasItsCoastsAndBordersInTheRightPlaces() throws {
        let land = try chart("land"), one = try chart("border-a"), two = try chart("border-b")
        for (name, lat, lon) in [("Kansas", 38.5, -98), ("Paris", 48.8, 2.3), ("Alice Springs", -23.7, 133.9), ("the Congo", -2, 23), ("Tibet", 32, 88), ("the South Pole", -88, 0)] as [(String, Double, Double)] { XCTAssertGreaterThan(land(lat, lon), 160, name) }
        for (name, lat, lon) in [("the Atlantic", 30, -45), ("Hudson Bay", 60, -85), ("the North Sea", 56, 3), ("the Tasman Sea", -38, 160), ("the Bay of Bengal", 14, 88)] as [(String, Double, Double)] { XCTAssertLessThan(land(lat, lon), 96, name) }
        // Which side of its borders a place is on. No two neighbours are the same.
        func side(_ lat: Double, _ lon: Double) -> [Bool] { [one(lat, lon) > 127, two(lat, lon) > 127] }
        for (name, a, b) in [("Canada and the USA", (49.3, -105), (48.7, -105)), ("France and Spain", (43.2, 0.0), (42.2, 0.0)), ("Egypt and Libya", (27, 25.4), (27, 24.6)), ("India and Pakistan", (27, 71.5), (28.5, 70)),
                             ("Morocco and Western Sahara", (28.0, -11), (27.3, -11)), ("Ukraine and Russia", (50.0, 34), (51.6, 35))] as [(String, (Double, Double), (Double, Double))] {
            XCTAssertNotEqual(side(a.0, a.1), side(b.0, b.1), name)
        }
        XCTAssertEqual(side(45.2, 34.2), side(49.3, 31.6), "Crimea is drawn with Ukraine")
        // Everyone whose country is large enough stands on it, well away from its borders.
        for p in GlobePlace.all where ["ca", "us", "br", "ar", "au", "ru", "cn", "in", "kz", "dz", "ly", "eg", "sd", "za", "mn", "sa"].contains(p.code) {
            let at = SIMD3(p.home), (y, x) = (at.latitude, at.longitude)
            XCTAssertGreaterThan(land(y, x), 200, p.code)
            for c in [one, two] { XCTAssertGreaterThan(abs(c(y, x) - 128), 100, p.code) }
        }
    }

    func testFiguresKeepTheirSizeWhileTheirCountriesGrow() async throws {
        let w = try await world(), size = CGSize(width: 393, height: 852), i = try XCTUnwrap(GlobePlace.all.firstIndex { $0.code == "au" }), at = w.men[i].home
        func tall(_ zoom: Double) throws -> CGFloat {
            try draw(w, World.Held(latitude: at.latitude, longitude: at.longitude, zoom: zoom), size)
            let h = try XCTUnwrap(w.hits.first { $0.man == i })
            return w.place(h.foot, in: size).y - w.place(h.hoist, in: size).y
        }
        XCTAssertEqual(try tall(World.Held.closest) / tall(1), 1, accuracy: 0.15)
        XCTAssertLessThan(World.degrees(World.Held.closest, size), World.degrees(1, size) * 0.4)
    }

    func testTheWholeGlobeIsClearOfTheTabBarOnAnIPad() async throws {
        let w = try await world()
        for size in [CGSize(width: 1133, height: 744), CGSize(width: 1366, height: 1024), CGSize(width: 744, height: 1133)] {
            for turn in stride(from: -180.0, to: 180, by: 60) {
                try draw(w, World.Held(longitude: turn), size)
                let ys = w.hits.flatMap { [w.place($0.hoist, in: size).y, w.place($0.fly, in: size).y] }
                XCTAssertGreaterThan(try XCTUnwrap(ys.min()), 80, "\(size), turned \(turn)")
                XCTAssertLessThan(try XCTUnwrap(ys.max()), size.height - 70, "\(size), turned \(turn)")
            }
        }
    }

    func testTheGlobeStaysWhereThereAreFlags() {
        var h = World.Held(latitude: 500, longitude: 725, zoom: 9)
        h.keep()
        XCTAssertEqual([h.zoom, h.latitude, h.longitude], [World.Held.closest(66, 5), 66, 5])
        // You can get closest where countries are small. In a large one there would be nothing else to see.
        func near(_ code: String) throws -> Double { let p = try XCTUnwrap(GlobePlace.all.first { $0.code == code }), at = SIMD3(p.home); return World.Held.closest(at.latitude, at.longitude) }
        for code in ["si", "me", "lu", "sm", "ag", "gm"] { XCTAssertEqual(try near(code), World.Held.closest, accuracy: 1e-9, code) }
        for code in ["ca", "ru", "au", "br"] { XCTAssertTrue((1..<1.15).contains(try near(code)), code) }
        XCTAssertEqual(World.Held.closest(35, -40), 1, "nor is there anything to see in the middle of the Atlantic")
        let hand = GlobeHand()
        hand.touch(true)
        hand.drag(-100, 0)
        XCTAssertGreaterThan(hand.held.longitude, World.home.longitude, "it follows the finger")
        hand.touch(false)
        hand.flick(9000, -9000)
        for _ in 0..<600 { hand.step(1.0 / 60, still: false) }
        XCTAssertGreaterThanOrEqual(hand.held.latitude, World.Held.south(0))
        XCTAssertLessThanOrEqual(hand.held.latitude, World.Held.north(0))
        XCTAssertFalse(hand.step(1.0 / 60, still: false), "and comes to rest")
    }

    func testVoiceOverGoesFromFlagToFlagInTheOrderOfTheIndex() {
        let hand = GlobeHand(), globe = GlobeCanvas.Canvas(hand), names = Atlas.shared.countries.map(\.spokenName)
        XCTAssertTrue(globe.isAccessibilityElement && globe.accessibilityTraits.contains(.adjustable))
        XCTAssertEqual(globe.accessibilityValue, "No flag chosen")
        globe.accessibilityIncrement()
        XCTAssertEqual(globe.accessibilityValue, names[0])
        globe.accessibilityIncrement()
        XCTAssertEqual(globe.accessibilityValue, names[1])
        globe.accessibilityDecrement()
        globe.accessibilityDecrement()
        XCTAssertEqual(globe.accessibilityValue, names.last)
    }

    func testWithReduceMotionAChosenFlagIsThereAtOnce() async throws {
        _ = try await world()
        _ = await Globe.shared.ready(dark: false)
        let hand = GlobeHand(), man = try XCTUnwrap(GlobePlace.all.firstIndex { $0.code == "br" })
        hand.choose(man, still: true)
        hand.step(1.0 / 60, still: true)
        XCTAssertEqual(hand.held.longitude, SIMD3(GlobePlace.all[man].home).longitude, accuracy: 0.01, "the flag comes to the middle")
        XCTAssertEqual([hand.held.focus, hand.held.zoom], [1, 0.66])
        hand.choose(nil, still: true)
        hand.step(1.0 / 60, still: true)
        XCTAssertNil(hand.held.star)
        hand.reset()
        XCTAssertTrue(hand.idle)
    }

    /// The way in to any country runs into the globe without a jump, and ends at that country.
    func testRaisingAnyFlagLeadsToItsCountry() async throws {
        let w = try await world()
        for size in [CGSize(width: 393, height: 852), CGSize(width: 1133, height: 744)] {
            for m in w.men {
                let code = GlobePlace.all[m.index].code, to = World.Held.at(m.home)
                func see(_ t: Double) -> World.View { w.raising(m.index, t, to: to, time: t, size: size, scale: 2, dark: false) }
                let a = see(World.whole - 1e-7), b = see(World.whole)
                for (x, y) in [(a.eye, b.eye), (a.at, b.at), (a.up, b.up)] { XCTAssertLessThan(simd_distance(x, y), 1e-4, code) }
                func rest(_ v: World.View) -> [Double] { [v.lift, v.leave, v.span, v.live, v.big, v.lean, v.upright, v.stature, v.home, v.sink, v.focus, v.loose, v.sparse, v.wash, v.grow, v.thick, v.rope, Double(v.star ?? -1)] }
                for (x, y) in zip(rest(a), rest(b)) { XCTAssertEqual(x, y, accuracy: 1e-4, code) }
                for o in w.men {
                    let x = a.act(o), y = b.act(o)
                    XCTAssertLessThan(abs(x.up - y.up) + abs(x.drawn - y.drawn) + abs(x.pole - y.pole) + abs(x.wet - y.wet) + abs(x.strength - y.strength), 1e-4, code)
                }
                XCTAssertNil(a.rule, "no name under this one")
                for t in stride(from: 0, to: World.there, by: 0.05) { XCTAssertGreaterThan(simd_length(see(t).eye), 1.02, "\(code) at \(t)") }
                XCTAssertEqual(simd_normalize(see(World.there).eye).longitude, m.home.longitude, accuracy: 1e-6, code)
            }
        }
    }

    /// The brush turns the page, so nothing may slide underneath it. Only what is done through a path keeps still.
    /// A flag and the globe take each other's place, so there is never more than one page to go back from.
    func testFlagsAndTheGlobeTakeEachOthersPlaceWithoutSliding() async throws {
        func stack(_ c: UIViewController) -> UINavigationController? { c as? UINavigationController ?? c.children.lazy.compactMap(stack).first }
        func hasGlobe(_ v: UIView) -> Bool { v is GlobeCanvas.Canvas || v.subviews.contains(where: hasGlobe) }
        let kenya = try XCTUnwrap(Atlas.shared.find("ke")), nepal = try XCTUnwrap(Atlas.shared.find("np")), steps = Steps()
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene), host = UIHostingController(rootView: Pages(steps: steps))
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        var plain = Transaction()
        plain.disablesAnimations = true
        try await Task.sleep(for: .seconds(0.3))
        for step in [.flag(kenya), .place(kenya), .flag(nepal), .place(nepal), .flag(nepal), nil] as [FlagStep?] {
            withTransaction(plain) { steps.path = step.map { [$0] } ?? [] }
            for _ in 0..<15 {
                try await Task.sleep(for: .milliseconds(15))
                XCTAssertNotEqual(stack(host)?.transitionCoordinator?.isAnimated, true, "\(String(describing: step))")
            }
            XCTAssertEqual(stack(host)?.viewControllers.count, step == nil ? 1 : 2)
            let top = try XCTUnwrap(stack(host)?.topViewController?.view)
            if case .place = step { XCTAssertTrue(hasGlobe(top)) } else { XCTAssertFalse(hasGlobe(top)) }
        }
    }

    func testTheGlobeStaysWithTheCountryItWasAskedFor() async throws {
        let w = try await world(), hand = GlobeHand(), man = try XCTUnwrap(GlobePlace.all.firstIndex { $0.code == "nz" })
        _ = await Globe.shared.ready(dark: false)
        hand.raise(man, quick: false)
        XCTAssertFalse(hand.idle)
        for _ in 0..<60 { hand.step(1.0 / 60, still: false) }
        XCTAssertNil(hand.chosen, "its name waits until the world is there")
        for _ in 0..<60 * 6 { hand.step(1.0 / 60, still: false) }
        XCTAssertNil(hand.rise)
        XCTAssertEqual([hand.chosen, hand.held.star], [man, man])
        XCTAssertEqual(hand.held.longitude, w.men[man].home.longitude, accuracy: 1e-9)
        try draw(w, hand.held, CGSize(width: 393, height: 852))
        let size = CGSize(width: 393, height: 852), hit = try XCTUnwrap(w.hits.first { $0.man == man })
        for p in [hit.hoist, hit.fly, hit.foot].map({ w.place($0, in: size) }) {
            XCTAssertTrue(CGRect(origin: .zero, size: size).insetBy(dx: size.width / 5, dy: size.height / 4).contains(p), "well inside the page, clear of the card")
        }
        // Two touches get there at once, and so does anyone who asks for less movement or is being read to.
        hand.raise(man, quick: false)
        hand.hurry()
        XCTAssertEqual(hand.rise?.clock, World.whole)
        hand.hurry()
        hand.step(1.0 / 60, still: false)
        XCTAssertNil(hand.rise)
        for (quick, still) in [(true, false), (false, true)] {
            hand.raise(man, quick: quick)
            hand.step(1.0 / 60, still: still)
            XCTAssertEqual([hand.chosen, hand.held.star], [man, man])
        }
    }

    func testTheGlobeIsFastEnoughForEveryFrame() async throws {
        let w = try await world(), art = try XCTUnwrap(w.art(dark: false)), size = CGSize(width: 393, height: 852), c = try XCTUnwrap(World.canvas(w.painter.device, 393 * 3, 852 * 3))
        var times: [Double] = []
        for i in 0..<14 {
            let b = try XCTUnwrap(w.painter.queue.makeCommandBuffer()), from = CACurrentMediaTime()
            w.draw(w.held(World.Held(longitude: Double(i) * 25), time: Double(i), size: size, scale: 3, dark: false, dock: .zero), art, paint: nil, in: World.pass(c), b)
            times.append(CACurrentMediaTime() - from) // what it takes to say what to draw
            b.commit()
            b.waitUntilCompleted()
        }
        let usual = times.sorted()[7]
        XCTAssertLessThan(usual, 1.0 / 90, "\(usual * 1000) ms leaves too little of a frame for the rest of the app")
    }
}
