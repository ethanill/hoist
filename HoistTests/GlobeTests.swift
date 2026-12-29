import Metal
import simd
import SwiftUI
import XCTest
@testable import Hoist

@Observable private final class Steps { var path: [FlagStep] = [] }
private struct Pages: View {
    @Bindable var steps: Steps
    var body: some View {
        NavigationStack(path: $steps.path) {
            Color.clear.navigationDestination(for: FlagStep.self) { FlagStepPage(step: $0, path: $steps.path) }
        }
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
        let font = try XCTUnwrap(UIFont(name: "BodoniSvtyTwoITCTT-Book", size: 100)),
            wide = ("Hoist" as NSString).size(withAttributes: [.font: font]).width
        for (w, h) in [(320, 568), (375, 667), (393, 852), (440, 956), (744, 1133), (1133, 744), (1024, 1366), (1366, 1024)]
            as [(CGFloat, CGFloat)]
        {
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
        let art = try XCTUnwrap(art), c = try XCTUnwrap(World.canvas(w.painter.device, Int(size.width * 2), Int(size.height * 2))),
            b = try XCTUnwrap(w.painter.queue.makeCommandBuffer())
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
        let url = try XCTUnwrap(Atlas.url("globe/" + name, "webp")), source = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, nil)),
            image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
        let w = image.width, h = image.height
        var grey = [UInt8](repeating: 0, count: w * h)
        try XCTUnwrap(
            CGContext(
                data: &grey, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGImageAlphaInfo.none.rawValue)
        ).draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return { latitude, longitude in Int(grey[Int((90 - latitude) / 180 * Double(h)) * w + Int((longitude + 180) / 360 * Double(w))]) }
    }

    func testTheMapHasItsCoastsAndBordersInTheRightPlaces() throws {
        let land = try chart("land"), one = try chart("border-a"), two = try chart("border-b")
        for (name, lat, lon) in [
            ("Kansas", 38.5, -98), ("Paris", 48.8, 2.3), ("Alice Springs", -23.7, 133.9), ("the Congo", -2, 23), ("Tibet", 32, 88),
            ("the South Pole", -88, 0)
        ] as [(String, Double, Double)] { XCTAssertGreaterThan(land(lat, lon), 160, name) }
        for (name, lat, lon) in [
            ("the Atlantic", 30, -45), ("Hudson Bay", 60, -85), ("the North Sea", 56, 3), ("the Tasman Sea", -38, 160),
            ("the Bay of Bengal", 14, 88)
        ] as [(String, Double, Double)] { XCTAssertLessThan(land(lat, lon), 96, name) }
        // Which side of its borders a place is on. No two neighbours are the same.
        func side(_ lat: Double, _ lon: Double) -> [Bool] { [one(lat, lon) > 127, two(lat, lon) > 127] }
        for (name, a, b) in [
            ("Canada and the USA", (49.3, -105), (48.7, -105)), ("France and Spain", (43.2, 0.0), (42.2, 0.0)),
            ("Egypt and Libya", (27, 25.4), (27, 24.6)), ("India and Pakistan", (27, 71.5), (28.5, 70)),
            ("Morocco and Western Sahara", (28.0, -11), (27.3, -11)), ("Ukraine and Russia", (50.0, 34), (51.6, 35))
        ] as [(String, (Double, Double), (Double, Double))] {
            XCTAssertNotEqual(side(a.0, a.1), side(b.0, b.1), name)
        }
        XCTAssertEqual(side(45.2, 34.2), side(49.3, 31.6), "Crimea is drawn with Ukraine")
        // Everyone whose country is large enough stands on it, well away from its borders.
        for p in GlobePlace.all
        where ["ca", "us", "br", "ar", "au", "ru", "cn", "in", "kz", "dz", "ly", "eg", "sd", "za", "mn", "sa"].contains(p.code) {
            let at = SIMD3(p.home), (y, x) = (at.latitude, at.longitude)
            XCTAssertGreaterThan(land(y, x), 200, p.code)
            for c in [one, two] { XCTAssertGreaterThan(abs(c(y, x) - 128), 100, p.code) }
        }
    }

    func testFiguresKeepTheirSizeWhileTheirCountriesGrow() async throws {
        let w = try await world(), size = CGSize(width: 393, height: 852), i = try XCTUnwrap(GlobePlace.all.firstIndex { $0.code == "au" }),
            at = w.men[i].home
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
        func near(_ code: String) throws -> Double {
            let p = try XCTUnwrap(GlobePlace.all.first { $0.code == code }), at = SIMD3(p.home);
            return World.Held.closest(at.latitude, at.longitude)
        }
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
                func rest(_ v: World.View) -> [Double] {
                    [
                        v.lift, v.leave, v.span, v.live, v.big, v.lean, v.upright, v.stature, v.home, v.sink, v.focus, v.loose, v.sparse,
                        v.wash, v.grow, v.thick, v.rope, Double(v.star ?? -1)
                    ]
                }
                for (x, y) in zip(rest(a), rest(b)) { XCTAssertEqual(x, y, accuracy: 1e-4, code) }
                for o in w.men {
                    let x = a.act(o), y = b.act(o)
                    XCTAssertLessThan(
                        abs(x.up - y.up) + abs(x.drawn - y.drawn) + abs(x.pole - y.pole) + abs(x.wet - y.wet)
                            + abs(x.strength - y.strength), 1e-4, code)
                }
                XCTAssertNil(a.rule, "no name under this one")
                for t in stride(from: 0, to: World.there, by: 0.05) {
                    XCTAssertGreaterThan(simd_length(see(t).eye), 1.02, "\(code) at \(t)")
                }
                XCTAssertEqual(simd_normalize(see(World.there).eye).longitude, m.home.longitude, accuracy: 1e-6, code)
            }
        }
    }

    /// The brush turns the page, so nothing may slide underneath it. Only what is done through a path keeps still.
    /// A flag and the globe take each other's place, so there is never more than one page to go back from.
    func testFlagsAndTheGlobeTakeEachOthersPlaceWithoutSliding() async throws {
        func stack(_ c: UIViewController) -> UINavigationController? {
            c as? UINavigationController ?? c.children.lazy.compactMap(stack).first
        }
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
            XCTAssertTrue(
                CGRect(origin: .zero, size: size).insetBy(dx: size.width / 5, dy: size.height / 4).contains(p),
                "well inside the page, clear of the card")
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
        let w = try await world(), art = try XCTUnwrap(w.art(dark: false)), size = CGSize(width: 393, height: 852),
            c = try XCTUnwrap(World.canvas(w.painter.device, 393 * 3, 852 * 3))
        var times: [Double] = []
        for i in 0..<14 {
            let b = try XCTUnwrap(w.painter.queue.makeCommandBuffer()), from = CACurrentMediaTime()
            w.draw(
                w.held(World.Held(longitude: Double(i) * 25), time: Double(i), size: size, scale: 3, dark: false, dock: .zero), art,
                paint: nil, in: World.pass(c), b)
            times.append(CACurrentMediaTime() - from)  // what it takes to say what to draw
            b.commit()
            b.waitUntilCompleted()
        }
        let usual = times.sorted()[7]
        XCTAssertLessThan(usual, 1.0 / 90, "\(usual * 1000) ms leaves too little of a frame for the rest of the app")
    }
}
