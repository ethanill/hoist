import SwiftUI

/// Everything about a map that takes some working out, kept until the space for it changes.
struct LaidChart {
    let map: RegionMap, codes: [String], size: CGSize, fit: Chart.Fit, spots: [Chart.Spot], ways: [Chart.Way], names: [[String]],
        type: CGFloat
    /// Half the width of a holster.
    let cup: Double
    /// The outlines of the countries in play, for pointing at.
    let outlines: [String: [Chart.Outline]]
    fileprivate let lands: [String: Path], rest: Path

    /// `type` is the size of the names before the map makes them larger or smaller.
    init(_ map: RegionMap, _ codes: [String], in size: CGSize, type: CGFloat, outlines: [String: [Chart.Outline]]? = nil) {
        let fit = Chart.Fit(map.w, map.h, in: size), u = fit.u, font = UIFont.bodoni(type * u)
        func wide(_ t: String) -> Double { (t as NSString).size(withAttributes: [.font: font]).width }
        let spots = Chart.placed(map, codes, fit), names = codes.map { Chart.lines(Atlas.shared[$0].spokenName, most: 88 * u, wide: wide) }
        let pins = zip(spots, names).map { s, n -> Chart.Pin in
            let aspect = Atlas.shared[s.code].aspect, high = min(20 * u, 31 * u / aspect)
            return Chart.Pin(
                x: s.x, y: s.y, fw: high * aspect, fh: high, w: n.map(wide).max()! + 2, h: Double(n.count) * type * u * 1.1)
        }
        (self.map, self.codes, self.size, self.fit, self.spots, self.names, self.type) = (map, codes, size, fit, spots, names, type * u)
        cup = Chart.holster(spots, u)
        ways = Chart.arranged(pins, in: size, u: u, cup: cup)
        self.outlines = outlines ?? Dictionary(uniqueKeysWithValues: codes.map { ($0, Chart.outlines(map.lands[$0]!.d)) })
        func path(_ d: String) -> Path { Path(CGPath.flag(d)).applying(fit.transform) }
        lands = Dictionary(uniqueKeysWithValues: codes.map { ($0, path(map.lands[$0]!.d)) })
        var others = Path()
        for d in map.rest + map.lands.filter({ !codes.contains($0.key) }).values.map(\.d) { others.addPath(path(d)) }
        rest = others
    }

    func aim(at p: CGPoint, done: Set<String>) -> String? {
        CGRect(origin: .zero, size: size).contains(p) ? Chart.aimed(spots, outlines, done, fit, at: p) : nil
    }
    /// Where the holster of a country is, if a flag at this point is close enough to click into it.
    func click(_ code: String, from p: CGPoint) -> CGPoint? {
        guard let s = spots.first(where: { $0.code == code }), hypot(s.x - p.x, s.y - p.y) < 40 * fit.u else { return nil }
        return CGPoint(x: s.x, y: s.y)
    }
}

/// The sea, faintly brushed, and the land that is only there for company. Neither changes during a round.
private struct Backdrop: View {
    let laid: LaidChart

    private static let strokes = UIImage.bundled("maps/sea")

    var body: some View {
        ZStack {
            Theme.sea
            Image(uiImage: Self.strokes).renderingMode(.template).resizable(resizingMode: .tile).foregroundStyle(Theme.tide).opacity(0.3)
            Canvas { c, _ in
                c.fill(laid.rest, with: .color(Theme.land), style: FillStyle(eoFill: true))
                c.stroke(laid.rest, with: .color(Theme.shore), style: StrokeStyle(lineWidth: 0.8, lineJoin: .round))
            }
        }
        .drawingGroup()
    }
}

/// A map with the flags that have been planted.
struct ChartView: View {
    let laid: LaidChart
    let done: Set<String>
    /// The country being pointed at.
    var over: String?
    /// Those to put a cross by, when the round is over.
    var mixed: Set<String> = []
    /// The last flag was let go in its holster, so it only has to settle there.
    var slotted = false
    /// Whether the empty holsters are calling for the flag in hand.
    var calling = false

    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        ZStack(alignment: .topLeading) {
            Backdrop(laid: laid)
            Canvas { c, size in
                var all = Path()
                for code in laid.codes {
                    let land = laid.lands[code]!
                    all.addPath(land)
                    // The outline goes under, or it would cover the smallest islands.
                    c.stroke(land, with: .color(Theme.paper), style: StrokeStyle(lineWidth: 2, lineJoin: .round))
                    c.fill(
                        land, with: .color(code == over ? Theme.aim : done.contains(code) ? Theme.won : Theme.home),
                        style: FillStyle(eoFill: true))
                }
                // A country that goes on past the edge of the map ends in a dashed line, and fades out beyond it.
                var ends = c
                ends.clip(to: all, style: FillStyle(eoFill: true))
                let room = CGRect(origin: .zero, size: size), inner = room.insetBy(dx: 11, dy: 11)
                ends.fill(
                    Path {
                        $0.addRect(room); $0.addRect(inner)
                    }, with: .color(Theme.sea.opacity(0.8)), style: FillStyle(eoFill: true))
                ends.stroke(Path(inner), with: .color(Theme.ink), style: StrokeStyle(lineWidth: 1.4, dash: [5, 4]))
            }
            // Those further south are nearer, so they go in front.
            ForEach(laid.spots.sorted { $0.y < $1.y }, id: \.code) { s in
                Holster(cup: laid.cup, over: s.code == over, calling: calling && !still).position(x: s.x, y: s.y)
            }
            ForEach(laid.spots.indices.sorted { laid.spots[$0].y < laid.spots[$1].y }.map { ($0, laid.codes[$0]) }, id: \.1) { i, code in
                if done.contains(code) {
                    let s = laid.spots[i]
                    Planted(
                        code: code, way: laid.ways[i], name: laid.names[i], type: laid.type, u: laid.fit.u, foot: CGPoint(x: s.x, y: s.y),
                        mixed: mixed.contains(code)
                    )
                    .frame(width: laid.size.width, height: laid.size.height, alignment: .topLeading)
                    .transition(
                        still
                            ? .opacity
                            : .scale(scale: slotted ? 1.3 : 2.5, anchor: UnitPoint(x: s.x / laid.size.width, y: s.y / laid.size.height)))
                }
            }
        }
        .frame(width: laid.size.width, height: laid.size.height)
        .clipped()
        .accessibilityHidden(true)
    }
}

/// What a flag is planted in. Every country has the same one, whatever its size.
private struct Holster: View {
    let cup: CGFloat, over: Bool, calling: Bool

    @State private var called = false

    var body: some View {
        // Drawn 10 to each side of the foot of the pole, with room for the edge.
        Canvas { c, size in
            c.translateBy(x: size.width / 2, y: size.height / 2)
            c.scaleBy(x: cup / 10, y: cup / 10)
            func ring(_ x: Double, _ y: Double) -> Path { Path(ellipseIn: CGRect(x: -x, y: -y, width: 2 * x, height: 2 * y)) }
            let side = Path {
                $0.addRect(CGRect(x: -10, y: 0, width: 20, height: 8.5))
                $0.addPath(ring(10, 4.6).offsetBy(dx: 0, dy: 8.5))
            }
            let dark = Color(RGB(hex: "#1d2935"))
            c.stroke(side, with: .color(Theme.paper), lineWidth: 2.6)
            c.stroke(ring(10, 4.6), with: .color(Theme.paper), lineWidth: 2.6)
            c.fill(side, with: .color(dark))
            c.fill(ring(10, 4.6), with: .color(Color(RGB(hex: "#e6ecf2"))))
            c.stroke(ring(10, 4.6), with: .color(dark), lineWidth: 1.1)
            c.fill(ring(7.6, 3), with: .color(Color(RGB(hex: "#0d1117"))))
        }
        .frame(width: cup * 3.4, height: cup * 3.4)
        .scaleEffect(over ? 1.35 : 1)
        .animation(.spring(duration: 0.2, bounce: 0.35), value: over)
        .background {
            Ellipse().stroke(Theme.ink, lineWidth: 1.4).frame(width: cup * 2, height: cup * 0.92)
                .scaleEffect(called ? 2.6 : 1).opacity(calling && !called ? 0.7 : 0)
        }
        .onChange(of: calling) {
            called = false
            if calling { withAnimation(.easeOut(duration: 0.9).repeatCount(2, autoreverses: false)) { called = true } }
        }
    }
}

/// A flag on its pole, with the name of its country.
private struct Planted: View {
    let code: String, way: Chart.Way, name: [String], type: CGFloat, u: CGFloat, foot: CGPoint, mixed: Bool

    @State private var named = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            Capsule().fill(Theme.ink).frame(width: way.pole.width, height: way.pole.height).position(x: way.pole.midX, y: way.pole.midY)
            FlagThumb(code: code)
                .frame(width: way.flag.width, height: way.flag.height)
                .shadow(color: .black.opacity(0.22), radius: 2, y: 2)
                .position(x: way.flag.midX, y: way.flag.midY)
            if mixed {
                MarkBadge(mark: .mixed, size: 12).padding(1.5).background(Theme.paper, in: .circle)
                    .position(x: way.pole.midX, y: way.pole.minY)
            }
            VStack(spacing: 0) { ForEach(name, id: \.self) { Text($0).frame(height: way.name.height / CGFloat(name.count)) } }
                .font(.bodoni(fixed: type))
                .foregroundStyle(Theme.ink)
                .fixedSize()
                .shadow(color: Theme.sea, radius: 1)
                .shadow(color: Theme.sea, radius: 1.5)
                .shadow(color: Theme.sea, radius: 2.5)
                .shadow(color: Theme.sea, radius: 3)
                .position(x: way.name.midX, y: way.name.midY)
                .opacity(named ? 1 : 0)
                .animation(.easeOut(duration: 0.3).delay(0.18), value: named)
        }
        .allowsHitTesting(false)
        .onAppear { named = true }
    }
}
