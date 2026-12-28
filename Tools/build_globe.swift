// Paints everything on the globe once, so that neither the app nor the site has to while someone waits. Run by build_globe.sh.
// usage: build_globe <folder to write to>            the pictures, as PNG, and places.json
//        build_globe <that folder> film <file> <w> <h> <opening second, or held:lat,lon,zoom[,code]> … [dark]     frames to look at
import CoreGraphics
import Foundation
import ImageIO
import Metal
import simd

typealias Vector = SIMD3<Double>
extension RGB { func mixed(with o: RGB, _ t: Double) -> RGB { RGB(r + (o.r - r) * t, g + (o.g - g) * t, b + (o.b - b) * t) } } // the app's is in Theme.swift
let args = CommandLine.arguments, out = URL(fileURLWithPath: args[1])
let painter = Painter()!, device = painter.device

func lines(_ path: String) -> [String] { try! String(contentsOfFile: path, encoding: .utf8).split(separator: "\n").map(String.init).filter { !$0.hasPrefix("#") } }
func write(_ image: CGImage, _ url: URL) {
    let d = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(d, image, nil)
    CGImageDestinationFinalize(d)
}

/// What was painted, in colour, or as a grey picture of where the paint is.
func picture(_ t: MTLTexture, grey: Bool = false) -> CGImage {
    let w = t.width, h = t.height
    var px = [UInt8](repeating: 0, count: w * h * 4)
    t.getBytes(&px, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
    if grey {
        var a = (0..<w * h).map { px[$0 * 4 + 3] }
        return a.withUnsafeMutableBytes { CGContext(data: $0.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)!.makeImage()! }
    }
    return px.withUnsafeMutableBytes {
        CGContext(data: $0.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!.makeImage()!
    }
}
func paint(_ w: Int, _ h: Int, _ body: (MTLRenderPassDescriptor, MTLCommandBuffer) -> Void) -> MTLTexture {
    let c = World.canvas(device, w, h, readable: true)!, b = painter.queue.makeCommandBuffer()!
    body(World.pass(c), b)
    b.commit()
    b.waitUntilCompleted()
    if let e = b.error { fatalError("\(e)") }
    return c.one
}
func thumb(_ code: String) -> CGImage {
    CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(URL(fileURLWithPath: "FlagData/thumbs/\(code).png") as CFURL, nil)!, 0, nil)!
}

// MARK: Where everyone stands

/// Eases neighbours apart, without letting any stray far from home.
func spread(_ home: [Vector], spring: Double, rounds: Int, _ want: (Int, Int) -> Double) -> [Vector] {
    var now = home
    for _ in 0..<rounds {
        var push = now.indices.map { (home[$0] - now[$0]) * spring }
        for i in now.indices { for j in (i + 1)..<now.count {
            let d = now[i] - now[j], l = max(simd_length(d), 1e-4), w = want(i, j)
            if l < w { let f = d * ((w - l) / l * 0.42); push[i] += f; push[j] -= f }
        } }
        for i in now.indices { now[i] = simd_normalize(now[i] + push[i]) }
    }
    return now
}

func inks(_ flag: [String], _ code: String) -> (day: [String], night: [String]) {
    func rgb(_ h: String) -> Vector { let v = Int(h.dropFirst(), radix: 16)!; return Vector(Double(v >> 16 & 255), Double(v >> 8 & 255), Double(v & 255)) }
    func mix(_ a: String, _ b: String, _ k: Double) -> String { let c = rgb(a) + (rgb(b) - rgb(a)) * k; return String(format: "#%02x%02x%02x", Int(c.x.rounded()), Int(c.y.rounded()), Int(c.z.rounded())) }
    func light(_ h: String) -> Double { simd_dot(rgb(h), Vector(0.3, 0.59, 0.11)) }
    // The trailing end is the deepest, and black is a blue black. Kiribati opens the show, so its inks are chosen.
    let k = flag.map { rgb($0).max() < 60 ? mix($0, "#1d3a5f", 0.55) : $0 }, a = k[0], b = k.count > 1 ? k[1] : a, c = k.count > 2 ? k[2] : b
    let day = code == "ki" ? ["#1c3f8f", "#8c2468", "#e0321c", "#f6b413"] : [mix(a, "#12305c", 0.55), a, b, c]
    // On a dark page the deep inks are thinned until they show.
    let night = (code == "ki" ? day : [mix(a, "#5f86bd", 0.55), a, b, c]).map { h in light(h) < 105 ? mix(h, "#a9c4ea", Figure.clamp((105 - light(h)) / 125, 0, 0.62)) : h }
    return (day, night)
}

struct Row { let code: String; let home: Vector; let inks: [String] }
let rows = lines("Tools/globe/places.txt").map { l in
    let p = l.split(separator: " ").map(String.init)
    return Row(code: p[0], home: Vector(latitude: Double(p[1])!, longitude: Double(p[2])!), inks: Array(p[3...]))
}
func places() -> [GlobePlace] {
    let ki = rows.firstIndex { $0.code == "ki" }!
    let near = spread(rows.map(\.home), spring: 0.02, rounds: 220) { $0 == ki || $1 == ki ? 0.42 : 0.134 }
    // From far off a quarter step aside, always from wherever it is most crowded, and the rest move into the room they leave.
    var left = Set(rows.indices)
    for _ in 0..<Int((Double(rows.count) * 0.25).rounded()) {
        let worst = left.filter { $0 != ki }.sorted().max { a, b in crowd(a) < crowd(b) }!
        left.remove(worst)
    }
    func crowd(_ m: Int) -> Double { left.reduce(0) { s, o in let d = simd_distance(near[o], near[m]); return o != m && d < 0.5 ? s + 1 / (d * d + 0.004) : s } }
    let stay = left.sorted(), apart = spread(stay.map { near[$0] }, spring: 0.012, rounds: 260) { _, _ in 0.185 }
    func short(_ v: Vector) -> [Double] { [v.x, v.y, v.z].map { ($0 * 1e5).rounded() / 1e5 } }
    return rows.indices.map { i in
        let k = inks(rows[i].inks, rows[i].code)
        return GlobePlace(code: rows[i].code, near: short(near[i]), far: stay.firstIndex(of: i).map { short(apart[$0]) }, inks: k.day, night: k.night)
    }
}

// MARK: The pictures

func flags(dark: Bool) -> CGImage {
    let T = World.tile, w = Int(T.width) * World.across, h = Int(T.height), all = CGContext(data: nil, width: w, height: h * World.down, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    for r in 0..<World.down {
        let strip = paint(w, h) { pass, b in
            let e = b.makeRenderCommandEncoder(descriptor: pass)!
            for k in 0..<World.across where r * World.across + k < rows.count {
                let i = r * World.across + k, F = World.flag
                var f = Painter.Frame()
                f.view = [Float(w), Float(h)]
                f.origin = [Float(k) * Float(T.width) + Float(F.minX), Float(F.minY)]
                f.size = [Float(min(F.height * 1.62, F.width)), Float(F.height)]
                (f.time, f.head, f.gust, f.dark) = (0.3 + Float(i) * 0.61, Painter.far, 0.8, dark ? 1 : 0)
                painter.draw(FlagPaint(thumb(rows[i].code), seed: UInt64(900 + i * 7), painter: painter)!, f, with: e)
            }
            e.endEncoding()
        }
        all.draw(picture(strip), in: CGRect(x: 0, y: h * (World.down - 1 - r), width: w, height: h))
    }
    return all.makeImage()!
}

let white = SIMD4<Float>(1, 1, 1, 1), whites = (white, white, white, white)
func figures(_ world: World) -> CGImage {
    let w = Int(World.figure.width), h = Int(World.figure.height), n = World.posesAcross, m = World.poses / n, u = World.figure.width / Figure.width
    return picture(paint(w * n, h * m) { pass, b in
        let e = b.makeRenderCommandEncoder(descriptor: pass)!
        for i in 0..<World.poses {
            let x = i % n, y = i / n, W = Double(w * n), H = Double(h * m)
            e.setScissorRect(MTLScissorRect(x: x * w + 1, y: y * h + 1, width: w - 2, height: h - 2))
            let ox = Double(x * w) - Figure.left * u, oy = Double(y * h) - Figure.top * u
            world.draw(world.figure(World.posed(i), Double(i) * Figure.beat / 10), World.Brush(o: [Float(ox / W * 2 - 1), Float(1 - oy / H * 2), 0, 1], x: [Float(u / W * 2), 0, 0, 0], y: [0, Float(-u / H * 2), 0, 0], inks: whites, a: [1, 0, 1, 1]), with: e)
        }
        e.endEncoding()
    }, grey: true)
}
func pole(_ world: World) -> CGImage {
    picture(paint(64, 512) { pass, b in
        let e = b.makeRenderCommandEncoder(descriptor: pass)!
        let s = World.stroke([[0.51, 0.99], [0.47, 0.5], [0.5, 0.01]], width: 0.11, dry: 0.42, seed: 31, grown: 1, square: true)
        // Across the short side the brush is six times as wide.
        world.draw([s], World.Brush(o: [-1 - 0.5 * 5.2 * 2, 1, 0, 1], x: [2 * 6.2, 0, 0, 0], y: [0, -2, 0, 0], inks: whites, a: [1, 0, 1, 1]), with: e, from: Figure.strokes.count)
        e.endEncoding()
    }, grey: true)
}
func land(_ all: [GlobePlace]) -> CGImage {
    let W = 1024.0, H = 512.0, far = W * 4
    let c = CGContext(data: nil, width: Int(W), height: Int(H), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)!
    c.setFillColor(gray: 0, alpha: 1)
    c.fill(CGRect(x: 0, y: 0, width: W, height: H))
    c.setLineJoin(.round)
    c.setLineWidth(1.25)
    // Only the shadows fall on the picture, which gives every coast a soft edge.
    func soft(_ grey: Double) { c.setFillColor(gray: grey, alpha: 1); c.setStrokeColor(gray: grey, alpha: 1); c.setShadow(offset: CGSize(width: far, height: 0), blur: 3.6, color: CGColor(gray: grey, alpha: 1)) }
    for l in lines("Tools/globe/land.txt") {
        let wet = l.hasPrefix("~"), p = l.drop { $0 == "~" }.split(separator: " ").map { q in let n = q.split(separator: ",").map { Double($0)! }; return CGPoint(x: (n[0] + 180) / 360 * W - far, y: (n[1] + 90) / 180 * H) }
        soft(wet ? 0 : 1)
        c.addLines(between: p)
        c.closePath()
        c.drawPath(using: .fillStroke)
    }
    // Even the smallest country gets an island to stand on.
    soft(1)
    for p in all {
        let v = Vector(p.near), x = (v.longitude + 180) / 360 * W, y = (v.latitude + 90) / 180 * H, r = 6.5, wide = r / max(cos(v.latitude * .pi / 180), 0.3)
        c.fillEllipse(in: CGRect(x: x - wide - far, y: y - r, width: wide * 2, height: r * 2))
    }
    return c.makeImage()!
}

if args.count == 2 {
    let all = places(), json = JSONEncoder()
    json.outputFormatting = [.withoutEscapingSlashes]
    let body = all.map { p in
        let nums = { (a: [Double]) in "[" + a.map { String(format: "%g", $0) }.joined(separator: ",") + "]" }, words = { (a: [String]) in "[" + a.map { "\"\($0)\"" }.joined(separator: ",") + "]" }
        return "{\"code\":\"\(p.code)\",\"near\":\(nums(p.near)),\"far\":\(p.far.map(nums) ?? "null"),\"inks\":\(words(p.inks)),\"night\":\(words(p.night))}"
    }
    try! ("[" + body.joined(separator: ",\n") + "]\n").write(to: out.appendingPathComponent("places.json"), atomically: true, encoding: .utf8)
    let world = World(painter, places: all)!
    write(flags(dark: false), out.appendingPathComponent("flags.png"))
    write(flags(dark: true), out.appendingPathComponent("flags-dark.png"))
    write(figures(world), out.appendingPathComponent("figures.png"))
    write(pole(world), out.appendingPathComponent("pole.png"))
    write(land(all), out.appendingPathComponent("land.png"))
    // The little globe on the index, cut from a whole page, just as the opening leaves it.
    for dark in [false, true] {
        let art = world.art(dark: dark, places: all) { out.appendingPathComponent($0 + ".png") }!, s = 44.0, page = CGSize(width: 393, height: 852)
        let t = paint(Int(page.width) * 4, Int(page.height) * 4) { pass, b in
            var h = World.Held()
            h.leave = 1
            world.draw(world.held(h, time: World.length, size: page, scale: 4, dark: dark, dock: CGRect(x: 0, y: 0, width: s, height: s)), art, paint: nil, in: pass, b)
        }
        write(picture(t).cropping(to: CGRect(x: 0, y: 0, width: s * 4, height: s * 4))!, out.appendingPathComponent(dark ? "small-dark.png" : "small.png"))
    }
} else {
    // Frames side by side, on the page they are for.
    let all = try! JSONDecoder().decode([GlobePlace].self, from: Data(contentsOf: out.appendingPathComponent("places.json"))), world = World(painter, places: all)!
    let dark = args.contains("dark"), shots = args[6...].filter { $0 != "dark" }, size = CGSize(width: Double(args[4])!, height: Double(args[5])!), k = 2.0, gap = 8.0
    let art = world.art(dark: dark, places: all) { out.appendingPathComponent($0 + ".png") }!, w = Int(size.width * k), h = Int(size.height * k)
    let sheet = CGContext(data: nil, width: (w + Int(gap)) * shots.count, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let dock = size.width < size.height ? CGRect(x: size.width - 56, y: 5, width: 43, height: 43) : CGRect(x: size.width - 57, y: 66, width: 44, height: 44)
    for (i, s) in shots.enumerated() {
        let v: World.View, flag: FlagPaint
        if s.hasPrefix("held:") {
            let p = s.dropFirst(5).split(separator: ",").map(String.init)
            var h = World.Held(latitude: Double(p[0])!, longitude: Double(p[1])!, zoom: Double(p[2])!)
            if p.count > 3 { (h.star, h.focus) = (all.firstIndex { $0.code == p[3] }, 1); if p.count > 4 { h.since = Double(p[4])! } }
            v = world.held(h, time: 3, size: size, scale: k, dark: dark, dock: dock)
        } else { v = world.opening(Double(s)!, size: size, scale: k, dark: dark, dock: dock) }
        flag = FlagPaint(thumb(all[v.star ?? world.hero].code), seed: 40, painter: painter)!
        let t = paint(w, h) { pass, b in world.draw(v, art, paint: flag, in: pass, b) }, box = CGRect(x: Double(i) * (Double(w) + gap), y: 0, width: Double(w), height: Double(h))
        sheet.setFillColor(dark ? CGColor(red: 0.051, green: 0.071, blue: 0.094, alpha: 1) : CGColor(red: 0.992, green: 0.992, blue: 0.996, alpha: 1))
        sheet.fill(box)
        sheet.draw(picture(t), in: box)
    }
    write(sheet.makeImage()!, URL(fileURLWithPath: args[3]))
}
