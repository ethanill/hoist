import CoreGraphics
import simd

/// Where the camera is: through the opening, and in the reader's hands afterwards.
extension World {
    /// How the opening fills a page: the world, and the name on a rule below it, clear of every flag.
    struct Opening {
        let world: CGRect, base: CGPoint, word: Double
        init(_ size: CGSize) {
            let across = min(size.width * 0.98, size.height * 0.64), top = (size.height - across * 1.32) / 2
            world = CGRect(x: (size.width - across) / 2, y: top, width: across, height: across)
            word = across * 0.56
            base = CGPoint(x: size.width / 2, y: top + across * 1.26)
        }
    }

    // When things happen in the opening, in seconds.
    private static let first = 1.0, away = 1.95, settled = 5.0, late = 0.16
    static let letters = 4.35, leaves = 6.0, length = 6.95, brief = 5.2
    /// On the way in to one country: when the whole world is there, and when the country has been reached.
    static let whole = settled, there = settled + 1.35
    /// How far the world turns past that country, in degrees, while it comes into view. It stays in sight.
    private static let past = 20.0
    /// The latitude that faces you when the whole world is in view, and the longitude once the opening is over.
    static let home = (latitude: 14.0, longitude: 7.6)

    /// How far back to stand for the world and its flags to be this wide on the page.
    private static func reach(_ across: Double, _ size: CGSize) -> Double { 1.32 / sin(atan(tan(view / 2) * across / size.height)) }

    /// It turns west with the sun: all the way round to Africa, or only a little when it is to stay with one country.
    private func facing(_ t: Double, _ man: Int?) -> Double {
        let s = Figure.clamp((t - Self.away) / (Self.settled - Self.away)), from = men[man ?? hero].near.longitude,
            turned = 0.35 * s + 0.65 * Figure.smooth(0, 1, s)
        return man == nil
            ? from - (from - 22 + 360).truncatingRemainder(dividingBy: 360) * turned - max(0, t - 4.55) * 6 : from - Self.past * turned
    }
    /// Which way it faces once the whole world is there, on the way in to one country.
    private func past(_ man: Int) -> (latitude: Double, longitude: Double) {
        ((Self.home.latitude + Figure.clamp(men[man].near.latitude, Held.south(0), Held.north(0))) / 2, Held.wrap(facing(Self.whole, man)))
    }
    /// How far the others have faded on the way in to one country, so that it is not lost among them.
    private func chosen(_ t: Double) -> Double { Figure.smooth(Self.whole - 1.1, Self.there - 0.3, t) }

    /// The way in to one country. Its figure raises its flag as in the opening, the world comes into view, and then it is picked, just as
    /// `to` has it.
    func raising(_ man: Int, _ t: Double, to: Held, time: Double, size: CGSize, scale: Double, dark: Bool) -> View {
        if t < Self.whole { return opening(t, size: size, scale: scale, dark: dark, dock: .zero, man: man, time: time) }
        let k = Figure.smooth(Self.whole, Self.there, t), from = past(man)
        var h = Held(
            latitude: from.latitude + (to.latitude - from.latitude) * k,
            longitude: from.longitude + Held.wrap(to.longitude - from.longitude) * k, zoom: to.zoom * k)
        (h.star, h.since, h.others, h.focus) = (man, t - Self.first, t - Self.first - Self.late, chosen(t))
        return held(h, time: time, size: size, scale: scale, dark: dark, dock: .zero)
    }

    /// One figure raises a flag on a long brushed line. The line bends into the edge of the world, and everyone else is there.
    /// Given a `man` it is theirs, and it ends as `held` begins, with no name under it, and not on its way to the corner.
    func opening(_ t: Double, size: CGSize, scale: Double, dark: Bool, dock: CGRect, man: Int? = nil, time: Double? = nil) -> View {
        func smooth(_ a: Double, _ b: Double, _ x: Double) -> Double { Figure.smooth(a, b, x) }
        let stay = man != nil, hero = man ?? hero, rest = man.map { past($0).latitude } ?? Self.home.latitude, focus = stay ? chosen(t) : 0,
            whole = Self.distance(0, size)
        let page = Opening(size), tall = size.width < size.height, s2 = Figure.clamp((t - Self.away) / (Self.settled - Self.away)),
            s = smooth(0, 1, pow(s2, 0.84))
        let n = men[hero].near, north = simd_normalize(Vector(0, 1, 0) - n * n.y), east = simd_cross(north, n)
        let D = stay ? whole.0 : Self.reach(page.world.width, size), d0 = tall ? 0.60 : 0.46, d = d0 * pow(D / d0, s),
            turn = smooth(0.02, 0.62, s2)
        let v0 = simd_normalize(north * -0.97 + east * 0.1 + n * 0.015),
            v1 = Vector(latitude: n.latitude * (1 - s) + rest * s, longitude: facing(t, man))
        let dir = simd_normalize(simd_mix(v0, v1, Vector(repeating: turn))),
            at0 = n * (1 + (tall ? 0.108 : 0.100)) + east * (tall ? -0.008 : 0.022)
        var v = View(time: time ?? t, size: size, scale: scale, dark: dark)
        v.at = at0 * (1 - smooth(0.10, 0.80, s2) * (1 - 1 / (1 + d * 0.9)) * (1 + 1 / (D * 0.9)))
        v.eye = v.at + dir * d
        if simd_length(v.eye) < 1.03 { v.eye = simd_normalize(v.eye) * 1.03 }
        v.up = simd_normalize(simd_mix(n, Vector(0, 1, 0), Vector(repeating: turn)))
        v.lift = (stay ? Self.lift(size) : 1 - 2 * page.world.midY / size.height) * smooth(0.35, 1, s2)
        (v.leave, v.dock, v.span) =
            stay ? (0, dock, whole.span / size.width) : (smooth(Self.leaves, Self.leaves + 0.85, t), dock, page.world.width / size.width)
        (v.star, v.live, v.lean, v.stature) = (
            hero, stay ? 1 : 1 - smooth(1.0, 1.9, d), smooth(0.25, 0.95, s2), 1 + 0.46 * smooth(0.2, 1, s2)
        )
        (v.focus, v.big, v.upright) = (focus, 1 + 0.72 * focus, stay ? 0.58 * smooth(0.45, 1, s2) : 0)
        (v.loose, v.sparse, v.wash) = (
            smooth(0.45, 0.95, s2) * (stay ? 0.35 : 1 - 0.85 * v.leave), smooth(0.30, 0.78, s2), smooth(0.12, 0.55, s2)
        )
        (v.grow, v.thick, v.rope) = (smooth(0, 0.55, t), 1 - 0.12 * smooth(0.3, 1, s2), smooth(0.85, 1.1, t))
        v.act = { m in
            let one = m.index == hero, off = acos(Figure.clamp(simd_dot(m.near, n), -1, 1)),
                x = (t - Self.first - (one ? 0 : min(off * 0.07, Self.late))) / Figure.beat, up = Figure.raised(x)
            // Neighbours as close as they are in most of the world would hide the flag, so they come once there is some distance.
            let drawn = one ? 1 : smooth(0, 1, (t - 1.7 - off * 0.42 - (stay ? 1.45 * (1 - smooth(0.1, 1.1, off)) : 0)) / 0.45)
            return Act(
                x: x, up: up, drawn: drawn, pole: one ? smooth(0.42, 0.9, t) : drawn,
                wet: one ? smooth(0, 0.46, up) * 0.97 + 0.03 * smooth(0.8, 1, t) : smooth(0.02, 0.5, up),
                strength: one ? 1 : 1 - 0.62 * focus)
        }
        v.ink = { smooth(0, 1, (t - 0.22 - $0 * 1.25) / 0.38) }
        if stay { return v }
        let half = page.word * 0.535, width = max(page.word * 0.0145, 2.4)
        v.rule = (
            CGPoint(x: page.base.x - half, y: page.base.y + page.word * 0.06),
            CGPoint(x: page.base.x + half, y: page.base.y + page.word * 0.06), width,
            smooth(Self.letters - 0.15, Self.letters + 0.4, t), smooth(Self.leaves - 0.25, Self.leaves + 0.12, t)
        )
        return v
    }

    /// The world in someone's hands. `zoom` runs from the whole of it, 0, to a few flags, 1.
    struct Held {
        var latitude = World.home.latitude, longitude = World.home.longitude, zoom = 0.0
        /// The country that was picked, for how long its figure and the others have been hauling, and how far the others have faded.
        var star: Int?, since = 9.0, others = 9.0, focus = 0.0
        /// From the reader's hands, 0, to the corner of the index, 1.
        var leave = 0.0

        /// 1 is as close as the figures grow. Past that they keep their size on the page while the countries go on growing.
        static let closest = 1.4
        private static let homes = GlobePlace.all.map { Vector($0.home) }
        /// How close you can be here: near enough to tell small countries apart, but never so near that only one flag is in reach and the
        /// rest is bare.
        static func closest(_ latitude: Double, _ longitude: Double) -> Double {
            let here = Vector(latitude: latitude, longitude: longitude)
            var first = Double.infinity, second = Double.infinity
            for h in homes {
                let d = simd_distance(h, here); if d < first { (first, second) = (d, first) } else if d < second { second = d }
            }
            return 1 + (closest - 1) * log(Figure.clamp(second / 0.3, World.nearest, 1)) / log(World.nearest)
        }
        // There are no flags at the poles.
        static func south(_ zoom: Double) -> Double { -30 - 14 * min(zoom, 1) }
        static func north(_ zoom: Double) -> Double { 42 + 24 * min(zoom, 1) }
        mutating func keep() {
            zoom = Figure.clamp(zoom, 0, Self.closest)
            latitude = Figure.clamp(latitude, Self.south(zoom), Self.north(zoom))
            longitude = Held.wrap(longitude)
            zoom = min(zoom, Self.closest(latitude, longitude))
        }
        /// Where to be to see one country's flag, from as close as this or closer.
        static func at(_ home: Vector, zoom: Double = 0) -> Held {
            let near = min(max(zoom, 0.66), closest(home.latitude, home.longitude))
            return Held(latitude: Figure.clamp(home.latitude, south(near), north(near)), longitude: home.longitude, zoom: near)
        }
        static func wrap(_ a: Double) -> Double {
            let r = (a + 180).truncatingRemainder(dividingBy: 360); return (r < 0 ? r + 360 : r) - 180
        }
    }

    private static func distance(_ zoom: Double, _ size: CGSize) -> (Double, span: Double) {
        let span = min(size.width * 0.98, size.height * 0.84), far = reach(span, size)
        let near = far * pow((size.width < size.height ? 2.2 : 2.05) / far, min(zoom, 1))
        return (1 + (near - 1) * small(zoom), span)
    }
    /// Past a zoom of 1, how much nearer the ground you are than there, and so how much smaller the figures have to be on the ball.
    static func small(_ zoom: Double) -> Double { zoom > 1 ? pow(nearest, (zoom - 1) / (Held.closest - 1)) : 1 }
    fileprivate static let nearest = 0.3
    /// How far the world turns, in degrees, to follow a finger that moves one point.
    static func degrees(_ zoom: Double, _ size: CGSize) -> Double {
        (distance(zoom, size).0 - 1) * 2 * tan(view / 2) / size.height * 180 / .pi
    }
    /// How far a pinch to `k` times the size zooms.
    static func pinch(_ k: Double, _ size: CGSize) -> Double { log(k) / log(distance(0, size).0 / 2.2) * 1.15 }

    /// An iPad on its side has its tab bar at the top, so the globe sits a little lower there.
    private static func lift(_ size: CGSize) -> Double { size.width < size.height ? 0.05 : -0.03 }

    func held(_ h: Held, time: Double, size: CGSize, scale: Double, dark: Bool, dock: CGRect) -> View {
        func smooth(_ a: Double, _ b: Double, _ x: Double) -> Double { Figure.smooth(a, b, x) }
        var v = View(time: time, size: size, scale: scale, dark: dark)
        let (d, span) = Self.distance(h.zoom, size), near = smooth(0.15, 0.8, h.zoom), z = h.zoom
        v.eye = Vector(latitude: h.latitude, longitude: h.longitude) * d
        v.lift = Self.lift(size) * max(1 - z, 0)
        (v.leave, v.dock, v.span) = (h.leave, dock, span / size.width)
        (v.star, v.live, v.big) = (h.star, h.star == nil ? 0 : 1, 1 + 0.72 * h.focus)
        (v.home, v.sink, v.focus) = (smooth(0.62, 0.92, z), smooth(0.35, 0.75, z) * (1 - h.leave), h.focus)
        (v.stature, v.upright) = (
            (1.46 - 0.86 * smooth(0, 0.9, z)) * Self.small(z) * (1 - 0.2 * smooth(0.7, 1, z)),
            (0.58 + 0.20 * smooth(0, 0.4, z)) * (1 - h.leave)
        )
        (v.loose, v.sparse, v.thick) = ((1 - near) * (0.35 - 0.20 * h.leave), 1 - smooth(0.42, 0.80, z), 0.88)
        v.act = { m in
            guard m.index == h.star else { return Act(x: h.others / Figure.beat, strength: 1 - 0.62 * h.focus) }
            let x = h.since / Figure.beat, up = Figure.raised(x)
            return Act(x: x, up: up, wet: smooth(0, 0.46, up))
        }
        return v
    }
}
