// Draws the embroidered patches. The levels of Flaggle have a flag on a hill, on a mountain and on a jagged summit, on cloth in the colours
// of their stamps in the passport. The games have a flag each, with what is done to it, and all of them are on the same slate cloth.
// Every thread is lit from the top left.
// usage: swiftc -O -o /tmp/make_patches Tools/make_patches.swift && /tmp/make_patches FlagData
import AppKit
import simd

typealias V2 = SIMD2<Double>; typealias V3 = SIMD3<Double>; typealias V4 = SIMD4<Double>
let light = simd_normalize(V3(-0.52, -0.62, 0.72)), eye = V3(0, 0, 1), half = simd_normalize(light + eye)
func hex(_ v: Int) -> V3 { V3(pow(Double(v >> 16 & 255) / 255, 2.2), pow(Double(v >> 8 & 255) / 255, 2.2), pow(Double(v & 255) / 255, 2.2)) }
func clamp(_ x: Double, _ a: Double = 0, _ b: Double = 1) -> Double { min(max(x, a), b) }
func smooth(_ a: Double, _ b: Double, _ x: Double) -> Double { let t = clamp((x - a) / (b - a)); return t * t * (3 - 2 * t) }
func hash(_ x: Double, _ y: Double) -> Double { let s = sin(x * 127.1 + y * 311.7) * 43758.5453; return s - floor(s) }
func noise(_ x: Double, _ y: Double) -> Double {
    let i = floor(x), j = floor(y), f = x - i, g = y - j, u = f * f * (3 - 2 * f), v = g * g * (3 - 2 * g)
    return (hash(i, j) * (1 - u) + hash(i + 1, j) * u) * (1 - v) + (hash(i, j + 1) * (1 - u) + hash(i + 1, j + 1) * u) * v
}
/// Linear light, premultiplied.
struct Sheet { var w: Int, h: Int, px: [V4]; init(_ w: Int, _ h: Int) { self.w = w; self.h = h; px = .init(repeating: .zero, count: w * h) } }
struct Scene {
    let size: V2, scale: Double; var sheet: Sheet
    init(_ size: V2, scale: Double) { self.size = size; self.scale = scale; sheet = Sheet(Int(size.x * scale), Int(size.y * scale)) }
    /// Lays something over what is there, with the shadow it throws on it.
    mutating func add(shadow: Double = 0.4, offset: V2 = V2(1.4, 2), blur: Double = 1.6, _ f: @escaping (V2) -> V4) {
        let w = sheet.w, h = sheet.h, s = scale, n = 3
        var top = [V4](repeating: .zero, count: w * h)
        top.withUnsafeMutableBufferPointer { out in
            nonisolated(unsafe) let out = out
            DispatchQueue.concurrentPerform(iterations: h) { y in for x in 0..<w {
                var c = V4.zero
                for i in 0..<n { for j in 0..<n { let v = f(V2((Double(x) + (Double(i) + 0.5) / Double(n)) / s, (Double(y) + (Double(j) + 0.5) / Double(n)) / s)); c += V4(v.x * v.w, v.y * v.w, v.z * v.w, v.w) } }
                out[y * w + x] = c / Double(n * n)
            } }
        }
        if shadow > 0 {
            var a = top.map(\.w); let r = max(1, Int(blur * s / 2)), dx = Int(offset.x * s), dy = Int(offset.y * s)
            for _ in 0..<3 { for pass in 0..<2 {
                var b = a; let len = pass == 0 ? w : h, lines = pass == 0 ? h : w
                for l in 0..<lines { var sum = 0.0; let at = { (i: Int) in pass == 0 ? l * w + i : i * w + l }
                    for i in -r..<len { if i + r < len { sum += a[at(i + r)] }; if i - r - 1 >= 0 { sum -= a[at(i - r - 1)] }; if i >= 0 { b[at(i)] = sum / Double(2 * r + 1) } } }
                a = b
            } }
            for y in 0..<h { for x in 0..<w where x - dx >= 0 && x - dx < w && y - dy >= 0 && y - dy < h {
                let k = a[(y - dy) * w + x - dx] * shadow, o = sheet.px[y * w + x]
                sheet.px[y * w + x] = V4(o.x * (1 - k), o.y * (1 - k), o.z * (1 - k), o.w + (1 - o.w) * k)
            } }
        }
        for i in 0..<w * h { sheet.px[i] = top[i] + sheet.px[i] * (1 - top[i].w) }
    }
    func png() -> Data {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: sheet.w, pixelsHigh: sheet.h, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bitmapFormat: .alphaNonpremultiplied, bytesPerRow: sheet.w * 4, bitsPerPixel: 32)!
        for i in 0..<sheet.w * sheet.h { let p = sheet.px[i], a = p.w; for c in 0..<3 { rep.bitmapData![i * 4 + c] = UInt8(clamp(a > 0 ? pow(clamp(p[c] / a), 1 / 2.2) : 0) * 255 + 0.5) }; rep.bitmapData![i * 4 + 3] = UInt8(clamp(a) * 255 + 0.5) }
        return rep.representation(using: .png, properties: [:])!
    }
}
func lit(_ albedo: V3, _ n: V3, gloss: Double = 0.1, shine: Double = 20, ambient: Double = 0.3) -> V3 {
    let d = max(0, simd_dot(n, light)), s = pow(max(0, simd_dot(n, half)), shine) * gloss
    return albedo * (ambient + 0.98 * d) + V3(repeating: s)
}
func segment(_ p: V2, _ a: V2, _ b: V2) -> Double { let d = b - a, t = clamp(simd_dot(p - a, d) / simd_dot(d, d)); return simd_length(p - a - d * t) }
func poly(_ p: V2, _ v: [V2]) -> Double { // positive inside
    var d = Double.infinity, inside = false; var j = v.count - 1
    for i in v.indices { d = min(d, segment(p, v[i], v[j])); if (v[i].y > p.y) != (v[j].y > p.y), p.x < (v[j].x - v[i].x) * (p.y - v[i].y) / (v[j].y - v[i].y) + v[i].x { inside.toggle() }; j = i }
    return inside ? d : -d
}

enum Motif { case hill, mountain, summit, stopwatch, brush, question, twins, seam }

/// One patch, on cloth of the given colour.
func patch(_ motif: Motif, dye: V3, scale: Double = 3) -> Scene {
    var s = Scene(V2(94, 94), scale: scale); let c = V2(47, 46), R = 42.0, rim = 5.0, cream = hex(0xF3ECDD)
    let pale = simd_mix(dye, cream, V3(repeating: 0.44)), deep = dye * 0.34, far = simd_mix(dye, cream, V3(repeating: 0.2))
    // The cloth: twill, seen a little unevenly.
    s.add(shadow: 0.44, offset: V2(1.5, 2.4), blur: 2.8) { p in
        let q = p - c; guard simd_length(q) < R - 0.6 else { return .zero }
        let t = (p.x + p.y) * 4.6, n3 = simd_normalize(V3(0.2 * cos(t) + q.x / R * 0.2, 0.2 * cos(t) + q.y / R * 0.2, 1))
        return V4(lit(dye * (0.88 + 0.14 * sin(t) + 0.06 * sin((p.x - p.y) * 9) + 0.08 * (noise(p.x * 0.3, p.y * 0.3) - 0.5)), n3, gloss: 0.04, shine: 8), 1)
    }
    /// Thread laid side by side in one direction, in rows of stitches that start at different places.
    func sew(_ shape: [V2], _ colour: V3, along dir: V2, edge: Double = 1.5, row: Double = 6.5, lift: Double = 0.34) {
        let g = simd_normalize(dir), x = V2(-g.y, g.x), gap = 0.72
        s.add(shadow: lift, offset: V2(0.6, 0.9), blur: 0.8) { p in
            guard simd_length(p - c) < R - 1 else { return .zero }
            let d = poly(p, shape), a = simd_dot(p, x), i = floor(a / gap); guard d > (hash(i, 3) - 0.5) * 0.3 else { return .zero }
            let e = 0.06, gx = (poly(p + V2(e, 0), shape) - poly(p - V2(e, 0), shape)) / (2 * e), gy = (poly(p + V2(0, e), shape) - poly(p - V2(0, e), shape)) / (2 * e)
            let round = smooth(edge, 0, d), k = (a / gap - i) * 2 - 1, l = simd_dot(p, g) / row + hash(i, 7), end = min(l - floor(l), 1 - l + floor(l)) * row
            let nick = row < 40 ? smooth(0.55, 0, end) : 0
            let tip: Double = (l - floor(l) < 0.5 ? -0.5 : 0.5) * nick
            var n2: V2 = V2(-gx, -gy) * (round * 0.85); n2 += x * (k * 0.55); n2 += g * tip
            let shade: Double = 1 - 0.3 * k * k - 0.22 * nick + 0.12 * (hash(i, 11) - 0.5)
            return V4(lit(colour * shade, simd_normalize(V3(n2.x, n2.y, 1)), gloss: 0.16, shine: 12, ambient: 0.34), 1)
        }
    }
    func flag(_ foot: V2, pole: Double, _ w: Double, _ h: Double) {
        let top = foot.y - pole, x = foot.x
        sew([V2(x - 0.95, top - 1), V2(x + 0.95, top - 1), V2(x + 0.95, foot.y + 1.5), V2(x - 0.95, foot.y + 1.5)], cream, along: V2(1, 0.25), edge: 0.9, row: 99)
        var upper: [V2] = [], lower: [V2] = []
        for i in 0...20 { let u = Double(i) / 20, y: Double = top + 0.2 + sin(u * 5.6 + 0.3) * h * 0.13; upper.append(V2(x + 1.5 + w * u, y)); lower.insert(V2(x + 1.5 + w * u, y + h), at: 0) }
        sew(upper + lower, cream, along: V2(0.06, 1), edge: 1.3, row: 99, lift: 0.42)
        // A triangle at the pole, as on the flag in the app's icon.
        let side = upper[1].y + 0.5
        sew([V2(x + 1.9, side), V2(x + 1.5 + w * 0.46, top + 0.2 + h * 0.52 + sin(0.46 * 5.6 + 0.3) * h * 0.13), V2(x + 1.9, side + h - 1)], dye * 0.72, along: V2(0.06, 1), edge: 0.9, row: 99, lift: 0.2)
    }
    func circle(_ x: Double, _ y: Double, _ r: Double) -> [V2] { (0..<40).map { let t = Double($0) / 40 * 2 * .pi; return V2(x + cos(t) * r, y + sin(t) * r) } }
    func bar(_ a: V2, _ b: V2, _ w: Double, _ e: Double? = nil) -> [V2] { let d = simd_normalize(b - a), o = V2(-d.y, d.x), v = e ?? w; return [a + o * w / 2, b + o * v / 2, b - o * v / 2, a - o * w / 2] }
    /// A cloth from the pole at x, flying right, or left if w is negative. Parts are cut from it by how far along and down they go.
    func wave(_ u: Double, _ h: Double) -> Double { sin(u * 5.2 + 0.3) * h * 0.1 }
    func cloth(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ u0: Double = 0, _ u1: Double = 1, _ v0: Double = 0, _ v1: Double = 1) -> [V2] {
        let top = (0...16).map { i -> V2 in let u = u0 + (u1 - u0) * Double(i) / 16; return V2(x + w * u, y + wave(u, h) + h * v0) }
        return top + (0...16).reversed().map { i -> V2 in let u = u0 + (u1 - u0) * Double(i) / 16; return V2(x + w * u, y + wave(u, h) + h * v1) }
    }
    func pole(_ x: Double, _ y0: Double, _ y1: Double) { sew([V2(x - 1.1, y0), V2(x + 1.1, y0), V2(x + 1.1, y1), V2(x - 1.1, y1)], cream, along: V2(1, 0.25), edge: 0.9, row: 99) }
    let down = V2(0.06, 1)
    switch motif {
    case .hill:
        func hill(_ cx: Double, _ top: Double, _ w: Double) -> [V2] {
            var line: [V2] = []
            for i in -25...25 { let t = Double(i) / 25, rise = pow(max(0, cos(t * Double.pi / 2)), 0.9); line.append(V2(cx + w * t, 86 - (86 - top) * rise)) }
            return line
        }
        sew(hill(74, 57, 44), far, along: V2(0.3, 1))
        sew(hill(38, 53, 52), pale, along: V2(-0.35, 1))
        sew(hill(66, 68, 54), deep, along: V2(0.35, 1))
        flag(V2(40, 53.5), pole: 32, 26, 16.5)
    case .mountain:
        sew([V2(40, 90), V2(70, 49), V2(100, 90)], far, along: V2(-0.5, 1))
        sew([V2(8, 90), V2(42, 40), V2(45, 63), V2(39, 90)], pale, along: V2(-0.62, 1))
        sew([V2(42, 40), V2(77, 90), V2(38, 90), V2(44.5, 67)], deep, along: V2(0.65, 1))
        flag(V2(42, 41), pole: 24, 21, 13.5)
    case .summit:
        sew([V2(-6, 90), V2(24, 45), V2(31, 54), V2(50, 90)], far, along: V2(0.55, 1))
        sew([V2(48, 90), V2(66, 50), V2(72, 43), V2(100, 90)], far, along: V2(-0.55, 1))
        sew([V2(18, 90), V2(34, 57), V2(37, 59), V2(47, 32), V2(49, 52), V2(45, 66), V2(50, 90)], pale, along: V2(-0.4, 1))
        sew([V2(47, 32), V2(57, 53), V2(60, 51), V2(78, 90), V2(48, 90), V2(44.5, 66), V2(49.5, 52)], deep, along: V2(0.42, 1))
        sew([V2(47, 31.5), V2(54.8, 48), V2(51.5, 46.5), V2(49, 52), V2(45.5, 47), V2(41, 50.5), V2(41.5, 46)], cream, along: V2(0.1, 1), edge: 1, row: 99)
        flag(V2(47, 33), pole: 18.5, 15, 10)
    case .stopwatch: // against the clock
        sew(bar(V2(47, 15), V2(47, 26), 7), cream, along: V2(1, 0.1), row: 99)
        sew(bar(V2(62, 35), V2(70, 27), 5.4), cream, along: V2(1, -1), row: 99)
        sew(circle(47, 50, 27), cream, along: V2(0.2, 1), row: 7, lift: 0.42)
        sew(circle(47, 50, 21.5), deep, along: V2(-0.3, 1), row: 7, lift: 0.1)
        pole(38, 37, 64)
        sew(cloth(39.5, 38, 21, 13.5), cream, along: down, edge: 1.2, row: 99, lift: 0.4)
        sew([V2(39.9, 39.4), V2(49, 45.5), V2(39.9, 51.6)], dye * 0.72, along: down, edge: 0.8, row: 99, lift: 0.2)
    case .brush: // half coloured in
        pole(20, 22, 74)
        sew(cloth(21.5, 24, 48, 31), cream, along: down, edge: 1.3, row: 99, lift: 0.42)
        sew(cloth(21.5, 24, 48, 31, 0.02, 0.34, 0.03, 0.97), deep, along: down, edge: 1, row: 99, lift: 0.15)
        sew(cloth(21.5, 24, 48, 31, 0.35, 0.665, 0.03, 0.97), pale, along: down, edge: 1, row: 99, lift: 0.15)
        sew(bar(V2(79, 76), V2(65.5, 58.5), 3.4, 5.2), cream, along: V2(-0.61, -0.79), edge: 1.2, row: 99, lift: 0.5)
        sew(bar(V2(65.5, 58.5), V2(62.8, 55), 5.6), deep, along: V2(-0.79, 0.61), edge: 0.8, row: 99, lift: 0.4)
        sew([V2(65.2, 53.2), V2(60.6, 56.8), V2(56.6, 51.5), V2(55.2, 45.6), V2(60.4, 47.8)], pale, along: V2(-0.61, -0.79), edge: 1.4, row: 99, lift: 0.4)
    case .question: // whose is it?
        pole(21, 21, 76)
        sew(cloth(22.5, 23, 50, 34), cream, along: down, edge: 1.4, row: 99, lift: 0.42)
        var hook: [V2] = []; let m = V2(47.5, 34.5)
        for i in 0...22 { let t = (-200 + Double(i) / 22 * 250) * .pi / 180; hook.append(m + V2(cos(t), sin(t)) * 7.2) }
        for i in (0...22).reversed() { let t = (-200 + Double(i) / 22 * 250) * .pi / 180; hook.append(m + V2(cos(t), sin(t)) * 2.8) }
        sew(hook, deep, along: V2(1, 0.4), edge: 0.9, row: 99, lift: 0.2)
        sew([V2(48.6, 36.3), V2(53, 39.4), V2(49.9, 42.6), V2(49.8, 46), V2(45.4, 46), V2(45.4, 41.2)], deep, along: V2(1, 0.4), edge: 0.8, row: 99, lift: 0)
        sew(circle(47.6, 50.4, 2.7), deep, along: V2(1, 0.2), edge: 0.9, row: 99, lift: 0.2)
    case .twins: // back to back
        for (x, w) in [(44.2, -28.0), (49.8, 28.0)] {
            pole(x, 25, 74); let f = w < 0 ? -1.0 : 1.0
            sew(cloth(x + 1.4 * f, 27, w, 21), cream, along: down, edge: 1.3, row: 99, lift: 0.42)
            sew(cloth(x + 1.4 * f, 27, w, 21, 0.03, 0.97, 0.36, 0.66), w < 0 ? deep : pale, along: V2(1, 0.05), edge: 0.8, row: 99, lift: 0.15)
        }
    case .seam: // sewn together from others
        pole(20, 22, 74)
        sew(cloth(21.5, 24, 50, 33, 0, 1, 0, 0.5), cream, along: down, edge: 1.2, row: 99, lift: 0.42)
        sew(cloth(21.5, 24, 50, 33, 0, 1, 0.5, 1), pale, along: V2(1, 0.12), edge: 1.2, row: 99, lift: 0.42)
        sew([V2(21.6, 25.6), V2(43, 42), V2(21.6, 57)], deep, along: V2(0.5, 1), edge: 1.2, row: 99, lift: 0.3)
        for i in 0..<5 { let u = 0.47 + Double(i) * 0.105, x = 21.5 + 50 * u, y = 24 + wave(u, 33) + 16.5; sew(bar(V2(x, y - 2.4), V2(x + 0.5, y + 2.4), 1.3), dye * 0.5, along: V2(0.1, 1), edge: 0.5, row: 99, lift: 0.3) }
        var thread: [V2] = [], back: [V2] = []
        for i in 0...24 { let t = Double(i) / 24, u = 1 - t, q = V2(67, 44) * (u * u * u) + V2(86, 40) * (3 * u * u * t) + V2(84, 62) * (3 * u * t * t) + V2(75.4, 55.7) * (t * t * t); thread.append(q + V2(0.45, -0.45)); back.insert(q - V2(0.45, -0.45), at: 0) }
        sew(thread + back, dye * 0.5, along: V2(0.5, 1), edge: 0.5, row: 99, lift: 0.3)
        sew(bar(V2(56, 78), V2(76, 55), 0.7, 2.4), cream, along: V2(0.66, -0.75), edge: 0.7, row: 99, lift: 0.5)
    }
    // The overlocked rim, sewn on last.
    s.add(shadow: 0.34, offset: V2(0.5, 0.9), blur: 1) { p in
        let q = p - c, r = simd_length(q), a = atan2(q.y, q.x), mid = R - rim / 2, k = (r - mid) / (rim / 2), turn = a * 104 + k * 1.3, rib = cos(turn)
        guard abs(k) < 1 + 0.05 * rib else { return .zero }
        let out = q / r, side = V2(-out.y, out.x), n2 = out * k * 0.95 + side * sin(turn) * 0.55
        return V4(lit(cream * (0.82 + 0.18 * rib), simd_normalize(V3(n2.x, n2.y, max(0.3, 1 - k * k * 0.65))), gloss: 0.12, shine: 10, ambient: 0.3), 1)
    }
    return s
}
let out = URL(filePath: CommandLine.arguments[1]), slate = 0x35506B
// The games are under the names they have in the code. Flaggle is the headline, so its patch is shown larger.
let all: [(String, Motif, Int, Double)] = [
    ("levels/easy", .hill, 0x2C5499, 3), ("levels/medium", .mountain, 0x23784F, 3), ("levels/hard", .summit, 0xB23A33, 3),
    ("games/flaggle", .stopwatch, slate, 4), ("games/learn", .brush, slate, 3), ("games/cards", .question, slate, 3), ("games/pairs", .twins, slate, 3), ("games/generator", .seam, slate, 3)]
for folder in ["levels", "games"] { try FileManager.default.createDirectory(at: out.appending(path: folder), withIntermediateDirectories: true) }
for (name, motif, dye, scale) in all { try patch(motif, dye: hex(dye), scale: scale).png().write(to: out.appending(path: name + ".png")) }
