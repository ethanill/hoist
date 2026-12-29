import Metal
import simd
import SwiftUI
import XCTest
@testable import Hoist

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
    private func pixels(
        _ p: Painter, _ paint: FlagPaint, head: Float = Painter.far, tail: Float = -1, width w: Int = 200, height h: Int = 140
    ) throws -> [SIMD4<Float>] {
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
        blit.copy(
            from: out, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(), sourceSize: MTLSize(width: w, height: h, depth: 1),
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
        func hue(_ v: SIMD3<Float>) -> (angle: Float, strength: Float) {
            (atan2(1.732 * (v.y - v.z), 2 * v.x - v.y - v.z), v.max() - v.min())
        }
        let own = (PaintSheet(Atlas.shared.drawing(code)).regions.map(\.color) + Atlas.shared.kit[code]!.palette)
            .map { hue(SIMD3(Float($0.r), Float($0.g), Float($0.b))) }.filter { $0.strength > 0.25 }
        let odd = solid.map(hue).filter { s in
            s.strength > 0.45 && !own.contains { abs(remainder(Double(s.angle - $0.angle), 2 * .pi)) < 0.5 }
        }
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
            XCTAssertGreaterThan(s.count, c.code == "np" ? 700 : 1200, "\(c.name) is barely there")  // Nepal's is two pennants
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
