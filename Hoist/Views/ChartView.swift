import SwiftUI

/// Everything about a map that takes some working out, kept until the space for it changes.
struct LaidChart {
    let map: RegionMap, codes: [String], size: CGSize, fit: Chart.Fit, spots: [Chart.Spot], ways: [Chart.Way], names: [[String]],
        type: CGFloat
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
                x: s.x, y: s.y, r: s.r, fw: high * aspect, fh: high, w: n.map(wide).max()! + 2, h: Double(n.count) * type * u * 1.1)
        }
        (self.map, self.codes, self.size, self.fit, self.spots, self.names, self.type) = (map, codes, size, fit, spots, names, type * u)
        ways = Chart.arranged(pins, in: size, u: u)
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
                for s in laid.spots where s.r > 0 && !done.contains(s.code) {
                    let ring = Path(ellipseIn: CGRect(x: s.x - s.r, y: s.y - s.r, width: 2 * s.r, height: 2 * s.r)), on = s.code == over
                    c.fill(ring, with: .color(on ? Theme.aim : Theme.paper.opacity(0.55)))
                    c.stroke(ring, with: .color(Theme.ink), style: StrokeStyle(lineWidth: on ? 2 : 1.3, dash: on ? [] : [3, 3]))
                }
            }
            ForEach(Array(laid.codes.enumerated()), id: \.element) { i, code in
                if done.contains(code) {
                    let s = laid.spots[i]
                    Planted(
                        code: code, way: laid.ways[i], name: laid.names[i], type: laid.type, u: laid.fit.u, foot: CGPoint(x: s.x, y: s.y),
                        mixed: mixed.contains(code)
                    )
                    .frame(width: laid.size.width, height: laid.size.height, alignment: .topLeading)
                    .transition(
                        still ? .opacity : .scale(scale: 2.5, anchor: UnitPoint(x: s.x / laid.size.width, y: s.y / laid.size.height)))
                }
            }
        }
        .frame(width: laid.size.width, height: laid.size.height)
        .clipped()
        .accessibilityHidden(true)
    }
}

/// A flag on its pole, with the name of its country.
private struct Planted: View {
    let code: String, way: Chart.Way, name: [String], type: CGFloat, u: CGFloat, foot: CGPoint, mixed: Bool

    @State private var named = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            Ellipse().fill(Theme.ink.opacity(0.4)).frame(width: 8 * u, height: 4 * u).position(x: foot.x, y: foot.y)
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
