import CoreGraphics
import Foundation

/// A flag turned into a colouring sheet: which area is under a finger, and how it looks half done.
final class PaintSheet {
    static let blank = RGB(0.85, 0.88, 0.91)
    static let outline = RGB(0.45, 0.50, 0.55)

    let drawing: FlagDrawing
    var regions: [FlagArt.Region] { drawing.art.regions }

    private struct Piece {
        let shape: Int
        let region: Int?
        let fill: CGPath?
        let evenOdd: Bool
        let stroke: CGPath?
        let box: CGRect

        init(shape: Int, region: Int?, fill: CGPath?, evenOdd: Bool, stroke: CGPath?) {
            (self.shape, self.region, self.fill, self.evenOdd, self.stroke) = (shape, region, fill, evenOdd, stroke)
            box = (fill?.boundingBoxOfPath ?? .null).union(stroke?.boundingBoxOfPath ?? .null)
        }
    }

    private let pieces: [Piece]
    private lazy var found = findAnchors()
    private var anchors: [CGPoint] { found.anchors }
    /// How far a small area may reach for a tap without making its background impossible to hit.
    private var grab: Double { found.grab }

    init(_ drawing: FlagDrawing) {
        self.drawing = drawing
        let art = drawing.art
        var whole: [Int: Int] = [:], split: [Int: [Int: Int]] = [:]
        for (r, region) in art.regions.enumerated() {
            for p in region.paths {
                if let s = region.sub { split[p, default: [:]][s] = r } else { whole[p] = r }
            }
        }
        var out: [Piece] = []
        for i in drawing.paths.indices {
            let s = art.paths[i], path = drawing.paths[i], eo = s.eo != nil
            var stroked: CGPath?
            if s.s != nil {
                stroked = path.copy(
                    strokingWithWidth: s.w ?? 1, lineCap: s.lc == "round" ? .round : s.lc == "square" ? .square : .butt,
                    lineJoin: s.lj == "round" ? .round : s.lj == "bevel" ? .bevel : .miter, miterLimit: s.ml ?? 4)
            }
            if let subs = split[i] {
                for (k, sub) in path.subpaths.enumerated() {
                    out.append(Piece(shape: i, region: subs[k], fill: sub, evenOdd: eo, stroke: nil))
                }
            } else {
                out.append(Piece(shape: i, region: whole[i], fill: s.f == nil ? nil : path, evenOdd: eo, stroke: stroked))
            }
        }
        pieces = out
    }

    /// Topmost paintable area at a point, forgiving small misses.
    func region(at p: CGPoint, slop: CGFloat = 26) -> Int? { nearest(p, min(slop, grab)) }

    private func nearest(_ p: CGPoint, _ slop: CGFloat) -> Int? {
        if let hit = exact(p), regions[hit].area < 0.09 { return hit }
        // A nearby small area (a star, a thin stripe) wins over the big field around it.
        var best: Int?
        for ring in [slop * 0.5, slop] {
            for k in 0..<12 {
                let a = Double(k) * .pi / 6
                if let r = exact(CGPoint(x: p.x + ring * cos(a), y: p.y + ring * sin(a))), regions[r].area < 0.03 {
                    if best == nil || regions[r].area < regions[best!].area { best = r }
                }
            }
            if best != nil { return best }
        }
        return exact(p)
    }

    fileprivate func exact(_ p: CGPoint) -> Int? {
        for piece in pieces.reversed() where piece.box.contains(p) {
            let s = drawing.art.paths[piece.shape]
            let hit = (piece.fill?.contains(p, using: piece.evenOdd ? .evenOdd : .winding) ?? false) || (piece.stroke?.contains(p) ?? false)
            guard hit,
                (s.c ?? []).allSatisfy({ drawing.clips[$0].contains(p, using: drawing.art.clips[$0].eo == nil ? .winding : .evenOdd) })
            else { continue }
            return piece.region
        }
        return nil
    }

    /// Draws the sheet. `paint` holds the player's colour for each area.
    func draw(in ctx: CGContext, paint: [Int: RGB]) {
        for piece in pieces {
            let s = drawing.art.paths[piece.shape]
            ctx.saveGState()
            drawing.applyClips(of: piece.shape, in: ctx)
            let color: RGB
            if let r = piece.region {
                color = paint[r] ?? Self.blank
            } else {
                // Detail too fine to colour is printed on the sheet in grey.
                color = (s.f ?? s.s ?? Self.blank).grey.mixed(with: Self.blank, 0.55)
            }
            if let f = piece.fill {
                ctx.addPath(f)
                ctx.setFillColor(color.cgColor())
                ctx.fillPath(using: piece.evenOdd ? .evenOdd : .winding)
            }
            if let k = piece.stroke {
                // An outline in a second colour stays neutral, or it would give the answer away.
                let two = piece.fill != nil && s.f.map { $0.distance(to: s.s!) > 0.25 } ?? false
                ctx.addPath(k)
                ctx.setFillColor((two ? Self.outline : color).cgColor())
                ctx.fillPath()
            }
            if piece.region != nil {
                ctx.setStrokeColor(Self.outline.cgColor())
                ctx.setLineWidth(3)
                if let f = piece.fill { ctx.addPath(f); ctx.strokePath() }
                if piece.fill == nil, let k = piece.stroke { ctx.addPath(k); ctx.strokePath() }
            }
            ctx.restoreGState()
        }
    }

    /// True colours plus believable wrong ones, in a fixed but scrambled order.
    func palette(seed: UInt64) -> [RGB] {
        var rng = Seeded(seed)
        var out: [RGB] = []
        for r in regions where !out.contains(r.color) { out.append(r.color) }
        let goal = max(6, out.count + 2)
        for c in Self.decoys.shuffled(using: &rng) where out.count < goal {
            if out.allSatisfy({ $0.distance(to: c) > 0.55 }) { out.append(c) }
        }
        return out.shuffled(using: &rng)
    }

    private static let decoys = [
        "#ce1126", "#ffffff", "#000000", "#009b3a", "#fcd116", "#0038a8", "#5eb6e4", "#ff7900", "#7b1634", "#003d1f"
    ].map(RGB.init(hex:))
}

/// Small repeatable random source, so a round or a design can be rebuilt exactly.
struct Seeded: RandomNumberGenerator {
    private var state: UInt64
    init(_ seed: UInt64) { state = seed &+ 0x9E3779B97F4A7C15 }
    mutating func next() -> UInt64 {
        state = state &+ 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

extension PaintSheet {
    /// The roomiest spot in an area, for placing a mark on it.
    func anchor(_ r: Int) -> CGPoint { anchors[r] }

    /// Finds the point of every area that lies furthest from its edges, from one coarse map of the flag.
    fileprivate func findAnchors() -> (anchors: [CGPoint], grab: Double) {
        let size = drawing.art.size, w = 66, h = 44
        let sx = size.width / Double(w), sy = size.height / Double(h)
        func spot(_ x: Int, _ y: Int) -> CGPoint { CGPoint(x: (Double(x) + 0.5) * sx, y: (Double(y) + 0.5) * sy) }
        var map = [Int](repeating: -1, count: w * h)
        for y in 0..<h { for x in 0..<w { map[y * w + x] = exact(spot(x, y)) ?? -1 } }

        // Distance to the nearest cell of another area, swept down and then back up.
        var room = [Double](repeating: 0, count: w * h)
        func near(_ x: Int, _ y: Int, _ dx: Int, _ dy: Int) -> Double {
            let nx = x + dx, ny = y + dy, step = hypot(Double(dx) * sx, Double(dy) * sy)
            guard nx >= 0, ny >= 0, nx < w, ny < h, map[ny * w + nx] == map[y * w + x] else { return step / 2 }
            return room[ny * w + nx] + step
        }
        for y in 0..<h {
            for x in 0..<w {
                room[y * w + x] = min(near(x, y, -1, 0), near(x, y, 0, -1), near(x, y, -1, -1), near(x, y, 1, -1))
            }
        }
        for y in (0..<h).reversed() {
            for x in (0..<w).reversed() {
                room[y * w + x] = min(room[y * w + x], near(x, y, 1, 0), near(x, y, 0, 1), near(x, y, 1, 1), near(x, y, -1, 1))
            }
        }

        let anchors: [CGPoint] = regions.indices.map { r in
            if let best = map.indices.filter({ map[$0] == r }).max(by: { room[$0] < room[$1] }) { return spot(best % w, best / w) }
            // Too small for the map: look closely inside its own outline.
            let boxes = pieces.filter { $0.region == r }.compactMap { ($0.fill ?? $0.stroke)?.boundingBoxOfPath }
            for b in boxes {
                for n in [5, 15, 45] {
                    for y in 0..<n {
                        for x in 0..<n {
                            let p = CGPoint(
                                x: b.minX + (Double(x) + 0.5) / Double(n) * b.width, y: b.minY + (Double(y) + 0.5) / Double(n) * b.height)
                            if exact(p) == r { return p }
                        }
                    }
                }
            }
            return boxes.first.map { CGPoint(x: $0.midX, y: $0.midY) } ?? .zero
        }
        // Shrink the reach of small areas until no background is lost behind them, as Ethiopia's disc is behind its star.
        var grab = size.width * 0.04
        while grab > size.width * 0.002, regions.indices.contains(where: { nearest(anchors[$0], grab) != $0 }) { grab *= 0.7 }
        return (anchors, grab)
    }
}
