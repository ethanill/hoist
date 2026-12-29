import SwiftUI
import XCTest
@testable import Hoist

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

    /// On the screens of phones and an iPad. A country has to be found from where its flag goes, however small, and nothing may hang off
    /// the map.
    func testEveryCountryCanBePointedAtAndEveryFlagStaysOnTheMap() {
        for (region, map) in maps {
            for size in [
                CGSize(width: 375, height: 400), CGSize(width: 402, height: 590), CGSize(width: 560, height: 300),
                CGSize(width: 780, height: 700)
            ] {
                let codes = Array(region.codes.suffix(10)), laid = LaidChart(map, codes, in: size, type: 15.5),
                    room = CGRect(origin: .zero, size: size)
                for s in laid.spots {
                    XCTAssertEqual(laid.aim(at: CGPoint(x: s.x, y: s.y), done: []), s.code, "\(s.code) in \(region.id) at \(size)")
                    XCTAssertNotEqual(laid.aim(at: CGPoint(x: s.x, y: s.y), done: [s.code]), s.code, "it has its flag")
                }
                XCTAssertNil(laid.aim(at: CGPoint(x: -5, y: 40), done: []), "off the map")
                for (c, w) in zip(codes, laid.ways) {
                    XCTAssertTrue(room.contains(w.flag) && room.contains(w.name), "\(c) in \(region.id) at \(size)")
                }
                for (i, a) in laid.ways.enumerated() {
                    for (j, b) in laid.ways.enumerated() where i < j && size.width < 420 && size.height > 380 {
                        let o = a.name.intersection(b.name);
                        XCTAssertLessThan(
                            o.isNull ? 0 : o.width * o.height, 60,
                            "the names of \(codes[i]) and \(codes[j]) run into each other in \(region.id)")
                    }
                }
            }
        }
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
