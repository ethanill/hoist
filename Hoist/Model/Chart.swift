import CoreGraphics
import Foundation

/// One of the maps of Orienteering, from Tools/regions.txt.
struct Region: Decodable, Identifiable, Hashable, Sendable {
    let id, name: String
    /// The countries a round is dealt from, ten at a time.
    let codes: [String]

    static let all = Atlas.load("maps/regions", [Region].self)

    var map: RegionMap { Atlas.load("maps/\(id)", RegionMap.self) }
}

/// The outlines of a region, in whole numbers, from Tools/build_regions.swift. What has to be in view is `w` by `h`, and there is land
/// past that.
struct RegionMap: Decodable, Sendable {
    struct Land: Decodable, Sendable {
        /// Where its holster goes.
        let at: [Double]
        /// The letters of a path. See `CGPath.flag`.
        let d: String
    }

    let id: String, w, h: Double
    let lands: [String: Land]
    let rest: [String]
}

/// How a map fits the space it has, which country is being pointed at, and where the flags and names go once they are planted. No drawing
/// in it.
/// `web/js/chart.js` is a copy, and its tests compare it with this one.
enum Chart {
    /// Kept clear round the countries, so that one that goes on past the edge can be told from one that ends just inside it.
    static let edge = 18.0
    /// How near a holster a flag has to come to be meant for it, unless another is nearer.
    static let reach = 22.0

    typealias Outline = [CGPoint]

    /// The outlines in the letters of a path, each a list of points.
    static func outlines(_ d: String) -> [Outline] {
        d.split(separator: "Z").map { r in
            var n: [Double] = [], value = 0.0, negative = false, reading = false
            func end() { if reading { n.append(negative ? -value : value) }; (value, negative, reading) = (0, false, false) }
            for ch in r.utf8 {
                if (48...57).contains(ch) {
                    value = value * 10 + Double(ch - 48); reading = true
                } else {
                    end(); negative = ch == UInt8(ascii: "-")
                }
            }
            end()
            return stride(from: 1, to: n.count, by: 2).map { CGPoint(x: n[$0 - 1], y: n[$0]) }
        }
    }

    /// How large a map is drawn, and where its corner goes, so that all of it is in view. `u` is the size of flags and names.
    struct Fit: Equatable {
        let k, x, y, u: Double

        init(_ w: Double, _ h: Double, in size: CGSize) {
            let W = Double(size.width), H = Double(size.height)
            k = max(min((W - 2 * edge) / w, (H - 2 * edge) / h), 0.001)
            x = (W - w * k) / 2
            y = (H - h * k) / 2
            u = min(max(min(W, H) / 400, 0.86), 1.5)
        }
        var transform: CGAffineTransform { CGAffineTransform(a: k, b: 0, c: 0, d: k, tx: x, ty: y) }
    }

    /// Where the holster of a country is on the screen, and how far it reaches.
    struct Spot { let code: String, x, y: Double; var r: Double }

    /// None reaches into another.
    static func placed(_ map: RegionMap, _ codes: [String], _ fit: Fit) -> [Spot] {
        var spots = codes.map { code -> Spot in
            let at = map.lands[code]!.at
            return Spot(code: code, x: fit.x + at[0] * fit.k, y: fit.y + at[1] * fit.k, r: reach * fit.u)
        }
        for i in spots.indices {
            for b in spots where b.code != spots[i].code { spots[i].r = min(spots[i].r, hypot(spots[i].x - b.x, spots[i].y - b.y) / 2) }
        }
        return spots
    }
    /// Half the width of a holster. It is the same for every country, so where two are very close they are all a little smaller.
    static func holster(_ spots: [Spot], _ u: Double) -> Double { spots.reduce(7.2 * u) { min($0, $1.r - 0.5) } }
    /// How far a holster goes down from its opening, for each point of that.
    static let deep = 1.3

    private static func within(_ x: Double, _ y: Double, _ rings: [Outline]) -> Bool {
        var hit = false
        for r in rings {
            guard var b = r.last else { continue }
            for a in r { if (a.y > y) != (b.y > y), x < (b.x - a.x) * (y - a.y) / (b.y - a.y) + a.x { hit.toggle() }; b = a }
        }
        return hit
    }
    private static func away(_ x: Double, _ y: Double, _ rings: [Outline]) -> Double {
        var near = Double.infinity
        for r in rings {
            guard var b = r.last else { continue }
            for a in r {
                let dx = b.x - a.x, dy = b.y - a.y, l = dx * dx + dy * dy,
                    t = l > 0 ? min(max(((x - a.x) * dx + (y - a.y) * dy) / l, 0), 1) : 0
                let ox = x - a.x - dx * t, oy = y - a.y - dy * t
                near = min(near, ox * ox + oy * oy)
                b = a
            }
        }
        return near.squareRoot()
    }

    /// The country a flag held over a point would be planted in. Near a holster it is that one, and elsewhere it is the country underneath.
    /// Just missing a coast counts. One that has its flag already is never the answer, and nor is anything under it. `lands` has the
    /// outlines of each country, `done` those planted.
    static func aimed(_ spots: [Spot], _ lands: [String: [Outline]], _ done: Set<String>, _ fit: Fit, at p: CGPoint) -> String? {
        let px = Double(p.x), py = Double(p.y), left = spots.filter { !done.contains($0.code) }
        func off(_ s: Spot) -> Double { hypot(s.x - px, s.y - py) }
        if let near = left.first(where: { off($0) < $0.r }) { return near.code }
        let x = (px - fit.x) / fit.k, y = (py - fit.y) / fit.k
        if let on = spots.first(where: { within(x, y, lands[$0.code]!) }) { return done.contains(on.code) ? nil : on.code }
        var best: String?, least = 12.0
        for s in left {
            let d = min(away(x, y, lands[s.code]!) * fit.k, off(s) - s.r)
            if d < least { (best, least) = (s.code, d) }
        }
        return best
    }

    /// A name on as many lines as it needs to be no wider than `most`, broken where the lines come out most alike.
    static func lines(_ name: String, most: Double, wide: (String) -> Double) -> [String] {
        let words = name.components(separatedBy: " ")
        var n = 1
        while true {
            var best: [String] = [], least = Double.infinity
            func cut(_ from: Int, _ left: Int, _ sofar: [String]) {
                if left == 1 {
                    let all = sofar + [words[from...].joined(separator: " ")], w = all.map(wide).max()!
                    if w < least - 0.01 { (best, least) = (all, w) }
                } else if from + 1 <= words.count - left + 1 {
                    for i in from + 1...words.count - left + 1 { cut(i, left - 1, sofar + [words[from..<i].joined(separator: " ")]) }
                }
            }
            cut(0, n, [])
            if least <= most || n >= min(words.count, 3) { return best }
            n += 1
        }
    }

    /// A flag of `fw` by `fh`, on a pole whose foot is at x, y, and a name of `w` by `h`.
    struct Pin { let x, y, fw, fh, w, h: Double }
    /// Where they have gone.
    struct Way { let name, flag, pole: CGRect; var cost: Double }

    private static func over(_ a: CGRect, _ b: CGRect) -> Double {
        max(0, min(a.maxX, b.maxX) - max(a.minX, b.minX)) * max(0, min(a.maxY, b.maxY) - max(a.minY, b.minY))
    }
    /// What it costs to hide a holster.
    private static let hides = 120.0
    /// How tall a pole may be, and how much less it is liked.
    private static let poles = [(1.0, 0.0), (1.3, 3), (1.65, 5), (0.76, 4), (2, 7), (2.3, 9)]

    /// Puts the flags and the names where they keep out of each other's way and on the map. It is settled for the whole round at the
    /// start, so nothing moves as more are planted. `cup` is half the width of a holster.
    static func arranged(_ pins: [Pin], in size: CGSize, u: Double, cup: Double) -> [Way] {
        let tall = 32 * u, low = cup * deep + 1, side = cup + 2
        let room = CGRect(x: 3, y: 3, width: size.width - 6, height: size.height - 6)
        var ways = pins.map { p -> [Way] in
            poles.flatMap { k, less -> [Way] in
                let x = p.x, y = p.y, w = p.w, h = p.h, up = tall * k, top = y - up
                let flag = CGRect(x: x + u, y: top, width: p.fw, height: p.fh), pole = CGRect(x: x - u, y: top, width: 2 * u, height: up)
                let spots: [(Double, Double, Double)] = [
                    (x - w / 2, y + low, 0), (x - 8, y + low, 2), (x - w + 8, y + low, 2),
                    (x + side, y - h * 0.4, 4), (x - w - side, y - h * 0.4, 4),
                    (x + (p.fw - w) / 2, top - h - 3, 6), (x + p.fw + 6, top + (p.fh - h) / 2, 5), (x - w - 5, top + (p.fh - h) / 2, 5)
                ]
                return spots.map { lx, ly, l in
                    let name = CGRect(x: lx, y: ly, width: w, height: h)
                    var cost = less + l
                    for b in [flag, name] { let out = b.width * b.height - over(b, room); if out > 0.5 { cost += 40 + out } }
                    cost += over(name, flag) + over(name, pole)
                    return Way(name: name, flag: flag, pole: pole, cost: cost)
                }
            }
        }
        func spot(_ p: Pin) -> CGRect { CGRect(x: p.x - cup, y: p.y - cup / 2, width: 2 * cup, height: cup * (deep + 0.5)) }
        func clash(_ a: Way, _ b: Way) -> Double {
            var c = 0.0
            for (p, q, k) in [
                (a.flag, b.flag, 0.5), (a.name, b.name, 0.8), (a.name, b.flag, 0.6), (a.flag, b.name, 0.6), (a.name, b.pole, 1.5),
                (a.pole, b.name, 1.5)
            ] { let o = over(p, q); if o > 0 { c += 20 + o * k } }
            for (p, q) in [(a.flag, b.pole), (b.flag, a.pole)] where over(p, q) > 0 { c += 8 }
            return c
        }
        // Nor should one hide the holster of another, which may still be empty.
        let most = cup * cup * 0.35
        for i in ways.indices {
            for w in ways[i].indices {
                for (j, p) in pins.enumerated() where i != j {
                    for b in [ways[i][w].flag, ways[i][w].name] {
                        let o = over(b, spot(p))
                        ways[i][w].cost += o > most ? hides + o : o * 0.5
                    }
                }
            }
        }
        var now = ways.map { $0[0] }
        /// What a way costs beside everything but its own pin, i, and one other, j.
        func cost(_ w: Way, _ i: Int, _ j: Int = -1) -> Double {
            now.indices.reduce(w.cost) { $1 == i || $1 == j ? $0 : $0 + clash(w, now[$1]) }
        }
        for _ in 0..<12 {
            var moved = false
            for i in ways.indices {
                var best = now[i], least = cost(best, i)
                for w in ways[i] { let c = cost(w, i); if c < least - 0.001 { (best, least, moved) = (w, c, true) } }
                now[i] = best
            }
            // Two that are still in each other's way, or one that still hides a holster and another, may both have to give.
            for i in now.indices {
                for j in now.indices where !moved && j > i {
                    let both = clash(now[i], now[j])
                    guard both > 0 || max(now[i].cost, now[j].cost) >= hides else { continue }
                    let first = ways[i].map { cost($0, i, j) }, second = ways[j].map { cost($0, j, i) }
                    var least = cost(now[i], i, j) + cost(now[j], j, i) + both, best: (Way, Way)?
                    for (m, v) in ways[i].enumerated() {
                        for (n, w) in ways[j].enumerated() {
                            let c = first[m] + second[n]
                            if c < least - 0.001 { let all = c + clash(v, w); if all < least - 0.001 { (best, least) = ((v, w), all) } }
                        }
                    }
                    if let best { (now[i], now[j]) = best; moved = true }
                }
            }
            if !moved { break }
        }
        return now
    }
}
