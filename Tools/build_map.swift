// Turns Natural Earth's map of countries into what the globe needs: how far every point is from the nearest coast and the nearest
// border, as grey pictures, and the middle of each country, for its figure to stand on. Run by build_map.sh.
// usage: build_map <path to ne_50m_admin_0_countries, without .shp> <folder to write to>
import CoreGraphics
import Foundation
import ImageIO

typealias Point = SIMD2<Double> // longitude, latitude
let args = CommandLine.arguments, out = URL(fileURLWithPath: args[2])

// MARK: Reading

extension Data {
    func number<T: FixedWidthInteger>(_ at: Int, _: T.Type) -> T { withUnsafeBytes { T(littleEndian: $0.loadUnaligned(fromByteOffset: at, as: T.self)) } }
    func double(_ at: Int) -> Double { Double(bitPattern: number(at, UInt64.self)) }
    func text(_ from: Int, _ count: Int) -> String { String(decoding: self[from..<from + count], as: UTF8.self).trimmingCharacters(in: .whitespaces.union(.init(charactersIn: "\0"))) }
}

/// The fields of each country, by name.
func table(_ d: Data) -> [[String: String]] {
    let count = Int(d.number(4, UInt32.self)), head = Int(d.number(8, UInt16.self)), size = Int(d.number(10, UInt16.self))
    var fields: [(String, Int)] = [], at = 32
    while d[at] != 13 { fields.append((d.text(at, 11), Int(d[at + 16]))); at += 32 }
    return (0..<count).map { i in
        var row: [String: String] = [:], at = head + i * size + 1
        for (name, n) in fields { row[name] = d.text(at, n); at += n }
        return row
    }
}

/// The outlines of each country. The first and last points of one are the same.
func outlines(_ d: Data) -> [[[Point]]] {
    var all: [[[Point]]] = [], at = 100
    while at < d.count {
        let size = Int(UInt32(bigEndian: d.number(at + 4, UInt32.self).littleEndian)) * 2, c = at + 8
        let parts = Int(d.number(c + 36, UInt32.self)), points = Int(d.number(c + 40, UInt32.self)), from = c + 44 + parts * 4
        let starts = (0..<parts).map { Int(d.number(c + 44 + $0 * 4, UInt32.self)) } + [points]
        all.append((0..<parts).map { p in (starts[p]..<starts[p + 1]).map { Point(d.double(from + $0 * 16), d.double(from + $0 * 16 + 8)) } })
        at = c + size
    }
    return all
}

let rows = table(try! Data(contentsOf: URL(fileURLWithPath: args[1] + ".dbf"))), shapes = outlines(try! Data(contentsOf: URL(fileURLWithPath: args[1] + ".shp")))
precondition(rows.count == shapes.count)

func box(_ r: [Point]) -> (low: Point, high: Point) { (Point(r.map(\.x).min()!, r.map(\.y).min()!), Point(r.map(\.x).max()!, r.map(\.y).max()!)) }

/// Whose each outline is. The map shows who holds what, and the app's list of countries follows the United Nations.
var lands: [String: [[Point]]] = [:]
for (row, shape) in zip(rows, shapes) {
    let code = row["ISO_A2_EH"]!, name = row["NAME"]!
    let whose = ["Somaliland": "so", "N. Cyprus": "cy", "Siachen Glacier": "in", "Hong Kong": "cn", "Macao": "cn"][name] ?? (code == "-99" ? name : code.lowercased())
    for r in shape {
        let b = box(r), crimea = whose == "ru" && b.low.x > 32 && b.high.x < 37 && b.low.y > 44 && b.high.y < 46.5
        lands[crimea ? "ua" : whose, default: []].append(r)
    }
}

// Morocco ends at the parallel of 27°40′ N, and the rest of its outline is Western Sahara. Both ends of the line are points of the outline already.
do {
    let i = lands["ma"]!.indices.max { area(lands["ma"]![$0]) < area(lands["ma"]![$1]) }!, r = lands["ma"]![i]
    func nearest(_ p: Point) -> Int { r.indices.min { ((r[$0] - p) * (r[$0] - p)).sum() < ((r[$1] - p) * (r[$1] - p)).sum() }! }
    let a = nearest(Point(-8.818, 27.6564)), b = nearest(Point(-13.176, 27.6557))
    precondition(a < b && abs(r[a].y - r[b].y) < 0.01, "Morocco is not drawn as it was")
    lands["ma"]![i] = Array(r[...a] + r[b...])
    lands["eh", default: []].append(Array(r[a...b]) + [r[a]])
}

// MARK: Coasts and borders

struct Edge: Hashable {
    let a, b: SIMD2<Int32>
    init(_ p: Point, _ q: Point) {
        func whole(_ p: Point) -> SIMD2<Int32> { SIMD2(Int32((p.x * 1e5).rounded()), Int32((p.y * 1e5).rounded())) }
        let (p, q) = (whole(p), whole(q)), first = p.x != q.x ? p.x < q.x : p.y < q.y
        (a, b) = first ? (p, q) : (q, p)
    }
    var ends: (Point, Point) { (Point(Double(a.x), Double(a.y)) / 1e5, Point(Double(b.x), Double(b.y)) / 1e5) }
}
var owners: [Edge: [String]] = [:]
for (code, land) in lands { for r in land { for (p, q) in zip(r, r.dropFirst()) where p != q { owners[Edge(p, q), default: []].append(code) } } }
/// The map is cut where the day changes and at the pole. Those cuts are not coasts.
func cut(_ e: Edge) -> Bool { let (p, q) = e.ends; return (abs(p.x) > 179.99 && abs(q.x) > 179.99) || (p.y < -89.9 && q.y < -89.9) }
let coasts = owners.filter { $0.value.count == 1 && !cut($0.key) }.map(\.key.ends), borders = owners.filter { Set($0.value).count > 1 }

// MARK: The middles

func area(_ r: [Point]) -> Double {
    // Degrees of longitude are shorter away from the equator.
    abs(zip(r, r.dropFirst()).reduce(0) { s, e in s + (e.1.x - e.0.x) * (sin(e.0.y * .pi / 180) + sin(e.1.y * .pi / 180)) / 2 }) * 180 / .pi
}
func inside(_ p: Point, _ r: [Point]) -> Bool {
    zip(r, r.dropFirst()).reduce(false) { $0 != (($1.0.y > p.y) != ($1.1.y > p.y) && p.x < ($1.1.x - $1.0.x) * (p.y - $1.0.y) / ($1.1.y - $1.0.y) + $1.0.x) }
}
/// How far `p` is from a line between two points, in degrees.
func away(_ p: Point, _ a: Point, _ b: Point, _ squash: Double) -> Double {
    let s = Point(squash, 1), d = (b - a) * s, v = (p - a) * s, l = (d * d).sum(), t = l > 0 ? min(max((d * v).sum() / l, 0), 1) : 0, g = v - d * t
    return (g * g).sum().squareRoot()
}
/// The point that looks like the middle of an outline: far from its edges, without straying from where its weight is.
func middle(_ r: [Point]) -> Point {
    let b = box(r), squash = cos((b.low.y + b.high.y) / 2 * .pi / 180), size = b.high - b.low
    var weight = Point.zero, sum = 0.0
    for (p, q) in zip(r, r.dropFirst()) { let k = p.x * q.y - q.x * p.y; weight += (p + q) * k; sum += k }
    let centre = abs(sum) > 1e-9 ? weight / (3 * sum) : (b.low + b.high) / 2
    func edge(_ p: Point) -> Double { inside(p, r) ? zip(r, r.dropFirst()).reduce(1e9) { min($0, away(p, $1.0, $1.1, squash)) } : -1e9 }
    let grid = (0...24).flatMap { i in (0...24).map { b.low + size * Point(Double(i), Double($0)) / 24 } }, enough = 0.45 * max(grid.map(edge).max()!, 0)
    func score(_ p: Point) -> Double { let off = (p - centre) * Point(squash, 1); return min(edge(p), enough) - 0.5 * (off * off).sum().squareRoot() }
    var best = centre, most = score(centre), step = size / 24
    for p in grid { let s = score(p); if s > most { (best, most) = (p, s) } }
    for _ in 0..<5 {
        step /= 2
        let from = best
        for i in -2...2 { for j in -2...2 { let p = from + step * Point(Double(i), Double(j)), s = score(p); if s > most { (best, most) = (p, s) } } }
    }
    return best
}

let source = "Tools/globe/places.txt", lines = try! String(contentsOfFile: source, encoding: .utf8).split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
var stands: [(code: String, at: Point, size: Double)] = []
var told: [String] = []
let placed = lines.map { l -> String in
    var p = l.split(separator: " ").map(String.init)
    guard !l.hasPrefix("#"), p.count > 3, let land = lands[p[0]] else { precondition(l.isEmpty || l.hasPrefix("#"), "no land for \(l)"); return l }
    let was = Point(Double(p[2])!, Double(p[1])!), sizes = land.map(area), all = sizes.reduce(0, +), largest = sizes.indices.max { sizes[$0] < sizes[$1] }!
    // Kiribati opens the show, so its place is chosen.
    if p[0] == "ki" { stands.append((p[0], was, all)); return l }
    let home = land.indices.min { a, b in
        func near(_ i: Int) -> Double { inside(was, land[i]) ? 0 : zip(land[i], land[i].dropFirst()).reduce(1e9) { min($0, away(was, $1.0, $1.1, cos(was.y * .pi / 180))) } }
        return near(a) < near(b)
    }!
    let at: Point
    if sizes[largest] > 0.55 * all { at = middle(land[largest]) }
    else if sizes[home] > 0.35 * all { at = middle(land[home]) }
    else {
        // A scatter of islands: the middle of them all, counting across the day line if need be.
        let far = land.contains { box($0).high.x > 170 } && land.contains { box($0).low.x < -170 }
        let sum = zip(land, sizes).reduce(Point.zero) { s, r in var m = middle(r.0); if far, m.x < 0 { m.x += 360 }; return s + m * r.1 }
        at = Point((sum.x / all + 540).truncatingRemainder(dividingBy: 360) - 180, sum.y / all)
    }
    stands.append((p[0], at, all))
    let d = (at - was) * Point(cos(was.y * .pi / 180), 1), moved = (d * d).sum().squareRoot()
    if moved > 6 { told.append("\(p[0]) \(Int(moved.rounded()))°") }
    (p[1], p[2]) = (String(format: "%.1f", at.y), String(format: "%.1f", at.x))
    return p.joined(separator: " ")
}
try! placed.joined(separator: "\n").write(toFile: source, atomically: true, encoding: .utf8)

// MARK: The pictures

// A coast has more to show close up than a border has.
var W = 4096, H = 2048
var per: Double { Double(W) / 360 }
/// For every point, how far it is from the nearest of some lines, in degrees, up to `most`.
func distances(_ edges: [(Point, Point)], most: Double) -> [Float] {
    var far = [Float](repeating: Float(most), count: W * H)
    for (a, b) in edges {
        let low = min(a.y, b.y) - most, high = max(a.y, b.y) + most
        for y in max(0, Int((90 - high) * per))...min(H - 1, Int((90 - low) * per) + 1) {
            let lat = 90 - (Double(y) + 0.5) / per, squash = max(cos(lat * .pi / 180), 0.02), wide = most / squash
            for x in Int(((min(a.x, b.x) - wide + 180) * per).rounded(.down))...Int(((max(a.x, b.x) + wide + 180) * per).rounded(.up)) {
                let lon = (Double(x) + 0.5) / per - 180, d = Float(away(Point(lon, lat), a, b, squash)), i = y * W + ((x % W) + W) % W
                if d < far[i] { far[i] = d }
            }
        }
    }
    return far
}
func write(_ px: [UInt8], _ name: String) {
    var px = px
    let image = px.withUnsafeMutableBytes { CGContext(data: $0.baseAddress, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)!.makeImage()! }
    let d = CGImageDestinationCreateWithURL(out.appendingPathComponent(name) as CFURL, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(d, image, nil)
    CGImageDestinationFinalize(d)
}

/// Which land each point is on, counted from 1. 0 is the sea.
let names = lands.keys.sorted()
precondition(names.count < 255)
func raster() -> [UInt8] {
    var ground = [UInt8](repeating: 0, count: W * H)
    ground.withUnsafeMutableBytes { bytes in
        let c = CGContext(data: bytes.baseAddress, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)!
        c.setShouldAntialias(false)
        for (i, land) in names.enumerated().map({ ($0 + 1, lands[$1]!) }) {
            c.setFillColor(gray: Double(i) / 255, alpha: 1)
            c.beginPath()
            for r in land { c.addLines(between: r.map { CGPoint(x: ($0.x + 180) * per, y: ($0.y + 90) * per) }); c.closePath() }
            c.fillPath(using: .evenOdd)
        }
    }
    return ground
}
var ground = raster()
// Half grey is the coast, white is well inland and black is out at sea. The smallest countries get an island that can be seen.
let reach = 1.2, islet = 0.2
var coast = distances(coasts, most: reach).enumerated().map { i, d in ground[i] > 0 ? d : -d }
for s in stands where s.size < 0.15 {
    let y0 = Int((90 - s.at.y) * per), x0 = Int((s.at.x + 180) * per), squash = cos(s.at.y * .pi / 180), n = Int(per * (islet + reach)) + 1
    for y in y0 - n...y0 + n { for x in x0 - Int(Double(n) / squash) - 1...x0 + Int(Double(n) / squash) + 1 where y >= 0 && y < H {
        let d = Point((Double(x) + 0.5) / per - 180 - s.at.x, 90 - (Double(y) + 0.5) / per - s.at.y) * Point(squash, 1), i = y * W + ((x % W) + W) % W
        coast[i] = max(coast[i], Float(islet - (d * d).sum().squareRoot()))
    } }
}
// Well away from the coast a rougher measure will do, which makes the picture smaller.
write(coast.map { d in let v = min(max(Double(d) / reach, -1), 1) * 127, step = abs(d) > 0.35 ? 4.0 : 1; return UInt8(min((v / step).rounded() * step + 128, 255)) }, "land.png")

// Borders. The lands are painted in four colours, numbered 0 to 3, so that no two that touch share one. Each picture is for one half of
// that number: light where it is 1 and dark where it is 0, so half grey runs exactly along the borders between the two, however closely
// you look. Between them the two pictures have every border.
var beside: [String: Set<String>] = [:]
for o in borders.values { for a in o { for b in o where a != b { beside[a, default: []].insert(b) } } }
var colour: [String: Int] = [:]
func paint(_ left: Set<String>) -> Bool {
    // Whoever has the least choice goes first.
    func choice(_ c: String) -> [Int] { let used = Set((beside[c] ?? []).compactMap { colour[$0] }); return (0..<4).filter { !used.contains($0) } }
    guard let next = left.min(by: { a, b in let (p, q) = (choice(a).count, choice(b).count); return p != q ? p < q : (beside[a]!.count, a) > (beside[b]!.count, b) }) else { return true }
    for k in choice(next) { colour[next] = k; if paint(left.subtracting([next])) { return true } }
    colour[next] = nil
    return false
}
precondition(paint(Set(beside.keys)), "four colours were not enough")
(W, H) = (3072, 1536)
ground = raster()
// Just off the coast counts as the land it is beside, or a border would fray where it meets the sea.
for _ in 0..<4 {
    let was = ground
    for y in 1..<H - 1 { for x in 0..<W where was[y * W + x] == 0 {
        ground[y * W + x] = [y * W + (x + 1) % W, y * W + (x + W - 1) % W, (y + 1) * W + x, (y - 1) * W + x].map { was[$0] }.max()!
    } }
}
let brink = 0.35
for (bit, name) in [(1, "border-a"), (2, "border-b")] {
    let lines = borders.filter { Set($0.value.map { colour[$0]! & bit }).count > 1 }.map(\.key.ends)
    write(distances(lines, most: brink).enumerated().map { i, d in
        let one = ground[i] > 0 && (colour[names[Int(ground[i]) - 1]] ?? 0) & bit > 0
        return UInt8((Double(one ? d : -d) / brink * 127 + 128).rounded())
    }, name + ".png")
}
print("\(lands.count) lands, \(coasts.count) lengths of coast, \(borders.count) of border. Moved more than 6°: \(told.joined(separator: ", "))")
