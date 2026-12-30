import CoreGraphics
import Foundation
import simd

/// A figure in ink, hauling up a flag hand over hand. One unit tall, its feet at 0, 0 and the pole at 0.47. Down is positive.
/// The web version has the same figure in `web/js/figure.js`, and the tests hold the two together.
enum Figure {
    typealias Point = SIMD2<Double>
    /// The paper a figure is drawn on, in the same units.
    static let left = -1.80, top = -1.24, width = 2.38, height = 1.40, pole = 0.47

    /// One pull takes this many seconds, and a flag goes up in `pulls` of them. `x` counts the pulls so far.
    static let beat = 0.74, pulls = 5.0
    private static let rope = 0.455, high = -1.17, low = -0.75

    struct Stroke {
        let points: [Point]
        /// How wide the brush is, when in the drawing it is used, how dry it is, and how loose the end is in the wind.
        let width, from, dry, loose: Double
        init(_ p: [Point], _ width: Double, _ from: Double, _ dry: Double, _ loose: Double) {
            (points, self.width, self.from, self.dry, self.loose) = (p, width, from, dry, loose)
        }
    }

    static let strokes: [Stroke] = [
        // The body
        Stroke(
            [[-0.01, -0.79], [-0.10, -0.64], [-0.13, -0.45], [-0.09, -0.25], [-0.17, -0.07], [-0.42, 0], [-0.62, -0.03]], 0.135, 0, 0.45,
            0.3),
        Stroke([[0.055, -0.77], [0.045, -0.60], [-0.005, -0.43], [0.05, -0.22], [0.12, -0.06], [0.20, 0]], 0.105, 0.06, 0.35, 0.1),
        Stroke([[-0.05, -0.70], [-0.04, -0.50], [-0.04, -0.30], [0, -0.12], [0.03, 0]], 0.12, 0.1, 0.6, 0.1),
        // What trails from the hips
        Stroke(
            [[-0.09, -0.40], [-0.22, -0.20], [-0.45, -0.10], [-0.74, -0.16], [-0.98, -0.34], [-1.12, -0.62]], 0.075, 0.16, 0.75, 1),
        Stroke([[-0.08, -0.30], [-0.28, -0.07], [-0.62, 0.015], [-1.0, -0.05], [-1.35, -0.02]], 0.095, 0.2, 0.8, 0.8),
        Stroke(
            [[-0.10, -0.34], [-0.34, -0.20], [-0.60, -0.24], [-0.76, -0.42], [-0.70, -0.56], [-0.58, -0.52], [-0.60, -0.43]], 0.036, 0.3,
            0.5, 1),
        Stroke([[-0.12, -0.22], [-0.40, -0.02], [-0.85, 0.06], [-1.2, 0.10], [-1.5, 0.05]], 0.04, 0.32, 0.7, 0.8),
        // The arms, and then their sleeves. Both are placed by where the hands are.
        Stroke([[0.03, -0.745], [0.15, -0.83], [0.27, -0.96], [0.455, -1.13]], 0.062, 0.26, 0.25, 0),
        Stroke([[0.02, -0.71], [0.17, -0.70], [0.30, -0.76], [0.45, -0.86]], 0.058, 0.3, 0.25, 0),
        Stroke([[0, 0], [-0.06, 0.14], [-0.155, 0.275], [-0.19, 0.40]], 0.07, 0.38, 0.7, 0.4),
        Stroke([[0, 0], [-0.06, 0.14], [-0.155, 0.275], [-0.19, 0.40]], 0.065, 0.42, 0.75, 0.5),
        // The head, and the hair
        Stroke(
            [[0.075, -0.875], [0.055, -0.925], [0.012, -0.935], [-0.022, -0.90], [-0.012, -0.85], [0.03, -0.835]], 0.062, 0.2, 0.05, 0),
        Stroke([[0.03, -0.955], [-0.10, -0.985], [-0.24, -0.92], [-0.38, -0.93], [-0.52, -1.02]], 0.05, 0.4, 0.6, 1),
        Stroke([[-0.01, -0.91], [-0.13, -0.90], [-0.27, -0.80], [-0.42, -0.79]], 0.04, 0.44, 0.6, 1),
        Stroke([[0, -0.80], [-0.20, -0.79], [-0.40, -0.67], [-0.64, -0.72], [-0.86, -0.62], [-1.06, -0.68]], 0.044, 0.48, 0.65, 1.2)
    ]

    static func clamp(_ x: Double, _ a: Double = 0, _ b: Double = 1) -> Double { min(max(x, a), b) }
    static func smooth(_ a: Double, _ b: Double, _ x: Double) -> Double { let x = clamp((x - a) / (b - a)); return x * x * (3 - 2 * x) }

    /// How far down the pulling hand has come. Slow to start, as the weight goes on, and then all at once.
    static func heave(_ f: Double) -> Double { let u = clamp((f - 0.12) / 0.46); return pow(u, 1.8) * (2.8 - 1.8 * u) }

    /// How far the body is thrown back. It goes just before the hand does, hangs there, and rocks up for the next pull.
    static func weight(_ x: Double) -> Double {
        if x < 0 { return -0.22 * sin(clamp((x + 0.5) / 0.5) * .pi) }  // a stretch up before the first
        if x >= pulls { return smooth(0, 0.8, x - pulls) * (0.30 + 0.05 * sin((x - pulls) * 1.5)) }
        let f = x - floor(x), over = f > 0.52 ? sin((f - 0.52) * 17) * exp(-(f - 0.52) * 9) * 0.13 : 0
        return (smooth(0.05, 0.52, f) + over) * (1 - smooth(0.66, 1, f))
    }

    /// How far up the flag is. It moves only while a hand is pulling, and slips back a little as the grip changes.
    static func raised(_ x: Double) -> Double {
        if x <= 0 { return 0 }
        if x >= pulls { return 1 }
        let k = floor(x), f = x - k
        return clamp((k + min(heave(f), 1) - (k < pulls - 1 ? 0.055 * sin(.pi * smooth(0.80, 1, f)) : 0)) / pulls)
    }

    /// Both hands, and which of them is pulling.
    static func hands(_ x: Double) -> (Point, Point, pulling: Int) {
        if x >= pulls {
            let k = smooth(0, 0.6, x - pulls)
            return ([rope, low + (-0.86 - low) * k], [rope, high + (-0.70 - high) * k], 0)
        }
        let x = max(x, 0), k = floor(x), f = x - k, pulling: Point = [rope, high + (low - high) * min(heave(f), 1)]
        // The other lets go low down, swings out and up, and takes hold again at the top.
        let u = smooth(0.10, 0.97, f), v = 1 - u
        let a: Point = [rope, low], b: Point = [0.20, low + 0.16], c: Point = [0.26, high + 0.02], d: Point = [rope, high]
        let free = a * (v * v * v) + b * (3 * v * v * u) + c * (3 * v * u * u) + d * (u * u * u)
        return k.truncatingRemainder(dividingBy: 2) == 1 ? (free, pulling, 1) : (pulling, free, 0)
    }

    private static func shoulder(_ q: Double) -> Point { [0.055 - 0.235 * q, -0.045 + 0.165 * q] }
    private static func hip(_ q: Double) -> Point { [0.02 - 0.145 * q, -0.02 + 0.105 * q] }
    private static func crown(_ q: Double) -> Point { shoulder(q) + [-0.005 - 0.035 * q, -0.012 + 0.04 * q] }
    /// Loose ends drift with the last whole pull, so that they billow and do not buckle.
    private static func drift(_ x: Double, _ k: Double) -> Double {
        let m = min(k * 0.85, 0.8)
        return weight(x - 0.06 - 0.22 * k) * (1 - m) + (weight(x - 0.25) + weight(x - 0.5) + weight(x - 0.75) + weight(x - 1)) / 4 * m
    }

    private static func arm(_ x: Double, _ i: Int) -> (shoulder: Point, elbow: Point, hand: Point) {
        let h = hands(x), H = i == 0 ? h.0 : h.1, S = shoulder(weight(x)) + (i == 0 ? [0.03, -0.745] : [0.02, -0.71])
        let a = 0.30, b = 0.31, to = H - S, d = max(simd_length(to), 1e-6), D = min(d, a + b - 0.004),
            along = (a * a - b * b + D * D) / (2 * D)
        let n = to / d, side = sqrt(max(a * a - along * along, 0)), down: Point = n.x >= 0 ? [-n.y, n.x] : [n.y, -n.x]
        return (S, S + n * along + down * side, H)
    }

    /// The points of every stroke for a figure `x` pulls into raising its flag, `t` seconds into the wind.
    static func posed(_ x: Double, _ t: Double) -> [[Point]] {
        strokes.indices.map { i in
            if i == 7 || i == 8 { return sleeveless(arm(x, i - 7)) }
            let points = strokes[i].points
            return points.indices.map { j -> Point in
                i == 9 || i == 10
                    ? sleeve(points[j], Double(j), i, x, t) : body(points[j], Double(j), Double(j) / Double(points.count - 1), i, x, t)
            }
        }
    }

    private static func sleeveless(_ a: (shoulder: Point, elbow: Point, hand: Point)) -> [Point] {
        let middle: Point = (a.shoulder + a.hand) / 2, bend: Point = a.elbow + (middle - a.elbow) * 0.12
        return [a.shoulder, a.shoulder + (a.elbow - a.shoulder) * 0.55, bend, a.elbow + (a.hand - a.elbow) * 0.5, a.hand]
    }

    /// Sleeves hang from the forearm, and each part of them follows a little after the one above.
    private static func sleeve(_ p: Point, _ j: Double, _ i: Int, _ x: Double, _ t: Double) -> Point {
        let a = arm(x - 0.10 * j, i - 9), sway = 0.05 * j * sin(t * 2.2 + j + Double(i))
        let from: Point = a.elbow + (a.hand - a.elbow) * 0.30, long: Double = i == 9 ? 1 : 0.92
        return Point(from.x + p.x + sway * 0.4, from.y + p.y * long + sway * 0.15)
    }

    private static func body(_ p: Point, _ j: Double, _ k: Double, _ i: Int, _ x: Double, _ t: Double) -> Point {
        let q = weight(x)
        var d: Point
        switch i {
        case 0...2:
            let y = -p.y, H = hip(q), S = shoulder(q)
            if y < 0.42 { d = H * pow(max(y, 0) / 0.42, 1.15) } else { d = H + (S - H) * clamp((y - 0.42) / 0.34) }
            if i > 0, y > 0.02, y < 0.42 { d.x += 0.085 * clamp(q) * sin(.pi * y / 0.42) }  // the knees give
        case 3...6:
            let h = hip(drift(x, k))
            d = Point(h.x * (1 + 0.9 * k), h.y * (1 + 0.2 * k))
        case 11:
            let turn = -0.24 + 0.42 * clamp(q, -0.3, 1.1), cs = cos(turn), sn = sin(turn), C = crown(q), X = p.x - 0.02, Y = p.y + 0.89
            d = Point(0.02 + X * cs - Y * sn + C.x, -0.89 + X * sn + Y * cs + C.y) - p
        default:
            let v = drift(x, k), whip = (weight(x - 0.05) - v) * k, C = crown(v)
            d = Point(C.x * (1 + 0.35 * k) + 0.02 * whip, C.y * (1 + 0.3 * k) - 0.06 * whip)
        }
        let sway = strokes[i].loose * pow(k, 1.4) * 0.075, I = Double(i)
        return Point(p.x + d.x + sway * sin(t * 2.3 - j * 0.9 + I) * 0.8, p.y + d.y + sway * sin(t * 2.9 - j * 1.1 + I * 1.7))
    }
}

// MARK: Two of them, raising a pair of flags

extension Figure {
    /// The ribbons that trail along the ground. Where there is no ground to see, they would only draw a line where it was.
    static let trails = [4, 6]
    /// There is not the time for a whole flag's worth of hauling, so it is the last two pulls of it, a little quicker than in the opening.
    /// The second is home well before its time is out.
    private static let from = pulls - 2, pace = 0.50, start = 0.22, up = start + 1.58 * pace, landed = up + 0.58
    /// The second of them is this far behind the first.
    private static let behind = 0.12
    /// When the flag of the first, or the `second`, has dried into the real one.
    static func dried(second: Bool) -> Double { landed + 0.48 + (second ? behind : 0) }

    /// What there is to see of one of them, `since` so many seconds: a figure so many pulls into its work and `unit` tall, with its feet at
    /// `foot`, at a pole `tall` units high. How much of the ink is `drawn` and `gone`, and how far the flag has been painted and has dried.
    struct Scene {
        let since, x, unit: Double
        let foot: Point
        let tall: Double
        let flag: CGRect
        let drawn, gone, paint, dry: Double
    }

    /// The same after `t` seconds: a pole as tall as its `cell`, and a small flag on its way up. At the top the wind takes the flag to where
    /// it belongs, and lets it settle there. The `second` is no copy of the first. It stands a little further along, a moment behind, and
    /// pulls with the other hand.
    static func scene(_ t: Double, in cell: CGRect, flag: CGRect, second: Bool) -> Scene {
        let t = second ? t - behind : t
        let unit = min(cell.height * 0.42, cell.width * 0.35), ground = cell.minY + cell.height * 0.985,
            pole = cell.minX + cell.width * (second ? 0.45 : 0.37)
        let k = min(0.62, cell.width * 0.56 / flag.width), top = cell.minY + cell.height * 0.04, x = from + (t - start) / pace
        // The flag goes as far as the hands do, where there is room.
        let climb = min(unit, ground - unit * 0.10 - top - flag.height * k)
        // It feels each pull, but there is weight to it, and it never quite stops between two.
        let risen = clamp((raised(x) - raised(from)) / (1 - raised(from))) * 0.35 + smooth(start, up + 0.10, t) * 0.65,
            away = smooth(up - 0.24, landed, t)
        func to(_ a: Double, _ b: Double) -> Double { a + (b - a) * away }
        return Scene(
            since: t, x: second ? x - 1 : x, unit: unit, foot: [pole - Self.pole * unit, ground], tall: (ground - cell.minY) / unit,
            flag: CGRect(
                x: to(pole, flag.minX), y: to(top + climb * (1 - risen), flag.minY), width: to(flag.width * k, flag.width),
                height: to(flag.height * k, flag.height)),
            drawn: smooth(0.10, 0.36, t), gone: smooth(up, landed, t), paint: smooth(0.10, 0.50, t),
            dry: smooth(landed - 0.40, landed + 0.48, t))
    }
}
