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
        XCTAssertEqual(
            [s.by.about, s.by.title, s.by.url.absoluteString], ["Built by", "Ethan Illingworth", "https://github.com/ethanill/hoist"])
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
