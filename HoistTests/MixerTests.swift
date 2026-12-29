import SwiftUI
import XCTest
@testable import Hoist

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
                let c = CGContext(
                    data: b.baseAddress, width: 24, height: 16, bitsPerComponent: 8, bytesPerRow: 96,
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
                    if abs(Int(mine[i]) - Int(flag.1[i])) > 60 || abs(Int(mine[i + 1]) - Int(flag.1[i + 1])) > 60
                        || abs(Int(mine[i + 2]) - Int(flag.1[i + 2])) > 60
                    {
                        off += 1
                    }
                    if off > allowance { return false }
                }
                return true
            }?.0
        }
        XCTAssertEqual(twin(Recipe(layout: "fr", colours: "fr", emblem: nil, turn: turn(of: "fr"))), "France")
        var rng = Seeded(4), plain = 0
        while plain < 100 {  // Designs without an emblem are the ones at risk.
            let r = Mixer.shuffled(nil, using: &rng)
            if r.emblem == nil { plain += 1 } else if Int.random(in: 0..<8, using: &rng) > 0 { continue }
            XCTAssertNil(twin(r), "\(Mixer.name(r)) \(r)")
        }
    }

    /// The deal that puts a flag's own colours back where they belong.
    private func turn(of code: String) -> UInt64 {
        (0..<200).first { t in
            Mixer.dye(Recipe(layout: code, colours: code, emblem: nil, turn: t)).allSatisfy { $0.from.distance(to: $0.to) < 0.1 }
        }!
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
