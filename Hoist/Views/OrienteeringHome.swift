import SwiftUI

/// The maps to choose from, each with a small picture of itself.
struct OrienteeringHome: View {
    /// Goes to the Flags tab.
    let browse: () -> Void

    @Environment(Progress.self) private var progress
    @Environment(\.horizontalSizeClass) private var width
    @State private var playing: Region? = UserDefaults.standard.string(forKey: "route").flatMap { id in Region.all.first { $0.id == id } }
    @State private var last: Region?
    @State private var header = Cloth.any()
    @ScaledMetric(relativeTo: .headline) private var narrowest: CGFloat = 150

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                PaintedFlag(cloth: header)
                    .frame(height: width == .regular ? 170 : 124)
                    .padding(.horizontal, -20)
                    .padding(.top, -26)
                    .padding(.bottom, -30)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 8) {
                    Text("Orienteering")
                        .font(.bodoni(58, relativeTo: .largeTitle))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .accessibilityAddTraits(.isHeader)
                    Text(
                        "Ten flags, one map and a ticking clock. Drop each flag into the holster of its own country. Get one wrong and it costs you ten seconds and a chance."
                    )
                    .font(.body)
                    .frame(maxWidth: 620, alignment: .leading)
                }
                Button("Surprise me") { play(Region.all.filter { $0 != last }.randomElement()!) }
                    .buttonStyle(FilledButton())
                    .frame(maxWidth: 420)
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: narrowest), spacing: 14, alignment: .top)], alignment: .leading, spacing: 20
                ) {
                    ForEach(Region.all) { r in
                        Button {
                            play(r)
                        } label: {
                            tile(r)
                        }.buttonStyle(.plain)
                    }
                }
                .padding(.top, 4)
            }
            .foregroundStyle(Theme.ink)
            .padding(20)
            .frame(maxWidth: 1000)
            .frame(maxWidth: .infinity)
        }
        .paperPage()
        .navigationTitle("")  // the page says it, larger
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(item: $playing) { r in
            OrienteeringGame(region: r) {
                playing = nil
                browse()
            }
        }
    }

    private func play(_ r: Region) {
        last = r
        Passage.turn { playing = r }
    }

    private func tile(_ r: Region) -> some View {
        let best = progress.best(r).map { "Best \($0.total.clock)" }, flawless = progress.flawless(r)
        return VStack(alignment: .leading, spacing: 0) {
            LittleMap(region: r, finished: best != nil)
                .overlay { if best != nil, let s = Stamp.find(r.id) { GeometryReader { seal(s, flawless: flawless, in: $0.size) } } }
                .clipShape(.rect(cornerRadius: 12))
            Text(r.name).font(.bodoni(21, relativeTo: .headline)).padding(.top, 7)
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            [r.name, best.map { "Finished. \($0)" }, flawless ? "Flawless run" : nil].compactMap { $0 }.joined(separator: ". ")
        )
        .accessibilityAddTraits(.isButton)
    }

    /// A map that has been finished has its stamp from the passport on it, turned the same way. The stamp says the best time.
    @ViewBuilder private func seal(_ s: Stamp, flawless: Bool, in room: CGSize) -> some View {
        StampPicture(stamp: s)
            .frame(width: room.width * s.width * (flawless ? 0.0048 : 0.0055))
            .rotationEffect(.degrees(s.tall.turn))
            .position(x: room.width / 2, y: room.height * (flawless ? 0.43 : 0.5))
        if flawless {
            // The ribbon has the room of a whole patch round it.
            let size = room.width * 0.76
            Image(uiImage: Patch.ribbon).resizable().frame(width: size, height: size)
                .position(x: room.width / 2, y: room.height - size * 0.4)
        }
    }
}

/// A small picture of a map, from FlagData/maps/tiles.json.
private struct LittleMap: View {
    let region: Region
    /// A finished map is as pale as a country that has been planted, so that its stamp stands out.
    let finished: Bool

    private struct Tiles: Decodable {
        struct Tile: Decodable { let land: [String], rest: String, dots: [[Double]] }
        let w, h: Double, maps: [String: Tile]
    }
    private static let tiles = Atlas.load("maps/tiles", Tiles.self)
    /// Read from their letters once, and kept.
    private static let shapes = tiles.maps.mapValues { t in
        (land: t.land.map { Path(CGPath.flag($0)) }, rest: Path(CGPath.flag(t.rest)), dots: t.dots)
    }

    var body: some View {
        Canvas { c, size in
            guard let t = Self.shapes[region.id] else { return }
            let home = finished ? Theme.won : Theme.home, k = size.width / Self.tiles.w, small = CGAffineTransform(scaleX: k, y: k),
                even = FillStyle(eoFill: true)
            func draw(_ p: Path, _ colour: Color) {
                let p = p.applying(small)
                c.stroke(p, with: .color(Theme.sea), lineWidth: 1.6)
                c.fill(p, with: .color(colour), style: even)
            }
            draw(t.rest, Theme.land)
            for l in t.land { draw(l, home) }
            for d in t.dots { c.fill(Path(ellipseIn: CGRect(x: d[0] * k - 2, y: d[1] * k - 2, width: 4, height: 4)), with: .color(home)) }
        }
        .background(Theme.sea)
        .aspectRatio(Self.tiles.w / Self.tiles.h, contentMode: .fit)
    }
}
