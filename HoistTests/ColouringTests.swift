import XCTest
@testable import Hoist

final class ColouringTests: XCTestCase {
    /// Every area must be reachable with a finger, or a flag could never be finished.
    func testEveryAreaOfEveryFlagCanBeTapped() {
        for c in Atlas.shared.countries {
            let sheet = PaintSheet(Atlas.shared.drawing(c.code))
            let slop = 9 * sheet.drawing.art.width / 335  // as the colouring screen does it on a phone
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
