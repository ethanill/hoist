// Reads Natural Earth's map of countries. Shared by build_map.swift, for the globe, and build_regions.swift, for Orienteering.
import Foundation

typealias Point = SIMD2<Double>  // longitude, latitude
extension Data {
    func number<T: FixedWidthInteger>(_ at: Int, _: T.Type) -> T {
        withUnsafeBytes { T(littleEndian: $0.loadUnaligned(fromByteOffset: at, as: T.self)) }
    }
    func double(_ at: Int) -> Double { Double(bitPattern: number(at, UInt64.self)) }
    func text(_ from: Int, _ count: Int) -> String {
        String(decoding: self[from..<from + count], as: UTF8.self).trimmingCharacters(in: .whitespaces.union(.init(charactersIn: "\0")))
    }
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
        all.append(
            (0..<parts).map { p in (starts[p]..<starts[p + 1]).map { Point(d.double(from + $0 * 16), d.double(from + $0 * 16 + 8)) } })
        at = c + size
    }
    return all
}

func box(_ r: [Point]) -> (low: Point, high: Point) {
    (Point(r.map(\.x).min()!, r.map(\.y).min()!), Point(r.map(\.x).max()!, r.map(\.y).max()!))
}
func area(_ r: [Point]) -> Double {
    // Degrees of longitude are shorter away from the equator.
    abs(zip(r, r.dropFirst()).reduce(0) { s, e in s + (e.1.x - e.0.x) * (sin(e.0.y * .pi / 180) + sin(e.1.y * .pi / 180)) / 2 }) * 180 / .pi
}
func inside(_ p: Point, _ r: [Point]) -> Bool {
    zip(r, r.dropFirst()).reduce(false) {
        $0 != (($1.0.y > p.y) != ($1.1.y > p.y) && p.x < ($1.1.x - $1.0.x) * (p.y - $1.0.y) / ($1.1.y - $1.0.y) + $1.0.x)
    }
}

/// Every outline, by the code of the country it belongs to, or by name for a land that has none. The map shows who holds what, and the
/// app's list of countries follows the United Nations. `path` is that of ne_50m_admin_0_countries, without .shp.
func readLands(_ path: String) -> [String: [[Point]]] {
    let rows = table(try! Data(contentsOf: URL(fileURLWithPath: path + ".dbf"))),
        shapes = outlines(try! Data(contentsOf: URL(fileURLWithPath: path + ".shp")))
    precondition(rows.count == shapes.count)
    var lands: [String: [[Point]]] = [:]
    for (row, shape) in zip(rows, shapes) {
        let code = row["ISO_A2_EH"]!, name = row["NAME"]!
        let whose =
            ["Somaliland": "so", "N. Cyprus": "cy", "Siachen Glacier": "in", "Hong Kong": "cn", "Macao": "cn"][name]
            ?? (code == "-99" ? name : code.lowercased())
        for r in shape {
            let b = box(r), crimea = whose == "ru" && b.low.x > 32 && b.high.x < 37 && b.low.y > 44 && b.high.y < 46.5
            lands[crimea ? "ua" : whose, default: []].append(r)
        }
    }

    // Morocco ends at the parallel of 27°40′ N, and the rest of its outline is Western Sahara. Both ends of the line are points of the
    // outline already.
    do {
        let i = lands["ma"]!.indices.max { area(lands["ma"]![$0]) < area(lands["ma"]![$1]) }!, r = lands["ma"]![i]
        func nearest(_ p: Point) -> Int { r.indices.min { ((r[$0] - p) * (r[$0] - p)).sum() < ((r[$1] - p) * (r[$1] - p)).sum() }! }
        let a = nearest(Point(-8.818, 27.6564)), b = nearest(Point(-13.176, 27.6557))
        precondition(a < b && abs(r[a].y - r[b].y) < 0.01, "Morocco is not drawn as it was")
        lands["ma"]![i] = Array(r[...a] + r[b...])
        lands["eh", default: []].append(Array(r[a...b]) + [r[a]])
    }
    return lands
}
