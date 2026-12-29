// Finishes the flag data on a Mac: checks rendering, splits field from emblem,
// finds paintable regions, writes art JSON and thumbnails.
//
// build: see Tools/build_art.sh
// usage: build_art <raw-json-dir> <svg-dir> <overrides.json> <art-out> <thumb-out> <report-dir>
import AppKit

let args = CommandLine.arguments
let rawDir = args[1], svgDir = args[2], overridesPath = args[3], artOut = args[4], thumbOut = args[5], report = args[6]
let fm = FileManager.default
for d in [artOut, thumbOut, report] { try! fm.createDirectory(atPath: d, withIntermediateDirectories: true) }
let srgb = CGColorSpace(name: CGColorSpace.sRGB)!

/// "emblem": "none" | [x0,y0,x1,y1] in 0...1 (only shapes centred inside count) | {"paths":[...]} exact indexes.
/// "split": shapes to break into their subpaths; "replace": swap a shape for others. The keys below use indexes after these two.
/// "recolor": new fills; "knockout": [[disc, shape]] cuts an overlay disc out of a shape, so crescents are truly see-through.
/// "exclude": shapes that belong to the field after all. "motif": the part of the emblem the generator borrows.
/// "lock": true keeps the emblem out of the colouring game; "skip" does so for single shapes, "lockSmall" for small field shapes.
/// "paint": shapes that are always their own colouring area. "minArea": field shapes smaller than this are grouped by colour.
let overrides = try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: overridesPath))) as! [String: [String: Any]]

func context(_ w: Int, _ h: Int, aa: Bool = true) -> CGContext {
    let c = CGContext(
        data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: srgb,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.setShouldAntialias(aa)
    c.interpolationQuality = .high
    return c
}

func flip(_ c: CGContext, _ art: FlagArt) {
    c.translateBy(x: 0, y: CGFloat(c.height))
    c.scaleBy(x: CGFloat(c.width) / art.width, y: -CGFloat(c.height) / art.height)
}

func pixels(_ c: CGContext) -> UnsafeBufferPointer<UInt8> {
    UnsafeBufferPointer(start: c.data!.assumingMemoryBound(to: UInt8.self), count: c.bytesPerRow * c.height)
}

func write(_ c: CGContext, _ path: String) {
    let rep = NSBitmapImageRep(cgImage: c.makeImage()!)
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}

struct Stat { var count = 0, x0 = Int.max, y0 = Int.max, x1 = -1, y1 = -1 }

func visibility(_ d: FlagDrawing) -> (stats: [Stat], w: Int, h: Int) {
    let h = 600, w = Int((600 * d.art.aspect).rounded())
    let c = context(w, h, aa: false)
    flip(c, d.art)
    for i in d.paths.indices {
        let s = d.art.paths[i], id = i + 1
        let col = RGB(Double(id >> 16 & 255) / 255, Double(id >> 8 & 255) / 255, Double(id & 255) / 255).cgColor()
        c.saveGState()
        d.applyClips(of: i, in: c)
        if s.f != nil { c.addPath(d.paths[i]); c.setFillColor(col); c.fillPath(using: s.eo == nil ? .winding : .evenOdd) }
        if s.s != nil { d.configureStroke(s, in: c); c.addPath(d.paths[i]); c.setStrokeColor(col); c.strokePath() }
        c.restoreGState()
    }
    var st = [Stat](repeating: Stat(), count: d.paths.count)
    let px = pixels(c)
    for y in 0..<h {
        for x in 0..<w {
            let o = y * c.bytesPerRow + x * 4
            guard px[o + 3] == 255 else { continue }
            let id = Int(px[o]) << 16 | Int(px[o + 1]) << 8 | Int(px[o + 2])
            guard id > 0, id <= st.count else { continue }
            st[id - 1].count += 1
            st[id - 1].x0 = min(st[id - 1].x0, x); st[id - 1].x1 = max(st[id - 1].x1, x)
            st[id - 1].y0 = min(st[id - 1].y0, y); st[id - 1].y1 = max(st[id - 1].y1, y)
        }
    }
    return (st, w, h)
}

func encode(_ p: CGPath) -> String {
    var out = "", last = CGPoint.zero
    func n(_ v: CGFloat) -> String {
        let r = (Double(v) * 100).rounded() / 100
        return r == r.rounded() ? String(Int(r)) : String(r)
    }
    func t(_ ps: CGPoint...) -> String { ps.map { n($0.x) + " " + n($0.y) }.joined(separator: " ") }
    p.applyWithBlock { e in
        let q = e.pointee.points
        switch e.pointee.type {
        case .moveToPoint: out += "M" + t(q[0]); last = q[0]
        case .addLineToPoint: out += "L" + t(q[0]); last = q[0]
        case .addQuadCurveToPoint:
            let a = CGPoint(x: last.x + 2 / 3 * (q[0].x - last.x), y: last.y + 2 / 3 * (q[0].y - last.y))
            let b = CGPoint(x: q[1].x + 2 / 3 * (q[0].x - q[1].x), y: q[1].y + 2 / 3 * (q[0].y - q[1].y))
            out += "C" + t(a, b, q[1]); last = q[1]
        case .addCurveToPoint: out += "C" + t(q[0], q[1], q[2]); last = q[2]
        case .closeSubpath: out += "Z"
        @unknown default: break
        }
    }
    return out
}

/// Applies the shape edits from overrides.json to the raw document.
func edit(_ doc: [String: Any], _ o: [String: Any]) -> [String: Any] {
    var shapes: [[String: Any]] = []
    let split = Set(o["split"] as? [Int] ?? []), replace = o["replace"] as? [String: [[String: Any]]] ?? [:]
    for (i, s) in (doc["paths"] as! [[String: Any]]).enumerated() {
        if let r = replace[String(i)] {
            shapes += r
        } else if split.contains(i) {
            for sub in CGPath.flag(s["d"] as! String).subpaths { var c = s; c["d"] = encode(sub); shapes.append(c) }
        } else {
            shapes.append(s)
        }
    }
    for (i, c) in o["recolor"] as? [String: String] ?? [:] { shapes[Int(i)!]["f"] = c }
    var gone = Set<Int>()
    for k in o["knockout"] as? [[Int]] ?? [] {
        let cut = CGPath.flag(shapes[k[1]]["d"] as! String).subtracting(.flag(shapes[k[0]]["d"] as! String))
        shapes[k[1]]["d"] = encode(cut)
        gone.insert(k[0])
    }
    var out = doc
    out["paths"] = shapes.enumerated().filter { !gone.contains($0.offset) }.map(\.element)
    return out
}

func bounds(_ set: Set<Int>, _ st: [Stat], _ h: Int) -> [Double]? {
    let seen = set.filter { st[$0].count > 0 }
    guard !seen.isEmpty else { return nil }
    let k = 1000 / Double(h)
    let x0 = Double(seen.map { st[$0].x0 }.min()!) * k, x1 = Double(seen.map { st[$0].x1 }.max()! + 1) * k
    let y0 = Double(seen.map { st[$0].y0 }.min()!) * k, y1 = Double(seen.map { st[$0].y1 }.max()! + 1) * k
    return [x0, y0, x1 - x0, y1 - y0].map { ($0 * 100).rounded() / 100 }
}

func cluster(_ c: RGB, _ reps: inout [RGB]) -> RGB {
    if let m = reps.first(where: { $0.distance(to: c) < 0.22 }) { return m }
    reps.append(c); return c
}

let codes = try! fm.contentsOfDirectory(atPath: rawDir).filter { $0.hasSuffix(".json") }.map { String($0.dropLast(5)) }.sorted()
var names = Set<RGB>()
var kit: [String: [String: Any]] = [:]
var shares: [String: [String: Double]] = [:]  // how much of each flag is each colour, as it is seen
var diffs: [(String, Double)] = []
var cells: [(String, FlagDrawing, Set<Int>, String, Set<Int>)] = []

for code in codes {
    let url = URL(fileURLWithPath: "\(rawDir)/\(code).json")
    let o = overrides[code] ?? [:]
    let raw = try! JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
    let data = try! JSONSerialization.data(withJSONObject: edit(raw, o))
    let art = try! JSONDecoder().decode(FlagArt.self, from: data)
    let d = FlagDrawing(art)

    for s in art.paths { names.formUnion([s.f, s.s].compactMap { $0 }) }

    // 1. Compare with the system SVG renderer.
    let ch = 300, cw = Int((300 * art.aspect).rounded())
    let mine = context(cw, ch), ref = context(cw, ch)
    flip(mine, art); d.draw(in: mine)
    if let img = NSImage(contentsOfFile: "\(svgDir)/\(code).svg") {
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ref, flipped: false)
        img.draw(in: NSRect(x: 0, y: 0, width: cw, height: ch))
        NSGraphicsContext.restoreGraphicsState()
        let a = pixels(mine), b = pixels(ref)
        var sum = 0
        for i in 0..<a.count { sum += abs(Int(a[i]) - Int(b[i])) }
        diffs.append((code, Double(sum) / Double(a.count) / 255 * 100))
        write(mine, "\(report)/\(code)-mine.png"); write(ref, "\(report)/\(code)-ref.png")
    }

    // 2. Field or emblem?
    let (st, w, h) = visibility(d)
    var emblem = Set<Int>()
    if let e = o["emblem"] as? [String: Any], let p = e["paths"] as? [Int] {
        emblem = Set(p)
    } else if (o["emblem"] as? String) != "none" {
        let limit = (o["emblem"] as? [Double]) ?? [0, 0, 1, 1]
        for i in d.paths.indices {
            let s = st[i]
            let b = d.paths[i].boundingBoxOfPath
            let inside: Bool
            if s.count > 0 {
                inside = s.x0 > 1 && s.y0 > 1 && s.x1 < w - 2 && s.y1 < h - 2
            } else {
                inside = b.minX > 2 && b.minY > 2 && b.maxX < art.width - 2 && b.maxY < 998
            }
            let cx = s.count > 0 ? Double(s.x0 + s.x1) / 2 / Double(w) : b.midX / art.width
            let cy = s.count > 0 ? Double(s.y0 + s.y1) / 2 / Double(h) : b.midY / 1000
            if inside, cx >= limit[0], cx <= limit[2], cy >= limit[1], cy <= limit[3] { emblem.insert(i) }
        }
    }
    emblem.subtract(o["exclude"] as? [Int] ?? [])
    let box = bounds(emblem, st, h)
    if box == nil { emblem = [] }
    var motif = emblem
    if let m = o["motif"] as? [String: Any], let p = m["paths"] as? [Int] { motif = Set(p) }
    if o["motif"] as? String == "none" { motif = [] }

    // 3. Paintable regions.
    let total = Double(st.reduce(0) { $0 + $1.count })
    for i in d.paths.indices {
        if let c = art.paths[i].f ?? art.paths[i].s { shares[code, default: [:]][c.hex, default: 0] += Double(st[i].count) / total }
    }
    var reps: [RGB] = []
    struct Unit { var paths: [Int]; var color: RGB; var area: Double; var sub: Int? }
    var units: [Unit] = [], small: [RGB: Unit] = [:]
    let paint = Set(o["paint"] as? [Int] ?? []), minArea = o["minArea"] as? Double ?? 0.012
    for i in d.paths.indices where (paint.contains(i) || !emblem.contains(i)) && st[i].count > 0 {
        let s = art.paths[i], area = Double(st[i].count) / total
        guard let raw = s.f ?? s.s else { continue }
        let col = cluster(raw, &reps)
        if area < minArea, !paint.contains(i) {
            small[col, default: Unit(paths: [], color: col, area: 0)].paths.append(i)
            small[col]!.area += area
            continue
        }
        let subs = d.paths[i].subpaths
        if s.f != nil, s.s == nil, s.eo == nil, (2...3).contains(subs.count),
            zip(subs, subs.dropFirst()).allSatisfy({ !$0.boundingBoxOfPath.insetBy(dx: 1, dy: 1).intersects($1.boundingBoxOfPath) })
        {
            for k in subs.indices { units.append(Unit(paths: [i], color: col, area: area / Double(subs.count), sub: k)) }
        } else {
            units.append(Unit(paths: [i], color: col, area: area))
        }
    }
    if o["lockSmall"] == nil { units += small.values.filter { $0.area > 0.003 }.sorted { $0.paths[0] < $1.paths[0] } }
    let skip = Set(o["skip"] as? [Int] ?? [])
    var by: [RGB: Unit] = [:]
    var simple = emblem.count <= 130 && o["lock"] == nil
    for i in emblem.sorted() where st[i].count > 0 && !paint.contains(i) && !skip.contains(i) {
        let s = art.paths[i]
        guard let raw = s.f ?? s.s else { continue }
        let col = cluster(raw, &reps)
        by[col, default: Unit(paths: [], color: col, area: 0)].paths.append(i)
        by[col]!.area += Double(st[i].count) / total
    }
    by = by.filter { $0.value.area >= 0.002 }
    if by.count > 3 { simple = false }
    if simple { units += by.values.sorted { $0.paths[0] < $1.paths[0] } }

    // Generator index: which layouts are really different, and which colours each flag offers.
    let field = Set(d.paths.indices).subtracting(emblem)
    let gw = 48, gh = 32, g = context(gw, gh, aa: false)
    flip(g, art); d.draw(in: g, only: field)
    var seenColors: [RGB] = [], key = ""
    let gp = pixels(g)
    for y in 0..<gh {
        for x in 0..<gw {
            let q = y * g.bytesPerRow + x * 4
            guard gp[q + 3] > 127 else { key += "."; continue }
            let c = RGB(Double(gp[q]) / 255, Double(gp[q + 1]) / 255, Double(gp[q + 2]) / 255)
            let k =
                seenColors.firstIndex { $0.distance(to: c) < 0.22 }
                ?? {
                    seenColors.append(c); return seenColors.count - 1
                }()
            key += String(UnicodeScalar(UInt8(97 + min(k, 25))))
        }
    }
    var palette: [RGB: Double] = [:]
    for u in units { palette[u.color, default: 0] += u.area }
    var fieldColors: [RGB: Double] = [:]
    for i in field where st[i].count > 0 {
        for (c, share) in [(art.paths[i].f, 1.0), (art.paths[i].s, 0.2)] {
            guard let c else { continue }
            fieldColors[reps.first { $0.distance(to: c) < 0.22 } ?? c, default: 0] += Double(st[i].count) / total * share
        }
    }
    let motifColors = Set(
        motif.filter { st[$0].count > 0 }.flatMap { [art.paths[$0].f, art.paths[$0].s].compactMap { $0 } }.map { c in
            reps.first { $0.distance(to: c) < 0.22 } ?? c
        })
    kit[code] = [
        "layout": key, "palette": palette.sorted { $0.value > $1.value }.map(\.key.hex),
        "field": fieldColors.filter { $0.value > 0.002 }.sorted { $0.value > $1.value }.map(\.key.hex), "motif": motifColors.count
    ]

    // 4. Write art + thumbnail.
    var doc = try! JSONSerialization.jsonObject(with: data) as! [String: Any]
    if !emblem.isEmpty { doc["emblem"] = emblem.sorted(); doc["box"] = box! }
    if let b = bounds(motif, st, h) { doc["motif"] = motif.sorted(); doc["motifBox"] = b }
    doc["regions"] = units.map { u -> [String: Any] in
        var r: [String: Any] = ["paths": u.paths, "color": u.color.hex, "area": (u.area * 10000).rounded() / 10000]
        if let k = u.sub { r["sub"] = k }
        return r
    }
    try! JSONSerialization.data(withJSONObject: doc, options: [.sortedKeys, .withoutEscapingSlashes])
        .write(to: URL(fileURLWithPath: "\(artOut)/\(code).json"))
    let th = Int((min(360, 540 / art.aspect)).rounded()), tw = Int((Double(th) * art.aspect).rounded())
    let t = context(tw, th); flip(t, art); d.draw(in: t)
    write(t, "\(thumbOut)/\(code).png")
    let note = "\(units.count)r" + (emblem.isEmpty ? "" : simple ? " E" : " L") + " \(emblem.count)"
    cells.append((code, d, emblem, note, motif))
}

// Replace the raw layout pictures with small group numbers.
var groups: [String: Int] = [:]
for code in codes {
    let key = kit[code]!["layout"] as! String
    if groups[key] == nil { groups[key] = groups.count }
    kit[code]!["layout"] = groups[key]!
}
try! JSONSerialization.data(withJSONObject: kit, options: [.sortedKeys]).write(to: URL(fileURLWithPath: "\(artOut)/../kit.json"))
print("\(groups.count) distinct layouts, \(kit.values.filter { ($0["motif"] as! Int) > 0 }.count) emblems")

// Colour names and shares for build_content.py, so both sides agree.
try! JSONSerialization.data(withJSONObject: Dictionary(uniqueKeysWithValues: names.map { ($0.hex, $0.name) }), options: .sortedKeys)
    .write(to: URL(fileURLWithPath: "\(report)/colors.json"))
try! JSONSerialization.data(withJSONObject: shares, options: .sortedKeys).write(to: URL(fileURLWithPath: "\(report)/shares.json"))

diffs.sort { $0.1 > $1.1 }
print("largest differences from the system SVG renderer (% of full scale):")
print(diffs.prefix(25).map { "\($0.0) \(String(format: "%.2f", $0.1))" }.joined(separator: "  "))

// Contact sheets: whole flag | field | emblem.
let per = 52, cols = 4, cwid = 350, chei = 84
for (n, start) in stride(from: 0, to: cells.count, by: per).enumerated() {
    let part = Array(cells[start..<min(start + per, cells.count)])
    let rows = (part.count + cols - 1) / cols
    let c = context(cols * cwid, rows * chei)
    c.setFillColor(CGColor(srgbRed: 0.72, green: 0.76, blue: 0.80, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: c.width, height: c.height))
    for (k, cell) in part.enumerated() {
        let x = CGFloat(k % cols * cwid), y = CGFloat(c.height - (k / cols + 1) * chei)
        let all = Set(cell.1.paths.indices)
        for (j, set) in [all, all.subtracting(cell.2), cell.4].enumerated() {
            let a = cell.1.art, fw = min(108, 66 * a.aspect), fh = fw / a.aspect
            c.saveGState()
            c.translateBy(x: x + CGFloat(j) * 115 + 3, y: y + fh + 1); c.scaleBy(x: fw / a.width, y: -fh / 1000)
            c.clip(to: CGRect(x: 0, y: 0, width: a.width, height: 1000))
            cell.1.draw(in: c, only: set)
            c.restoreGState()
        }
        NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
        ("\(cell.0)  \(cell.3)" as NSString).draw(
            at: NSPoint(x: x + 3, y: y + 68), withAttributes: [.font: NSFont.boldSystemFont(ofSize: 12)])
    }
    write(c, "\(report)/sheet\(n).png")
}
