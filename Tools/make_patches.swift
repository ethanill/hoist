// Draws the embroidered patches. The levels of Flaggle have a flag on a hill, on a mountain and on a jagged summit, on cloth in the colours
// of their stamps in the passport. The games have a flag each, with what is done to it, and all of them are on the same slate cloth.
// The Gauntlet has a beast with a flag between its teeth. Until that is open a padlock goes over it, and once it is beaten a ribbon does.
// Another ribbon, over a level's patch, is for finishing that level without a mistake. Every thread is lit from the top left.
// The same beast fills the page that leads into The Gauntlet, and its teeth, eyes, fur and so on are sewn here one by one.
// usage: Tools/make_patches.sh
import AppKit
import simd

typealias V2 = SIMD2<Double>; typealias V3 = SIMD3<Double>; typealias V4 = SIMD4<Double>
let light = simd_normalize(V3(-0.52, -0.62, 0.72)), eye = V3(0, 0, 1), half = simd_normalize(light + eye)
func hex(_ v: Int) -> V3 {
    V3(pow(Double(v >> 16 & 255) / 255, 2.2), pow(Double(v >> 8 & 255) / 255, 2.2), pow(Double(v & 255) / 255, 2.2))
}
func clamp(_ x: Double, _ a: Double = 0, _ b: Double = 1) -> Double { min(max(x, a), b) }
func smooth(_ a: Double, _ b: Double, _ x: Double) -> Double { let t = clamp((x - a) / (b - a)); return t * t * (3 - 2 * t) }
func hash(_ x: Double, _ y: Double) -> Double { let s = sin(x * 127.1 + y * 311.7) * 43758.5453; return s - floor(s) }
func noise(_ x: Double, _ y: Double) -> Double {
    let i = floor(x), j = floor(y), f = x - i, g = y - j, u = f * f * (3 - 2 * f), v = g * g * (3 - 2 * g)
    return (hash(i, j) * (1 - u) + hash(i + 1, j) * u) * (1 - v) + (hash(i, j + 1) * (1 - u) + hash(i + 1, j + 1) * u) * v
}
/// Linear light, premultiplied.
struct Sheet {
    var w: Int, h: Int, px: [V4]; init(_ w: Int, _ h: Int) { self.w = w; self.h = h; px = .init(repeating: .zero, count: w * h) }
}
struct Scene {
    let size: V2, scale: Double; var sheet: Sheet
    init(_ size: V2, scale: Double) { self.size = size; self.scale = scale; sheet = Sheet(Int(size.x * scale), Int(size.y * scale)) }
    /// Lays something over what is there, with the shadow it throws on it.
    mutating func add(shadow: Double = 0.4, offset: V2 = V2(1.4, 2), blur: Double = 1.6, _ f: @escaping (V2) -> V4) {
        let w = sheet.w, h = sheet.h, s = scale, n = 3
        var top = [V4](repeating: .zero, count: w * h)
        top.withUnsafeMutableBufferPointer { out in
            nonisolated(unsafe) let out = out
            DispatchQueue.concurrentPerform(iterations: h) { y in
                for x in 0..<w {
                    var c = V4.zero
                    for i in 0..<n {
                        for j in 0..<n {
                            let v = f(V2((Double(x) + (Double(i) + 0.5) / Double(n)) / s, (Double(y) + (Double(j) + 0.5) / Double(n)) / s));
                            c += V4(v.x * v.w, v.y * v.w, v.z * v.w, v.w)
                        }
                    }
                    out[y * w + x] = c / Double(n * n)
                }
            }
        }
        if shadow > 0 {
            var a = top.map(\.w); let r = max(1, Int(blur * s / 2)), dx = Int(offset.x * s), dy = Int(offset.y * s)
            for _ in 0..<3 {
                for pass in 0..<2 {
                    var b = a; let len = pass == 0 ? w : h, lines = pass == 0 ? h : w
                    for l in 0..<lines {
                        var sum = 0.0; let at = { (i: Int) in pass == 0 ? l * w + i : i * w + l }
                        for i in -r..<len {
                            if i + r < len { sum += a[at(i + r)] }; if i - r - 1 >= 0 { sum -= a[at(i - r - 1)] };
                            if i >= 0 { b[at(i)] = sum / Double(2 * r + 1) }
                        }
                    }
                    a = b
                }
            }
            for y in 0..<h {
                for x in 0..<w where x - dx >= 0 && x - dx < w && y - dy >= 0 && y - dy < h {
                    let k = a[(y - dy) * w + x - dx] * shadow, o = sheet.px[y * w + x]
                    sheet.px[y * w + x] = V4(o.x * (1 - k), o.y * (1 - k), o.z * (1 - k), o.w + (1 - o.w) * k)
                }
            }
        }
        for i in 0..<w * h { sheet.px[i] = top[i] + sheet.px[i] * (1 - top[i].w) }
    }
    func png() -> Data {
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: sheet.w, pixelsHigh: sheet.h, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
            isPlanar: false, colorSpaceName: .deviceRGB, bitmapFormat: .alphaNonpremultiplied, bytesPerRow: sheet.w * 4, bitsPerPixel: 32)!
        for i in 0..<sheet.w * sheet.h {
            let p = sheet.px[i], a = p.w;
            for c in 0..<3 { rep.bitmapData![i * 4 + c] = UInt8(clamp(a > 0 ? pow(clamp(p[c] / a), 1 / 2.2) : 0) * 255 + 0.5) };
            rep.bitmapData![i * 4 + 3] = UInt8(clamp(a) * 255 + 0.5)
        }
        return rep.representation(using: .png, properties: [:])!
    }
}
func lit(_ albedo: V3, _ n: V3, gloss: Double = 0.1, shine: Double = 20, ambient: Double = 0.3) -> V3 {
    let d = max(0, simd_dot(n, light)), s = pow(max(0, simd_dot(n, half)), shine) * gloss
    return albedo * (ambient + 0.98 * d) + V3(repeating: s)
}
func segment(_ p: V2, _ a: V2, _ b: V2) -> Double {
    let d = b - a, t = clamp(simd_dot(p - a, d) / simd_dot(d, d)); return simd_length(p - a - d * t)
}
func poly(_ p: V2, _ v: [V2]) -> Double {  // positive inside
    var d = Double.infinity, inside = false; var j = v.count - 1
    for i in v.indices {
        d = min(d, segment(p, v[i], v[j]));
        if (v[i].y > p.y) != (v[j].y > p.y), p.x < (v[j].x - v[i].x) * (p.y - v[i].y) / (v[j].y - v[i].y) + v[i].x { inside.toggle() };
        j = i
    }
    return inside ? d : -d
}

extension Scene {
    /// Thread laid side by side in one direction, in rows of stitches that start at different places.
    mutating func sew(
        _ shape: [V2], _ colour: V3, along dir: V2, edge: Double = 1.5, row: Double = 6.5, lift: Double = 0.34,
        within: @escaping (V2) -> Bool = { _ in true }
    ) {
        let g = simd_normalize(dir), x = V2(-g.y, g.x), gap = 0.72
        add(shadow: lift, offset: V2(0.6, 0.9), blur: 0.8) { p in
            guard within(p) else { return .zero }
            let d = poly(p, shape), a = simd_dot(p, x), i = floor(a / gap); guard d > (hash(i, 3) - 0.5) * 0.3 else { return .zero }
            let e = 0.06, gx = (poly(p + V2(e, 0), shape) - poly(p - V2(e, 0), shape)) / (2 * e),
                gy = (poly(p + V2(0, e), shape) - poly(p - V2(0, e), shape)) / (2 * e)
            let round = smooth(edge, 0, d), k = (a / gap - i) * 2 - 1, l = simd_dot(p, g) / row + hash(i, 7),
                end = min(l - floor(l), 1 - l + floor(l)) * row
            let nick = row < 40 ? smooth(0.55, 0, end) : 0
            let tip: Double = (l - floor(l) < 0.5 ? -0.5 : 0.5) * nick
            var n2: V2 = V2(-gx, -gy) * (round * 0.85); n2 += x * (k * 0.55); n2 += g * tip
            let shade: Double = 1 - 0.3 * k * k - 0.22 * nick + 0.12 * (hash(i, 11) - 0.5)
            return V4(lit(colour * shade, simd_normalize(V3(n2.x, n2.y, 1)), gloss: 0.16, shine: 12, ambient: 0.34), 1)
        }
    }
}

/// A closed curve through some points.
func loop(_ v: [V2], _ k: Double) -> [V2] {
    var out: [V2] = []; let n = v.count
    for i in v.indices {
        let a = v[(i + n - 1) % n], b = v[i], c = v[(i + 1) % n], d = v[(i + 2) % n], p = b + (c - a) * k, q = c - (d - b) * k
        for j in 0..<8 {
            let t = Double(j) / 8, u = 1 - t; out.append(b * (u * u * u) + p * (3 * u * u * t) + q * (3 * u * t * t) + c * (t * t * t))
        }
    }
    return out
}

enum Motif { case hill, mountain, summit, stopwatch, brush, question, twins, seam, map, jaws }

/// One patch, on cloth of the given colour.
func patch(_ motif: Motif, dye: V3, scale: Double = 3) -> Scene {
    var s = Scene(V2(94, 94), scale: scale); let c = V2(47, 46), R = 42.0, rim = 5.0, cream = hex(0xF3ECDD)
    let pale = simd_mix(dye, cream, V3(repeating: 0.44)), deep = dye * 0.34, far = simd_mix(dye, cream, V3(repeating: 0.2))
    // The cloth: twill, seen a little unevenly.
    s.add(shadow: 0.44, offset: V2(1.5, 2.4), blur: 2.8) { p in
        let q = p - c; guard simd_length(q) < R - 0.6 else { return .zero }
        let t = (p.x + p.y) * 4.6, n3 = simd_normalize(V3(0.2 * cos(t) + q.x / R * 0.2, 0.2 * cos(t) + q.y / R * 0.2, 1))
        return V4(
            lit(
                dye * (0.88 + 0.14 * sin(t) + 0.06 * sin((p.x - p.y) * 9) + 0.08 * (noise(p.x * 0.3, p.y * 0.3) - 0.5)), n3, gloss: 0.04,
                shine: 8), 1)
    }
    /// Thread, on the cloth and no further.
    func sew(_ shape: [V2], _ colour: V3, along dir: V2, edge: Double = 1.5, row: Double = 6.5, lift: Double = 0.34) {
        s.sew(shape, colour, along: dir, edge: edge, row: row, lift: lift) { simd_length($0 - c) < R - 1 }
    }
    func flag(_ foot: V2, pole: Double, _ w: Double, _ h: Double) {
        let top = foot.y - pole, x = foot.x
        sew(
            [V2(x - 0.95, top - 1), V2(x + 0.95, top - 1), V2(x + 0.95, foot.y + 1.5), V2(x - 0.95, foot.y + 1.5)], cream,
            along: V2(1, 0.25), edge: 0.9, row: 99)
        var upper: [V2] = [], lower: [V2] = []
        for i in 0...20 {
            let u = Double(i) / 20, y: Double = top + 0.2 + sin(u * 5.6 + 0.3) * h * 0.13; upper.append(V2(x + 1.5 + w * u, y));
            lower.insert(V2(x + 1.5 + w * u, y + h), at: 0)
        }
        sew(upper + lower, cream, along: V2(0.06, 1), edge: 1.3, row: 99, lift: 0.42)
        // A triangle at the pole, as on the flag in the app's icon.
        let side = upper[1].y + 0.5
        sew(
            [
                V2(x + 1.9, side), V2(x + 1.5 + w * 0.46, top + 0.2 + h * 0.52 + sin(0.46 * 5.6 + 0.3) * h * 0.13),
                V2(x + 1.9, side + h - 1)
            ], dye * 0.72, along: V2(0.06, 1), edge: 0.9, row: 99, lift: 0.2)
    }
    func circle(_ x: Double, _ y: Double, _ r: Double) -> [V2] {
        (0..<40).map {
            let t = Double($0) / 40 * 2 * .pi; return V2(x + cos(t) * r, y + sin(t) * r)
        }
    }
    func bar(_ a: V2, _ b: V2, _ w: Double, _ e: Double? = nil) -> [V2] {
        let d = simd_normalize(b - a), o = V2(-d.y, d.x), v = e ?? w; return [a + o * w / 2, b + o * v / 2, b - o * v / 2, a - o * w / 2]
    }
    /// A cloth from the pole at x, flying right, or left if w is negative. Parts are cut from it by how far along and down they go.
    func wave(_ u: Double, _ h: Double) -> Double { sin(u * 5.2 + 0.3) * h * 0.1 }
    func cloth(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ u0: Double = 0, _ u1: Double = 1, _ v0: Double = 0, _ v1: Double = 1)
        -> [V2]
    {
        let top = (0...16).map { i -> V2 in
            let u = u0 + (u1 - u0) * Double(i) / 16; return V2(x + w * u, y + wave(u, h) + h * v0)
        }
        return top
            + (0...16).reversed().map { i -> V2 in
                let u = u0 + (u1 - u0) * Double(i) / 16; return V2(x + w * u, y + wave(u, h) + h * v1)
            }
    }
    func pole(_ x: Double, _ y0: Double, _ y1: Double) {
        sew([V2(x - 1.1, y0), V2(x + 1.1, y0), V2(x + 1.1, y1), V2(x - 1.1, y1)], cream, along: V2(1, 0.25), edge: 0.9, row: 99)
    }
    let down = V2(0.06, 1)
    /// A shaggy outline.
    func spiky(_ m: V2, _ a: Double, _ b: Double, _ count: Int, _ long: Double) -> [V2] {
        (0..<count * 2).map { i in
            let t = Double(i) / Double(count) * .pi, o = i % 2 == 0 ? 0 : long * (0.5 + hash(Double(i), 5));
            return m + V2(cos(t) * (a - 3 + o), sin(t) * (b - 3 + o) + (i % 2 == 0 ? 0 : 1.5))
        }
    }
    switch motif {
    case .hill:
        func hill(_ cx: Double, _ top: Double, _ w: Double) -> [V2] {
            var line: [V2] = []
            for i in -25...25 {
                let t = Double(i) / 25, rise = pow(max(0, cos(t * Double.pi / 2)), 0.9); line.append(V2(cx + w * t, 86 - (86 - top) * rise))
            }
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
        sew(
            [V2(47, 31.5), V2(54.8, 48), V2(51.5, 46.5), V2(49, 52), V2(45.5, 47), V2(41, 50.5), V2(41.5, 46)], cream, along: V2(0.1, 1),
            edge: 1, row: 99)
        flag(V2(47, 33), pole: 18.5, 15, 10)
    case .stopwatch:  // against the clock
        sew(bar(V2(47, 15), V2(47, 26), 7), cream, along: V2(1, 0.1), row: 99)
        sew(bar(V2(62, 35), V2(70, 27), 5.4), cream, along: V2(1, -1), row: 99)
        sew(circle(47, 50, 27), cream, along: V2(0.2, 1), row: 7, lift: 0.42)
        sew(circle(47, 50, 21.5), deep, along: V2(-0.3, 1), row: 7, lift: 0.1)
        pole(38, 37, 64)
        sew(cloth(39.5, 38, 21, 13.5), cream, along: down, edge: 1.2, row: 99, lift: 0.4)
        sew([V2(39.9, 39.4), V2(49, 45.5), V2(39.9, 51.6)], dye * 0.72, along: down, edge: 0.8, row: 99, lift: 0.2)
    case .brush:  // half coloured in
        pole(20, 22, 74)
        sew(cloth(21.5, 24, 48, 31), cream, along: down, edge: 1.3, row: 99, lift: 0.42)
        sew(cloth(21.5, 24, 48, 31, 0.02, 0.34, 0.03, 0.97), deep, along: down, edge: 1, row: 99, lift: 0.15)
        sew(cloth(21.5, 24, 48, 31, 0.35, 0.665, 0.03, 0.97), pale, along: down, edge: 1, row: 99, lift: 0.15)
        sew(bar(V2(79, 76), V2(65.5, 58.5), 3.4, 5.2), cream, along: V2(-0.61, -0.79), edge: 1.2, row: 99, lift: 0.5)
        sew(bar(V2(65.5, 58.5), V2(62.8, 55), 5.6), deep, along: V2(-0.79, 0.61), edge: 0.8, row: 99, lift: 0.4)
        sew(
            [V2(65.2, 53.2), V2(60.6, 56.8), V2(56.6, 51.5), V2(55.2, 45.6), V2(60.4, 47.8)], pale, along: V2(-0.61, -0.79), edge: 1.4,
            row: 99, lift: 0.4)
    case .question:  // whose is it?
        pole(21, 21, 76)
        sew(cloth(22.5, 23, 50, 34), cream, along: down, edge: 1.4, row: 99, lift: 0.42)
        var hook: [V2] = []; let m = V2(47.5, 34.5)
        for i in 0...22 { let t = (-200 + Double(i) / 22 * 250) * .pi / 180; hook.append(m + V2(cos(t), sin(t)) * 7.2) }
        for i in (0...22).reversed() { let t = (-200 + Double(i) / 22 * 250) * .pi / 180; hook.append(m + V2(cos(t), sin(t)) * 2.8) }
        sew(hook, deep, along: V2(1, 0.4), edge: 0.9, row: 99, lift: 0.2)
        sew(
            [V2(48.6, 36.3), V2(53, 39.4), V2(49.9, 42.6), V2(49.8, 46), V2(45.4, 46), V2(45.4, 41.2)], deep, along: V2(1, 0.4), edge: 0.8,
            row: 99, lift: 0)
        sew(circle(47.6, 50.4, 2.7), deep, along: V2(1, 0.2), edge: 0.9, row: 99, lift: 0.2)
    case .twins:  // back to back
        for (x, w) in [(44.2, -28.0), (49.8, 28.0)] {
            pole(x, 25, 74); let f = w < 0 ? -1.0 : 1.0
            sew(cloth(x + 1.4 * f, 27, w, 21), cream, along: down, edge: 1.3, row: 99, lift: 0.42)
            sew(
                cloth(x + 1.4 * f, 27, w, 21, 0.03, 0.97, 0.36, 0.66), w < 0 ? deep : pale, along: V2(1, 0.05), edge: 0.8, row: 99,
                lift: 0.15)
        }
    case .seam:  // sewn together from others
        pole(20, 22, 74)
        sew(cloth(21.5, 24, 50, 33, 0, 1, 0, 0.5), cream, along: down, edge: 1.2, row: 99, lift: 0.42)
        sew(cloth(21.5, 24, 50, 33, 0, 1, 0.5, 1), pale, along: V2(1, 0.12), edge: 1.2, row: 99, lift: 0.42)
        sew([V2(21.6, 25.6), V2(43, 42), V2(21.6, 57)], deep, along: V2(0.5, 1), edge: 1.2, row: 99, lift: 0.3)
        for i in 0..<5 {
            let u = 0.47 + Double(i) * 0.105, x = 21.5 + 50 * u, y = 24 + wave(u, 33) + 16.5;
            sew(bar(V2(x, y - 2.4), V2(x + 0.5, y + 2.4), 1.3), dye * 0.5, along: V2(0.1, 1), edge: 0.5, row: 99, lift: 0.3)
        }
        var thread: [V2] = [], back: [V2] = []
        for i in 0...24 {
            let t = Double(i) / 24, u = 1 - t,
                q = V2(67, 44) * (u * u * u) + V2(86, 40) * (3 * u * u * t) + V2(84, 62) * (3 * u * t * t) + V2(75.4, 55.7) * (t * t * t)
            ; thread.append(q + V2(0.45, -0.45)); back.insert(q - V2(0.45, -0.45), at: 0)
        }
        sew(thread + back, dye * 0.5, along: V2(0.5, 1), edge: 0.5, row: 99, lift: 0.3)
        sew(bar(V2(56, 78), V2(76, 55), 0.7, 2.4), cream, along: V2(0.66, -0.75), edge: 0.7, row: 99, lift: 0.5)
    case .map:  // folded in three, with a way across it to where the flag belongs
        // The height of the folds: the two in the middle and the edges at the sides.
        let xs = [17.0, 37.0, 57.0, 77.0], tops = [45.5, 51.5, 45.5, 51.5], tall = 25.0
        for i in 0..<3 {
            sew(
                [V2(xs[i], tops[i]), V2(xs[i + 1], tops[i + 1]), V2(xs[i + 1], tops[i + 1] + tall), V2(xs[i], tops[i] + tall)],
                i == 1 ? pale : cream, along: V2(0.05, 1), edge: 1.2, row: 99, lift: 0.42)
        }
        /// A point on the paper, which goes up and down with the folds.
        func on(_ x: Double, _ y: Double) -> V2 {
            let i = min(max(Int((x - xs[0]) / 20), 0), 2)
            return V2(x, tops[i] + (tops[i + 1] - tops[i]) * (x - xs[i]) / 20 + y)
        }
        sew(
            [on(17.9, 1.2), on(29, 1.2), on(31, 4.5), on(27, 8), on(22, 8.6), on(17.9, 11.5)], pale, along: V2(0.3, 1), edge: 1, row: 99,
            lift: 0.12)
        sew(
            [on(76.1, 23.8), on(61.5, 23.8), on(60, 19), on(64.5, 14.5), on(70, 14), on(76.1, 8.5)], pale, along: V2(0.3, 1), edge: 1,
            row: 99, lift: 0.12)
        for (a, b) in [(V2(21, 18.6), V2(25.4, 16.8)), (V2(29, 16), V2(33.4, 16.2)), (V2(38.6, 16.2), V2(43, 14.6))] {
            sew(bar(on(a.x, a.y), on(b.x, b.y), 2.4), deep, along: V2(0.1, 1), edge: 0.7, row: 99, lift: 0.2)
        }
        flag(on(47.5, 12.5), pole: 42, 25, 16.5)
    case .jaws:  // the flag is the bait
        let gum = dye * 0.07
        sew(spiky(V2(47, 47), 34, 35, 40, 5.5), dye * 0.3, along: V2(0.05, 1), edge: 1.6, row: 9, lift: 0.4)
        for f in [-1.0, 1.0] {
            func at(_ x: Double, _ y: Double) -> V2 { V2(47 + f * x, y) }
            sew(
                loop([at(5, 36), at(12, 29.5), at(24.5, 24.5), at(22, 33.5), at(14, 38)], 0.12), cream, along: V2(0.3 * f, 1), edge: 1,
                row: 99, lift: 0.25)
            sew(
                loop([at(12.6, 28.8), at(15.2, 32), at(14.4, 38), at(11.8, 34)], 0.16), dye * 0.06, along: V2(0.1, 1), edge: 0.6, row: 99,
                lift: 0)
        }
        sew(
            loop(
                [
                    V2(15.5, 44), V2(31, 47), V2(47, 47.5), V2(63, 47), V2(78.5, 44), V2(74, 62), V2(62, 75.5), V2(47, 79.5), V2(32, 75.5),
                    V2(20, 62)
                ], 0.16), gum, along: V2(1, 0.1), edge: 1, row: 99, lift: 0)
        flag(V2(42.5, 71.5), pole: 18.5, 14.5, 9)
        for (x, w, h) in [
            (18.5, 5.5, 7.5), (25.5, 7, 14.5), (33, 6, 9), (40, 6, 7), (47, 6.4, 8), (54, 6, 7), (61, 6, 9), (68.5, 7, 14.5),
            (75.5, 5.5, 7.5)
        ] {
            let y = 46.2 + (1 - pow((x - 47) / 31, 2)) * 1.6 - abs(x - 47) / 31 * 1.6
            sew(
                loop(
                    [V2(x - w / 2, y), V2(x + w / 2, y), V2(x + w * 0.16, y + h * 0.7), V2(x, y + h), V2(x - w * 0.3, y + h * 0.55)], 0.05),
                cream, along: V2(0.08, 1), edge: 1.3, row: 99, lift: 0.5)
        }
        for (x, w, h) in [
            (24.5, 5.5, 8.0), (30.5, 6.5, 12.5), (37, 6, 7.5), (57, 6, 7.5), (63.5, 6.5, 12.5), (69.5, 5.5, 8.0), (50.5, 6, 6.5),
            (43.5, 6, 6.5)
        ] {
            let y = 79 - pow(abs(x - 47) / 28, 2.4) * 15
            sew(
                loop(
                    [V2(x - w / 2, y), V2(x - w * 0.2, y - h * 0.6), V2(x, y - h), V2(x + w * 0.25, y - h * 0.55), V2(x + w / 2, y)], 0.05),
                cream, along: V2(0.08, 1), edge: 1.3, row: 99, lift: 0.5)
        }
    }
    // The overlocked rim, sewn on last.
    s.add(shadow: 0.34, offset: V2(0.5, 0.9), blur: 1) { p in
        let q = p - c, r = simd_length(q), a = atan2(q.y, q.x), mid = R - rim / 2, k = (r - mid) / (rim / 2), turn = a * 104 + k * 1.3,
            rib = cos(turn)
        guard abs(k) < 1 + 0.05 * rib else { return .zero }
        let out = q / r, side = V2(-out.y, out.x), n2 = out * k * 0.95 + side * sin(turn) * 0.55
        return V4(
            lit(
                cream * (0.82 + 0.18 * rib), simd_normalize(V3(n2.x, n2.y, max(0.3, 1 - k * k * 0.65))), gloss: 0.12, shine: 10,
                ambient: 0.3), 1)
    }
    return s
}
/// The outline of some words, in heavy capitals, about the middle.
func lettering(_ text: String, font: String, height: Double, spacing: Double) -> [[V2]] {
    let f = CTFontCreateWithName(font as CFString, 100, nil), k = height / CTFontGetCapHeight(f)
    var shapes: [[V2]] = [], x = 0.0
    for ch in text.utf16 {
        var c = ch, g = CGGlyph(0); CTFontGetGlyphsForCharacters(f, &c, &g, 1)
        var now: [V2] = []; let from = x
        func at(_ p: CGPoint) -> V2 { V2(from + p.x * k, height / 2 - p.y * k) }
        CTFontCreatePathForGlyph(f, g, nil)?.applyWithBlock { e in
            let p = e.pointee.points
            switch e.pointee.type {
            case .moveToPoint: now = [at(p[0])]
            case .addLineToPoint: now.append(at(p[0]))
            case .addQuadCurveToPoint:
                let a = now.last!, b = at(p[0]), c = at(p[1]);
                for i in 1...8 { let t = Double(i) / 8, u = 1 - t; now.append(a * (u * u) + b * (2 * u * t) + c * (t * t)) }
            case .addCurveToPoint:
                let a = now.last!, b = at(p[0]), c = at(p[1]), d = at(p[2]);
                for i in 1...8 {
                    let t = Double(i) / 8, u = 1 - t;
                    now.append(a * (u * u * u) + b * (3 * u * u * t) + c * (3 * u * t * t) + d * (t * t * t))
                }
            case .closeSubpath: shapes.append(now)
            @unknown default: break
            }
        }
        x += CTFontGetAdvancesForGlyphs(f, .horizontal, &g, nil, 1) * k + spacing
    }
    return shapes.map { $0.map { $0 - V2((x - spacing) / 2, 0) } }
}
func outline(_ p: V2, _ shapes: [[V2]]) -> Double {  // positive inside, holes and all
    var d = Double.infinity, inside = false
    for v in shapes {
        var j = v.count - 1;
        for i in v.indices {
            d = min(d, segment(p, v[i], v[j]));
            if (v[i].y > p.y) != (v[j].y > p.y), p.x < (v[j].x - v[i].x) * (p.y - v[i].y) / (v[j].y - v[i].y) + v[i].x { inside.toggle() };
            j = i
        }
    }
    return inside ? d : -d
}
/// A ribbon to sew across the foot of a patch, in the place it has there.
func ribbon(_ text: String, middle: V2 = V2(47, 74), long: Double = 43, tall: Double = 8.6, bend: Double = 120, scale: Double = 3) -> Scene
{
    var s = Scene(V2(94, 94), scale: scale); let rim = 2.4, hub = middle - V2(0, bend), cream = hex(0xF3ECDD), ink = hex(0x1B2431)
    // It is laid out flat, with 0, 0 in the middle, and then bent round a far-off point above.
    func flat(_ p: V2) -> V2 { let q = p - hub; return V2(atan2(q.x, q.y) * bend, simd_length(q) - bend) }
    func inside(_ q: V2) -> Double {
        let r = 2.6, d = V2(abs(q.x) - long + r, abs(q.y) - tall + r);
        return r - simd_length(V2(max(d.x, 0), max(d.y, 0))) - min(max(d.x, d.y), 0)
    }
    let words = lettering(text, font: "AvenirNextCondensed-Heavy", height: 9.6, spacing: 0.9),
        box = words.joined().reduce(V2(repeating: 0)) { simd_max($0, simd_abs($1)) }
    s.add(shadow: 0.5, offset: V2(0.9, 1.9), blur: 2) { p in
        let q = flat(p); guard inside(q) > 0.5 else { return .zero }
        let t = (q.x + q.y) * 4.6, n3 = simd_normalize(V3(0.2 * cos(t), 0.2 * cos(t) + q.y / tall * 0.25, 1))
        return V4(lit(ink * (0.9 + 0.12 * sin(t) + 0.06 * sin((q.x - q.y) * 9)), n3, gloss: 0.04, shine: 8), 1)
    }
    s.add(shadow: 0.35, offset: V2(0.4, 0.6), blur: 0.6) { p in
        let q = flat(p); guard abs(q.x) < box.x + 1, abs(q.y) < box.y + 1 else { return .zero }
        let gap = 0.62, i = floor((q.x * 0.985 + q.y * 0.17) / gap), d = outline(q, words);
        guard d > (hash(i, 3) - 0.5) * 0.12 else { return .zero }
        let e = 0.06, gx = (outline(q + V2(e, 0), words) - outline(q - V2(e, 0), words)) / (2 * e),
            gy = (outline(q + V2(0, e), words) - outline(q - V2(0, e), words)) / (2 * e)
        let k = ((q.x * 0.985 + q.y * 0.17) / gap - i) * 2 - 1, round = smooth(0.7, 0, d)
        return V4(
            lit(
                cream * (1 - 0.18 * k * k + 0.08 * (hash(i, 11) - 0.5)),
                simd_normalize(V3(-gx * round * 0.6 + k * 0.35, -gy * round * 0.6, 1)), gloss: 0.1, shine: 12, ambient: 0.36), 1)
    }
    s.add(shadow: 0.3, offset: V2(0.3, 0.6), blur: 0.7) { p in
        let q = flat(p), d = inside(q), k = (rim / 2 - d) / (rim / 2), across = abs(q.y) - tall > abs(q.x) - long
        let run = across ? q.x * (q.y > 0 ? 1 : -1) : q.y * (q.x > 0 ? -1 : 1) + 0.3, turn = run * 2 * .pi / 1.7 + k * 1.3, rib = cos(turn)
        guard abs(k) < 1 + 0.05 * rib else { return .zero }
        let away = across ? V2(0, q.y > 0 ? 1 : -1) : V2(q.x > 0 ? 1 : -1, 0), side = V2(-away.y, away.x),
            n2 = away * k * 0.95 + side * sin(turn) * 0.55
        return V4(
            lit(
                cream * (0.82 + 0.18 * rib), simd_normalize(V3(n2.x, n2.y, max(0.3, 1 - k * k * 0.65))), gloss: 0.12, shine: 10,
                ambient: 0.3), 1)
    }
    return s
}
/// A padlock to sew over the lower right of a patch, in the place it has there. It is on dark cloth cut to its shape, to stand out from
/// cream thread.
func padlock(middle m: V2 = V2(74.6, 70.4), size k: Double = 1.05, scale: Double = 3) -> Scene {
    var s = Scene(V2(94, 94), scale: scale); let cream = hex(0xF3ECDD), ink = hex(0x1B2431)
    func arc(_ o: V2, _ r: Double, _ from: Double, _ to: Double) -> [V2] {
        (0...20).map { i -> V2 in
            let turn: Double = from + (to - from) * Double(i) / 20, a: Double = turn * .pi / 180; return o + V2(cos(a), sin(a)) * r
        }
    }
    func body(_ grow: Double) -> [V2] {
        let w = 11.5 * k + grow, h = 9 * k + grow, r = 2.6 * k + grow * 0.7, o = m + V2(0, 6.5 * k)
        let corners: [(V2, Double)] = [(V2(1, -1), -90), (V2(1, 1), 0), (V2(-1, 1), 90), (V2(-1, -1), 180)]
        return corners.flatMap { c, a in arc(o + c * V2(w - r, h - r), r, a, a + 90) }
    }
    func shackle(_ grow: Double) -> [V2] {
        let o = m - V2(0, 6.5 * k), big = 8.3 * k + grow, little = 4.4 * k - grow, foot = m.y + k
        let outside = [V2(m.x + big, foot)] + arc(o, big, 0, -180) + [V2(m.x - big, foot)]
        let inside = [V2(m.x - little, foot)] + arc(o, little, -180, 0) + [V2(m.x + little, foot)]
        return outside + inside
    }
    let cloth = [body(2.4), shackle(2.4)], hole = m + V2(0, 5 * k)
    s.add(shadow: 0.5, offset: V2(0.9, 1.9), blur: 2) { p in
        let d = cloth.map { poly(p, $0) }.max()!; guard d > 0 else { return .zero }
        let t = (p.x + p.y) * 4.6, weave = 0.9 + 0.12 * sin(t) + 0.06 * sin((p.x - p.y) * 9), hem = 1 + 0.5 * smooth(0.9, 0, d)
        return V4(lit(ink * (weave * hem), simd_normalize(V3(0.2 * cos(t), 0.2 * cos(t), 1)), gloss: 0.04, shine: 8), 1)
    }
    s.sew(shackle(0), cream, along: V2(1, 0.25), edge: 1.2, row: 99, lift: 0.4)
    s.sew(body(0), cream, along: V2(0.08, 1), edge: 1.4, row: 99, lift: 0.5)
    s.sew(
        arc(hole, 2.7 * k, 130, 410) + [hole + V2(2.1, 6) * k, hole + V2(-2.1, 6) * k], ink, along: V2(1, 0.2), edge: 0.7, row: 99,
        lift: 0.1)
    return s
}
let out = URL(filePath: CommandLine.arguments[1]), slate = 0x35506B
// The games are under the names they have in the code. Flaggle is the headline, so its patch is shown larger.
let all: [(String, Motif, Int, Double)] = [
    ("levels/easy", .hill, 0x2C5499, 3), ("levels/medium", .mountain, 0x23784F, 3), ("levels/hard", .summit, 0xB23A33, 3),
    ("games/flaggle", .stopwatch, slate, 4), ("games/learn", .brush, slate, 3), ("games/cards", .question, slate, 3),
    ("games/pairs", .twins, slate, 3), ("games/generator", .seam, slate, 3), ("games/orienteering", .map, slate, 3),
    ("games/gauntlet", .jaws, slate, 3)
]
for folder in ["levels", "games", "gauntlet"] {
    try FileManager.default.createDirectory(at: out.appending(path: folder), withIntermediateDirectories: true)
}
for (name, motif, dye, scale) in all { try patch(motif, dye: hex(dye), scale: scale).png().write(to: out.appending(path: name + ".png")) }
try ribbon("FLAWLESS").png().write(to: out.appending(path: "levels/flawless.png"))
try ribbon("CLEARED", long: 40).png().write(to: out.appending(path: "games/cleared.png"))
try padlock().png().write(to: out.appending(path: "games/padlock.png"))

// MARK: The beast, in parts, for the page that leads into The Gauntlet. They are drawn there at 1.8 points to a unit.
// `Hoist/Rendering/BeastView.swift` and `web/js/beast.js` put it together.
let bone = hex(0xF3ECDD), dyed = hex(slate)
func save(_ s: Scene, _ name: String) throws { try s.png().write(to: out.appending(path: "gauntlet/\(name).png")) }

/// A fang about x, w wide and h long, from y towards `way`: 1 is down and -1 is up. `lean` is how far its point goes to the side.
func fang(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ lean: Double, way: Double) -> [V2] {
    func at(_ a: Double, _ b: Double) -> V2 { V2(x + a * w, y + b * h * way) }
    return loop(
        [
            at(-0.5, 0), at(0, -0.03), at(0.5, 0), at(0.44 + lean * 0.15, 0.3), at(0.24 + lean * 0.6, 0.68), at(lean, 1),
            at(-0.2 + lean * 0.5, 0.66), at(-0.42 + lean * 0.12, 0.3)
        ], 0.13)
}
for (name, w, h, lean) in [("a", 13.0, 18.0, 0.05), ("b", 15, 26, -0.08), ("c", 18, 42, 0.1), ("d", 14, 21, -0.04)] {
    var top = Scene(V2(w + 10, h + 10), scale: 5.4), low = Scene(V2(w * 0.94 + 10, h * 0.92 + 10), scale: 5.4)
    top.sew(fang(w / 2 + 5, 5, w, h, lean, way: 1), bone, along: V2(0.05, 1), edge: 2.6, row: 26, lift: 0.55)
    low.sew(fang(w * 0.47 + 5, h * 0.92 + 5, w * 0.94, h * 0.92, -lean, way: -1), bone, along: V2(-0.05, 1), edge: 2.6, row: 26, lift: 0.55)
    try save(top, "top-" + name); try save(low, "low-" + name)
}
for (name, f) in [("eye-l", -1.0), ("eye-r", 1.0)] {
    var eye = Scene(V2(74, 48), scale: 5.4)
    func at(_ x: Double, _ y: Double) -> V2 { V2(37 + f * (x - 14.7) * 3.05, 26 + (y - 31.6) * 3) }
    eye.sew(
        loop([at(4.6, 36.4), at(12, 29.2), at(25, 24.1), at(22.4, 33.6), at(14, 38.4)], 0.12), hex(0x07090D), along: V2(0.3 * f, 1),
        edge: 1, row: 99, lift: 0.3)
    eye.sew(
        loop([at(5.4, 35.8), at(12.1, 29.9), at(24, 25.1), at(21.6, 33.1), at(14, 37.5)], 0.12), bone, along: V2(0.3 * f, 1), edge: 2.4,
        row: 15, lift: 0.2)
    try save(eye, name)
}
var pupil = Scene(V2(16, 34), scale: 5.4)
pupil.sew(
    loop([V2(8, 2), V2(12.2, 13), V2(11.6, 22), V2(8, 32), V2(4.2, 21), V2(4.6, 12)], 0.17), hex(0x0A0D13), along: V2(0.1, 1), edge: 1.6,
    row: 99, lift: 0)
try save(pupil, "pupil")

/// Something worked out for each pixel, a little finer than that.
func fine(_ w: Int, _ h: Int, _ f: (Double, Double) -> V4) -> Scene {
    var s = Scene(V2(Double(w), Double(h)), scale: 1); let n = 3
    for y in 0..<h {
        for x in 0..<w {
            var c = V4.zero
            for i in 0..<n {
                for j in 0..<n {
                    let v = f(Double(x) + (Double(i) + 0.5) / Double(n), Double(y) + (Double(j) + 0.5) / Double(n));
                    c += V4(v.x * v.w, v.y * v.w, v.z * v.w, v.w)
                }
            }
            s.sheet.px[y * w + x] = c / Double(n * n)
        }
    }
    return s
}
// Two cloths that can be laid side by side for ever, at three pixels to a point: twill, and fur in long upright stitches.
try save(
    fine(240, 240) { a, b in
        let t = (a + b) * 2 * .pi / 8, weave = 0.74 + 0.1 * sin(t) + 0.03 * sin((a - b) * 2 * .pi / 6)
        return V4(lit(dyed * weave, simd_normalize(V3(0.2 * cos(t), 0.2 * cos(t), 1)), gloss: 0.04, shine: 8), 1)
    }, "twill")
try save(
    fine(256, 384) { a, b in
        let col = floor(a / 4), k = (a / 4 - col) * 2 - 1, l = b / 48 + hash(col, 7), part = l - floor(l),
            nick = smooth(4, 0, min(part, 1 - part) * 48), each = hash(col, floor(l).truncatingRemainder(dividingBy: 8))
        let tip: Double = (part < 0.5 ? -0.25 : 0.25) * nick,
            shade: Double = 1 - 0.28 * k * k - 0.12 * nick + 0.18 * (hash(col, 11) - 0.5) + 0.1 * (each - 0.5)
        return V4(lit(dyed * (0.2 * shade), simd_normalize(V3(k * 0.55, tip, 1)), gloss: 0.07, shine: 12, ambient: 0.34), 1)
    }, "fur")

// An overlocked edge for a button of any size, at three pixels to a point. The corners are 90 pixels and the middle can be repeated: there
// is a rib every 9.
let rib = 9.0, turning = rib * 10 * 2 / .pi, centre = 81.0, all3 = 252.0
func edging(_ x: Double, _ y: Double) -> (k: Double, run: Double, away: V2) {
    let q = V2(x - all3 / 2, y - all3 / 2), far = all3 / 2 - centre, d = V2(abs(q.x) - far, abs(q.y) - far), sx = q.x < 0 ? -1.0 : 1.0,
        sy = q.y < 0 ? -1.0 : 1.0
    if d.x > 0, d.y > 0 {
        let r = simd_length(d), a = atan2(d.y, d.x);
        return ((r - turning) / 7.5, a / (.pi / 2) * rib * 10 * (sx * sy), V2(d.x / r * sx, d.y / r * sy))
    }
    return d.y > d.x ? ((d.y - turning) / 7.5, q.x * -sy, V2(0, sy)) : ((d.x - turning) / 7.5, q.y * sx, V2(sx, 0))
}
var frame = fine(Int(all3), Int(all3)) { x, y in  // its shadow, to each side of it
    let e = edging(x - 1.5, y - 4), d = abs(e.k); return V4(0, 0, 0, 0.62 * smooth(2.1, 0.7, d))
}
let cord = fine(Int(all3), Int(all3)) { x, y in
    let e = edging(x, y), k = e.k, turn = e.run / rib * 2 * .pi + k * 1.3, rise = cos(turn);
    guard abs(k) < 1 + 0.05 * rise else { return .zero }
    let side = V2(-e.away.y, e.away.x), n2 = e.away * k * 0.95 + side * sin(turn) * 0.55
    return V4(
        lit(bone * (0.82 + 0.18 * rise), simd_normalize(V3(n2.x, n2.y, max(0.3, 1 - k * k * 0.65))), gloss: 0.12, shine: 10, ambient: 0.3),
        1)
}
for i in frame.sheet.px.indices { frame.sheet.px[i] = cord.sheet.px[i] + frame.sheet.px[i] * (1 - cord.sheet.px[i].w) }
try save(frame, "frame")

// The bite: a wall of fangs from above and another from below, which can be repeated from side to side.
for (name, way) in [("wall-top", 1.0), ("wall-low", -1.0)] {
    var wall = Scene(V2(130, 84), scale: 4)
    for (x, w, h, lean) in [
        (0.0, 24.0, 58.0, 0.04), (22, 22, 40, -0.06), (43.5, 23, 66, 0.07), (65, 22, 44, -0.03), (87, 24, 60, 0.05), (109, 22, 38, -0.05)
    ] {
        let x = way > 0 ? x : 141 - x
        for x in [x, x - 130, x + 130] where x > -14 && x < 144 {
            wall.sew(fang(x, way > 0 ? -3 : 87, w, h, lean, way: way), bone, along: V2(0.05, 1), edge: 3, row: 30, lift: 0.55)
        }
    }
    try save(wall, name)
}
try save(ribbon("CLEARED", long: 40, scale: 8), "cleared")
