// Draws the maps of Orienteering from Natural Earth's map of countries, as Tools/regions.txt asks for them. Run by build_regions.sh.
// usage: build_regions <path to ne_50m_admin_0_countries, without .shp> <regions.txt> <flags.json> <folder to write to> <sea.png>
import CoreGraphics
import Foundation
import ImageIO

let args = CommandLine.arguments, lands = readLands(args[1]), out = URL(fileURLWithPath: args[4])
let countries = Set(
    (try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: args[3]))) as! [[String: Any]]).map {
        $0["code"] as! String
    })

/// The longer side of the part of a map that is always in view. Everything on it is in whole numbers.
let FULL = 2000.0
/// A small map, for the list of regions, and how many whole numbers there are to each step across it.
let TILE = (w: 260.0, h: 180.0), FINE = 4.0

// MARK: The globe laid flat

/// Lambert's equal-area projection, seen from over `centre`, so that countries keep their sizes.
struct Flat {
    let centre: Point
    func callAsFunction(_ p: Point) -> Point? {
        let k = Double.pi / 180, l = (p.x - centre.x) * k, a = p.y * k, b = centre.y * k, c = sin(b) * sin(a) + cos(b) * cos(a) * cos(l)
        guard c > -0.3 else { return nil }  // round the back
        let s = (2 / (1 + c)).squareRoot()
        return Point(s * cos(a) * sin(l), -s * (cos(b) * sin(a) - sin(b) * cos(a) * cos(l)))
    }
}
/// A long straight side is a curve once it is laid flat.
func eased(_ r: [Point]) -> [Point] {
    var all = [r[0]]
    for (a, b) in zip(r, r.dropFirst()) {
        let d = b - a, n = max(1, Int(max(abs(d.x), abs(d.y)).rounded(.up)))
        for i in 1...n { all.append(i == n ? b : a + d * Double(i) / Double(n)) }
    }
    return all
}

// MARK: Fewer points

struct Spot: Hashable { let x, y: Int32; init(_ p: Point) { x = Int32((p.x * 1e4).rounded()); y = Int32((p.y * 1e4).rounded()) } }
/// Every point that a line passes on the way to more than two others, which is where countries meet. Neighbours have to keep the same
/// border.
let corners: Set<Spot> = {
    var beside: [Spot: Set<Spot>] = [:]
    for r in lands.values.joined() {
        let s = eased(r).map(Spot.init);
        for (a, b) in zip(s, s.dropFirst()) where a != b { beside[a, default: []].insert(b); beside[b, default: []].insert(a) }
    }
    return Set(beside.filter { $0.value.count > 2 }.keys)
}()
func fewer(_ p: ArraySlice<(at: Point, spot: Spot)>, _ slack: Double) -> [Point] {
    guard p.count > 2, let a = p.first?.at, let b = p.last?.at else { return p.map(\.at) }
    let d = b - a, l = (d * d).sum()
    func off(_ q: Point) -> Double { let t = l > 0 ? min(max((d * (q - a)).sum() / l, 0), 1) : 0, g = q - a - d * t; return (g * g).sum() }
    let far = p.indices.dropFirst().dropLast().max { off(p[$0].at) < off(p[$1].at) }!
    if off(p[far].at) < slack * slack { return [a, b] }
    return fewer(p[p.startIndex...far], slack).dropLast() + fewer(p[far..<p.endIndex], slack)
}
/// An outline with its lesser bends left out, but always the same ones on both sides of a border.
func simpler(_ r: [(at: Point, spot: Spot)], _ slack: Double) -> [Point] {
    let open = Array(r.dropLast())
    // Start at a corner. An island has none, so it starts at one end of itself.
    let start =
        open.indices.filter { corners.contains(open[$0].spot) }.first ?? open.indices.min {
            (open[$0].at.x, open[$0].at.y) < (open[$1].at.x, open[$1].at.y)
        }!
    let turned = Array(open[start...] + open[..<start]) + [open[start]]
    var cuts = turned.indices.filter { $0 == 0 || $0 == turned.count - 1 || corners.contains(turned[$0].spot) }
    if cuts.count == 2 {  // the far side of an island, or it would shrink to nothing
        cuts.insert(
            turned.indices.max {
                let a = turned[$0].at - turned[0].at, b = turned[$1].at - turned[0].at; return (a * a).sum() < (b * b).sum()
            }!, at: 1)
    }
    var all: [Point] = []
    for (i, j) in zip(cuts, cuts.dropFirst()) where j > i {
        let part = Array(turned[i...j]), a = part.first!.spot, b = part.last!.spot
        // From the same end whichever way round the country goes.
        let back =
            (a.x, a.y) == (b.x, b.y)
            ? (part[1].spot.x, part[1].spot.y) > (part[part.count - 2].spot.x, part[part.count - 2].spot.y) : (a.x, a.y) > (b.x, b.y)
        let less = back ? fewer(ArraySlice(part.reversed()), slack).reversed() : fewer(ArraySlice(part), slack)
        all += less.dropLast()
    }
    return all
}

// MARK: Within the map

struct Frame { var low, high: Point; var size: Point { high - low } }
/// Cuts an outline off at the edges of the map.
func cropped(_ r: [Point], _ f: Frame) -> [Point] {
    var r = r
    for side in 0..<4 {
        func `in`(_ p: Point) -> Bool { [p.x >= f.low.x, p.x <= f.high.x, p.y >= f.low.y, p.y <= f.high.y][side] }
        func meet(_ a: Point, _ b: Point) -> Point {
            if side < 2 { let x = side == 0 ? f.low.x : f.high.x; return Point(x, a.y + (b.y - a.y) * (x - a.x) / (b.x - a.x)) }
            let y = side == 2 ? f.low.y : f.high.y; return Point(a.x + (b.x - a.x) * (y - a.y) / (b.y - a.y), y)
        }
        var kept: [Point] = []
        for i in r.indices {
            let a = r[(i + r.count - 1) % r.count], b = r[i]; if `in`(a) != `in`(b) { kept.append(meet(a, b)) };
            if `in`(b) { kept.append(b) }
        }
        r = kept
        if r.isEmpty { return r }
    }
    return r
}
func extent(_ r: [Point]) -> Double { abs((r + [r[0]]).adjacent.reduce(0) { $0 + $1.0.x * $1.1.y - $1.1.x * $1.0.y } / 2) }
extension Array { var adjacent: [(Element, Element)] { Array<(Element, Element)>(zip(self, dropFirst())) } }

/// The point that looks like the middle: far from the edges, without straying from where its weight is.
func middle(_ r: [Point]) -> Point {
    let closed = r + [r[0]], b = box(r), size = b.high - b.low
    var weight = Point.zero, sum = 0.0
    for (p, q) in closed.adjacent { let k = p.x * q.y - q.x * p.y; weight += (p + q) * k; sum += k }
    let centre = abs(sum) > 1e-9 ? weight / (3 * sum) : (b.low + b.high) / 2
    func edge(_ p: Point) -> Double {
        inside(p, closed)
            ? closed.adjacent.reduce(1e9) { n, s in
                let d = s.1 - s.0, l = (d * d).sum(), t = l > 0 ? min(max((d * (p - s.0)).sum() / l, 0), 1) : 0, g = p - s.0 - d * t;
                return min(n, (g * g).sum().squareRoot())
            } : -1e9
    }
    let grid = (0...24).flatMap { i in (0...24).map { b.low + size * Point(Double(i), Double($0)) / 24 } },
        enough = 0.45 * max(grid.map(edge).max()!, 0)
    func score(_ p: Point) -> Double { let off = p - centre; return min(edge(p), enough) - 0.5 * (off * off).sum().squareRoot() }
    return ([centre] + grid).max { score($0) < score($1) }!
}

/// As the letters of a path, in whole numbers.
func drawn(_ rings: [[Point]]) -> String {
    rings.compactMap { r -> String? in
        var p: [(Int, Int)] = []
        for q in r { let n = (Int(q.x.rounded()), Int(q.y.rounded())); if p.last.map({ $0 != n }) ?? true { p.append(n) } }
        guard p.count > 2 else { return nil }
        return "M\(p[0].0) \(p[0].1)L"
            + p.dropFirst().map { "\($0.0) \($0.1)" }.joined(separator: " ").replacingOccurrences(of: " -", with: "-") + "Z"
    }.joined()
}

// MARK: The maps

struct Region { let id, name: String; let west, south, east, north: Double; let codes: [String]; let placed: [String: Point] }
let regions = try! String(contentsOfFile: args[2], encoding: .utf8).split(separator: "\n").filter { !$0.hasPrefix("#") }.map {
    line -> Region in
    let f = line.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) },
        n = f[2].split(separator: " ").map { Double($0)! }
    precondition(f.count == 5 && n.count == 4, "cannot read: \(line)")
    let hand = f[4].split(separator: " ").map(String.init), codes = f[3].split(separator: " ").map(String.init)
    for c in codes { precondition(countries.contains(c) && lands[c] != nil, "\(f[0]): no country \(c)") }
    precondition(Set(codes).count == codes.count && codes.count >= 10, "\(f[0]) needs ten countries, each once")
    return Region(
        id: f[0], name: f[1], west: n[0], south: n[1], east: n[2] < n[0] ? n[2] + 360 : n[2], north: n[3], codes: codes,
        placed: Dictionary(
            uniqueKeysWithValues: stride(from: 0, to: hand.count, by: 3).map {
                (hand[$0], Point(Double(hand[$0 + 2])!, Double(hand[$0 + 1])!))
            }))
}
let missing = countries.subtracting(regions.flatMap(\.codes))
precondition(missing.isEmpty, "in no region: \(missing.sorted())")

func json(_ o: Any, _ name: String) {
    try! JSONSerialization.data(withJSONObject: o, options: [.sortedKeys, .withoutEscapingSlashes]).write(
        to: out.appendingPathComponent(name))
}
var list: [[String: Any]] = [], tiles: [String: Any] = [:]
for g in regions {
    let flat = Flat(centre: Point((g.west + g.east) / 2, (g.south + g.north) / 2))
    /// Outlines laid flat. One that goes round the back of the globe is left out.
    let laid = lands.mapValues {
        $0.compactMap { r -> [(at: Point, spot: Spot)]? in
            var line: [(at: Point, spot: Spot)] = []
            for p in eased(r) { guard let q = flat(p) else { return nil }; line.append((q, Spot(p))) }
            return line
        }
    }
    // What has to be in view: every point of its countries that is inside the four lines.
    var low = Point(repeating: 1e9), high = Point(repeating: -1e9)
    for r in g.codes.flatMap({ lands[$0]! }) {
        for p in eased(r) {
            let x = p.x < g.west ? p.x + 360 : p.x
            guard x >= g.west, x <= g.east, p.y >= g.south, p.y <= g.north, let q = flat(p) else { continue }
            low = pointwiseMin(low, q); high = pointwiseMax(high, q)
        }
    }
    // A flag needs room to fly, up and to the right of where it stands.
    for c in g.codes {
        let seen = laid[c]!.map { cropped($0.map(\.at), Frame(low: low, high: high)) }.filter { !$0.isEmpty }.max {
            extent($0) < extent($1)
        }
        guard let at = g.placed[c].flatMap({ flat($0) }) ?? seen.map(middle) else { continue }
        high.x = max(high.x, at.x + 0.09 * (high - low).x)
        low.y = min(low.y, at.y - 0.05 * (high - low).y)
    }
    let k = FULL / max((high - low).x, (high - low).y), size = (high - low) * k
    func put(_ p: Point) -> Point { (p - low) * k }
    // A window may be much wider or taller than that.
    let around = Point(max(size.x, size.y * 2.6), max(size.y, size.x * 2)), view = Frame(low: .zero, high: size),
        all = Frame(low: (size - around) / 2, high: (size + around) / 2)
    func outline(_ code: String, _ f: Frame, slack: Double, zoom: Double = 1) -> [[Point]] {
        laid[code]!.map { cropped(simpler($0.map { ((put($0.at)), $0.spot) }, slack), f) }.filter { !$0.isEmpty }
    }
    var mine: [String: Any] = [:]
    for c in g.codes {
        let seen = outline(c, view, slack: 1).max { extent($0) < extent($1) }
        guard let seen else { fatalError("\(g.id): \(c) is not in view") }
        let at = g.placed[c].map { put(flat($0)!) } ?? middle(seen)
        // One too small to be drawn at all is a speck.
        let d = drawn(outline(c, all, slack: 1)),
            speck = drawn([[at + Point(0, -7), at + Point(7, 0), at + Point(0, 7), at + Point(-7, 0)]])
        mine[c] =
            [
                "at": [Int(at.x.rounded()), Int(at.y.rounded())], "size": Int(extent(seen).squareRoot().rounded()),
                "d": d.isEmpty ? speck : d
            ] as [String: Any]
    }
    let rest = lands.keys.filter { !g.codes.contains($0) }.sorted()
    json(
        [
            "id": g.id, "w": Int(size.x.rounded()), "h": Int(size.y.rounded()), "lands": mine,
            "rest": rest.map { drawn(outline($0, all, slack: 1)) }.filter { !$0.isEmpty }
        ] as [String: Any], g.id + ".json")

    // The same, small.
    let s = min((TILE.w - 16) / size.x, (TILE.h - 16) / size.y), half = Point(TILE.w, TILE.h) / 2 / s,
        tile = Frame(low: size / 2 - half, high: size / 2 + half)
    func small(_ codes: [String]) -> String {
        drawn(
            codes.flatMap { c in
                outline(c, tile, slack: 0.6 / s).map { $0.map { ($0 - tile.low) * s * FINE } }.filter { extent($0) > 3 * FINE * FINE }
            })
    }
    let dots = g.codes.compactMap { c -> [Int]? in
        let m = mine[c] as! [String: Any], at = m["at"] as! [Int]
        guard Double(m["size"] as! Int) * s < 7 else { return nil }
        let p = (Point(Double(at[0]), Double(at[1])) - tile.low) * s * FINE
        return [Int(p.x.rounded()), Int(p.y.rounded())]
    }
    list.append(["id": g.id, "name": g.name, "codes": g.codes])
    tiles[g.id] = ["land": g.codes.map { small([$0]) }.filter { !$0.isEmpty }, "rest": small(rest), "dots": dots] as [String: Any]
}
json(list, "regions.json")
json(["w": Int(TILE.w * FINE), "h": Int(TILE.h * FINE), "maps": tiles] as [String: Any], "tiles.json")

// MARK: The sea

// Long dry strokes of a brush, very faint, on a square that repeats without a seam. Only how dark each point is matters, as it is coloured
// later.
let side = 512, wide = Double(side)
var rng: UInt64 = 7
func chance() -> Double { rng = rng &* 6364136223846793005 &+ 1442695040888963407; return Double(rng >> 33) / Double(1 << 31) }
let c = CGContext(
    data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4, space: CGColorSpaceCreateDeviceRGB(),
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
c.setLineCap(.round)
for _ in 0..<620 {
    let x = chance() * wide, y = chance() * wide, long = 40 + pow(chance(), 2) * 260, thick = 0.5 + pow(chance(), 3) * 2.6,
        bend = (chance() - 0.5) * 5, dark = 0.05 + pow(chance(), 2) * 0.32
    c.setLineWidth(thick)
    // It fades in and out along its length.
    for i in 0..<12 {
        let a = Double(i) / 12, b = Double(i + 1) / 12, fade = sin((a + b) / 2 * .pi)
        guard chance() > 0.12 else { continue }  // where the brush ran dry
        c.setStrokeColor(red: 0, green: 0, blue: 0, alpha: dark * fade)
        for dx in [-wide, 0, wide] {
            for dy in [-wide, 0, wide] {
                c.move(to: CGPoint(x: x + a * long + dx, y: y + sin(a * .pi) * bend + dy))
                c.addLine(to: CGPoint(x: x + b * long + dx, y: y + sin(b * .pi) * bend + dy))
                c.strokePath()
            }
        }
    }
}
let png = CGImageDestinationCreateWithURL(URL(fileURLWithPath: args[5]) as CFURL, "public.png" as CFString, 1, nil)!
CGImageDestinationAddImage(png, c.makeImage()!, nil)
CGImageDestinationFinalize(png)
print("\(regions.count) maps of \(countries.count) countries")
