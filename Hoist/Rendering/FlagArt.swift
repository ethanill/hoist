import CoreGraphics
import Foundation

/// A colour as stored in the flag files, e.g. "#ce1126".
struct RGB: Hashable, Sendable, Codable {
    var r: Double, g: Double, b: Double

    init(_ r: Double, _ g: Double, _ b: Double) { self.r = r; self.g = g; self.b = b }

    init(hex: String) {
        let v = UInt32(hex.drop { $0 == "#" }, radix: 16) ?? 0
        self.init(Double(v >> 16 & 255) / 255, Double(v >> 8 & 255) / 255, Double(v & 255) / 255)
    }

    init(from decoder: Decoder) throws {
        self.init(hex: try decoder.singleValueContainer().decode(String.self))
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(hex)
    }

    var hex: String {
        String(format: "#%02x%02x%02x", Int((r * 255).rounded()), Int((g * 255).rounded()), Int((b * 255).rounded()))
    }

    /// Relative luminance (WCAG).
    var luminance: Double {
        func lin(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
    }

    func contrast(with other: RGB) -> Double {
        let a = luminance, b = other.luminance
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    /// Perceptual-ish distance ("redmean"), 0...~3.
    func distance(to o: RGB) -> Double {
        let m = (r + o.r) / 2, dr = r - o.r, dg = g - o.g, db = b - o.b
        return ((2 + m) * dr * dr + 4 * dg * dg + (3 - m) * db * db).squareRoot()
    }

    /// Plain colour name, used for labels, VoiceOver and matching the written meanings.
    var name: String {
        if hex == "#f2a800" { return "orange" }  // Armenia's apricot, which measures as yellow
        let hi = max(r, g, b), lo = min(r, g, b), d = hi - lo
        let s = hi == 0 ? 0 : d / hi
        if hi < 0.18 { return "black" }
        if s < 0.12 { return hi > 0.85 ? "white" : hi < 0.25 ? "black" : "grey" }
        var h = hi == r ? (g - b) / d : hi == g ? 2 + (b - r) / d : 4 + (r - g) / d
        h = (h * 60 + 360).truncatingRemainder(dividingBy: 360)
        switch h {
        case 14..<44 where hi < 0.68: return "brown"
        case 14..<39: return "orange"
        case 39..<68: return "yellow"
        case 68..<178: return "green"
        case 178..<255: return "blue"
        case 255..<335: return "purple"
        default: return "red"
        }
    }

    var grey: RGB { let y = 0.299 * r + 0.587 * g + 0.114 * b; return RGB(y, y, y) }

    func cgColor(_ alpha: Double = 1) -> CGColor {
        CGColor(srgbRed: r, green: g, blue: b, alpha: alpha)
    }
}

/// One flag as flat vector paths, in a space `width` × 1000 with y pointing down.
struct FlagArt: Decodable, Sendable {
    let code: String
    let width: Double
    let height: Double
    let paths: [Shape]
    let clips: [Clip]
    /// Indexes into `paths` that make up the emblem; everything else is the field.
    let emblem: [Int]
    /// Bounding box of the emblem: x, y, width, height.
    let emblemBox: CGRect?
    /// The part of the emblem the generator borrows, and its bounding box.
    let motif: [Int]
    let motifBox: CGRect?
    /// The areas the player colours in "Colour from memory".
    let regions: [Region]

    struct Shape: Decodable, Sendable {
        let d: String
        let f: RGB?
        let fa: Double?
        let g: Gradient?
        let s: RGB?
        let sa: Double?
        let w: Double?
        let lc: String?
        let lj: String?
        let ml: Double?
        let eo: Int?
        let sf: Int?
        let c: [Int]?
    }

    struct Clip: Decodable, Sendable {
        let d: String
        let eo: Int?
    }

    struct Gradient: Decodable, Sendable {
        let m: [Double]
        let l: [Double]?
        let r: [Double]?
        let st: [Stop]

        struct Stop: Decodable, Sendable {
            let offset: Double, color: RGB, alpha: Double
            init(from decoder: Decoder) throws {
                var c = try decoder.unkeyedContainer()
                offset = try c.decode(Double.self)
                color = try c.decode(RGB.self)
                alpha = try c.decode(Double.self)
            }
        }
    }

    /// A paintable area: the shapes in it, its true colour, and how much of the flag it covers.
    struct Region: Decodable, Sendable {
        let paths: [Int]
        let color: RGB
        let area: Double
        /// Subpath of the (single) shape, when one shape holds several separate bars.
        let sub: Int?
    }

    private enum Keys: String, CodingKey { case code, w, h, paths, clips, emblem, box, motif, motifBox, regions }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        code = try c.decode(String.self, forKey: .code)
        width = try c.decode(Double.self, forKey: .w)
        height = try c.decode(Double.self, forKey: .h)
        paths = try c.decode([Shape].self, forKey: .paths)
        clips = try c.decodeIfPresent([Clip].self, forKey: .clips) ?? []
        emblem = try c.decodeIfPresent([Int].self, forKey: .emblem) ?? []
        motif = try c.decodeIfPresent([Int].self, forKey: .motif) ?? []
        func rect(_ key: Keys) throws -> CGRect? {
            try c.decodeIfPresent([Double].self, forKey: key).map { CGRect(x: $0[0], y: $0[1], width: $0[2], height: $0[3]) }
        }
        emblemBox = try rect(.box)
        motifBox = try rect(.motifBox)
        regions = try c.decodeIfPresent([Region].self, forKey: .regions) ?? []
    }

    var size: CGSize { CGSize(width: width, height: height) }
    var aspect: Double { width / height }
}

extension CGPath {
    /// Parses the converter's restricted syntax: absolute M, L, C and Z. An L may have any number of points.
    static func flag(_ d: String) -> CGPath {
        let path = CGMutablePath()
        var n: [Double] = []
        n.reserveCapacity(6)
        var cmd: UInt8 = 0

        func flush() {
            switch cmd {
            case UInt8(ascii: "M") where n.count >= 2: path.move(to: CGPoint(x: n[0], y: n[1]))
            case UInt8(ascii: "L"): for i in stride(from: 1, to: n.count, by: 2) { path.addLine(to: CGPoint(x: n[i - 1], y: n[i])) }
            case UInt8(ascii: "C") where n.count >= 6:
                path.addCurve(
                    to: CGPoint(x: n[4], y: n[5]), control1: CGPoint(x: n[0], y: n[1]),
                    control2: CGPoint(x: n[2], y: n[3]))
            case UInt8(ascii: "Z"): path.closeSubpath()
            default: break
            }
            n.removeAll(keepingCapacity: true)
        }

        var value = 0.0, scale = 0.0, negative = false, inNumber = false
        func endNumber() {
            if inNumber { n.append(negative ? -value : value) }
            value = 0; scale = 0; negative = false; inNumber = false
        }
        for ch in d.utf8 {
            switch ch {
            case 48...57:
                inNumber = true
                if scale == 0 { value = value * 10 + Double(ch - 48) } else { value += Double(ch - 48) * scale; scale /= 10 }
            case UInt8(ascii: "."): inNumber = true; scale = 0.1
            case UInt8(ascii: "-"): endNumber(); negative = true
            case UInt8(ascii: " "): endNumber()
            default: endNumber(); if cmd != 0 { flush() }; cmd = ch
            }
        }
        endNumber()
        if cmd != 0 { flush() }
        return path
    }

    /// The separate subpaths, in drawing order.
    var subpaths: [CGPath] {
        var out: [CGMutablePath] = []
        applyWithBlock { e in
            let p = e.pointee.points
            switch e.pointee.type {
            case .moveToPoint: let n = CGMutablePath(); n.move(to: p[0]); out.append(n)
            case .addLineToPoint: out.last?.addLine(to: p[0])
            case .addQuadCurveToPoint: out.last?.addQuadCurve(to: p[1], control: p[0])
            case .addCurveToPoint: out.last?.addCurve(to: p[2], control1: p[0], control2: p[1])
            case .closeSubpath: out.last?.closeSubpath()
            @unknown default: break
            }
        }
        return out
    }
}

/// Parsed paths, ready to draw. Reference type so it can be cached.
final class FlagDrawing: @unchecked Sendable {
    let art: FlagArt
    let paths: [CGPath]
    let clips: [CGPath]

    init(_ art: FlagArt) {
        self.art = art
        paths = art.paths.map { .flag($0.d) }
        clips = art.clips.map { .flag($0.d) }
    }

    /// Draws into a context whose space already matches the art (width × 1000, y down).
    /// `recolor` can swap any colour, or return nil to leave a shape out.
    func draw(in ctx: CGContext, only: Set<Int>? = nil, recolor: ((Int, RGB) -> RGB?)? = nil) {
        for i in paths.indices where only?.contains(i) ?? true {
            let s = art.paths[i]
            ctx.saveGState()
            applyClips(of: i, in: ctx)
            let fill = s.f.flatMap { recolor == nil ? $0 : recolor!(i, $0) }
            let stroke = s.s.flatMap { recolor == nil ? $0 : recolor!(i, $0) }

            func paintFill() {
                guard let fill else { return }
                if let g = s.g, recolor == nil || fill == s.f {
                    drawGradient(g, path: paths[i], evenOdd: s.eo != nil, in: ctx)
                } else {
                    ctx.addPath(paths[i])
                    ctx.setFillColor(fill.cgColor(s.fa ?? 1))
                    ctx.fillPath(using: s.eo == nil ? .winding : .evenOdd)
                }
            }
            func paintStroke() {
                guard let stroke else { return }
                configureStroke(s, in: ctx)
                ctx.addPath(paths[i])
                ctx.setStrokeColor(stroke.cgColor(s.sa ?? 1))
                ctx.strokePath()
            }
            if s.sf == nil { paintFill(); paintStroke() } else { paintStroke(); paintFill() }
            ctx.restoreGState()
        }
    }

    func applyClips(of i: Int, in ctx: CGContext) {
        for c in art.paths[i].c ?? [] {
            ctx.addPath(clips[c])
            ctx.clip(using: art.clips[c].eo == nil ? .winding : .evenOdd)
        }
    }

    func configureStroke(_ s: FlagArt.Shape, in ctx: CGContext) {
        ctx.setLineWidth(s.w ?? 1)
        ctx.setLineCap(s.lc == "round" ? .round : s.lc == "square" ? .square : .butt)
        ctx.setLineJoin(s.lj == "round" ? .round : s.lj == "bevel" ? .bevel : .miter)
        ctx.setMiterLimit(s.ml ?? 4)
    }

    private func drawGradient(_ g: FlagArt.Gradient, path: CGPath, evenOdd: Bool, in ctx: CGContext) {
        let colors = g.st.map { $0.color.cgColor($0.alpha) } as CFArray
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
            let gradient = CGGradient(colorsSpace: space, colors: colors, locations: g.st.map { CGFloat($0.offset) })
        else { return }
        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip(using: evenOdd ? .evenOdd : .winding)
        ctx.concatenate(CGAffineTransform(a: g.m[0], b: g.m[1], c: g.m[2], d: g.m[3], tx: g.m[4], ty: g.m[5]))
        let options: CGGradientDrawingOptions = [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        if let l = g.l {
            ctx.drawLinearGradient(gradient, start: CGPoint(x: l[0], y: l[1]), end: CGPoint(x: l[2], y: l[3]), options: options)
        } else if let r = g.r {
            ctx.drawRadialGradient(
                gradient, startCenter: CGPoint(x: r[3], y: r[4]), startRadius: 0,
                endCenter: CGPoint(x: r[0], y: r[1]), endRadius: r[2], options: options)
        }
        ctx.restoreGState()
    }
}
