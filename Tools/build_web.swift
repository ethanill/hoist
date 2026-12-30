// Writes what the web version needs from the app's own code, so the two always agree:
// the order of the countries, the look-alikes, the stamps of the passport, the flags that count chances, and a small map of every flag's
// field for the generator.
// Also writes the app's answers to a set of searches and designs, for the web version's tests.
//
// build: see Tools/build_web.sh
// usage: build_web <extra.json> <answers.json>     (FlagData must sit beside the program)
import CoreGraphics
import CoreText
import Foundation

extension RGB {  // lives with the app's SwiftUI theme, which this tool does without
    func mixed(with o: RGB, _ t: Double) -> RGB { RGB(r + (o.r - r) * t, g + (o.g - g) * t, b + (o.b - b) * t) }
}

let atlas = Atlas.shared
let codes = atlas.countries.map(\.code)

/// The field as letters, one per cell of a 96 × 64 map, each standing for one of its colours. "." is no flag at all.
func field(_ code: String) -> [String: Any] {
    let d = atlas.drawing(code), only = Set(d.paths.indices).subtracting(d.art.emblem), w = 96, h = 64
    func render(_ recolor: ((Int, RGB) -> RGB?)?) -> [UInt8] {
        var px = [UInt8](repeating: 0, count: w * h * 4)
        px.withUnsafeMutableBytes { buf in
            let c = CGContext(
                data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            c.setShouldAntialias(false)
            c.translateBy(x: 0, y: CGFloat(h))
            c.scaleBy(x: CGFloat(w) / d.art.width, y: -CGFloat(h) / d.art.height)
            d.draw(in: c, only: only, recolor: recolor)
        }
        return px
    }
    var colours: [RGB] = []
    for i in only.sorted() {
        for c in [d.art.paths[i].f, d.art.paths[i].s].compactMap({ $0 }) where !colours.contains(c) { colours.append(c) }
    }
    precondition(colours.count < 26, code)
    // Drawn once with a number for each colour, and once as it is, for the few see-through shapes.
    let ids = render { _, c in RGB(Double(colours.firstIndex(of: c)! * 8) / 255, 0.6, 0.2) }, real = render(nil)
    var map = "", run = 0, last = ""
    for i in 0..<(w * h) {
        let p = i * 4, id = Int((Double(ids[p]) / 8).rounded())
        let k: String
        if ids[p + 3] < 128 {
            k = "."
        } else if ids[p] % 8 == 0, ids[p + 1] == 153, ids[p + 2] == 51, id < colours.count {
            k = String(UnicodeScalar(UInt8(97 + id)))
        } else {
            let seen = RGB(Double(real[p]) / 255, Double(real[p + 1]) / 255, Double(real[p + 2]) / 255)
            k = String(UnicodeScalar(UInt8(97 + colours.indices.min { colours[$0].distance(to: seen) < colours[$1].distance(to: seen) }!)))
        }
        if k == last { run += 1 } else { if run > 0 { map += last + (run > 1 ? String(run) : "") }; last = k; run = 1 }
    }
    map += last + (run > 1 ? String(run) : "")
    return ["colours": colours.map(\.hex), "map": map]
}

/// How wide words are in the type of the stamps, so that a browser without it can keep to the same space.
func wide(_ text: String, _ size: Double) -> Double {
    let font = CTFontCreateWithName("AvenirNextCondensed-DemiBold" as CFString, size, nil),
        full = text.replacingOccurrences(of: "{time}", with: "00:00").replacingOccurrences(of: "{date}", with: "28 MAY 2026")
    precondition(CTFontCopyPostScriptName(font) as String == "AvenirNextCondensed-DemiBold")
    let line = CTLineCreateWithAttributedString(
        NSAttributedString(string: full, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font]))
    return (CTLineGetTypographicBounds(line, nil, nil, nil) * 100).rounded() / 100
}

func mark(_ m: Stamp.Mark) -> [String: Any] {
    switch m {
    case .line(let d, let w, let out): out ? ["d": d, "w": w, "out": true] : ["d": d, "w": w]
    case .solid(let d, let out): out ? ["d": d, "out": true] : ["d": d]
    case .words(let t, let x, let y, let size, let out): ["t": t, "x": x, "y": y, "size": size, "out": out, "wide": wide(t, size)]
    case .bent(let t, let r, let size, let top, let out):
        ["t": t, "r": r, "size": size, "top": top, "out": out, "wide": wide(t, size) + Double(t.count) * size * 0.1]
    }
}

func write(_ o: Any, _ path: String) {
    try! JSONSerialization.data(withJSONObject: o, options: [.sortedKeys, .withoutEscapingSlashes]).write(to: URL(fileURLWithPath: path))
}

write(
    [
        "order": codes,
        "pairs": LookAlike.all.map { ["a": $0.a, "b": $0.b, "tell": $0.tell, "close": $0.close] },
        "twins": LookAlike.twins.map { $0.sorted() },
        "fields": Dictionary(uniqueKeysWithValues: codes.map { ($0, field($0)) }),
        "chances": ["left": ChanceFlag.left, "lost": ChanceFlag.lost].mapValues { $0.shapes.map { ["c": $0.colour.hex, "d": $0.d] } },
        "passport": [
            "pages": Stamp.pages, "width": Stamp.pageWidth, "low": Stamp.lowHeight, "tall": Stamp.tallHeight, "scale": Stamp.tallScale,
            "crest": Stamp.crest.map(mark)
        ] as [String: Any],
        "stamps": Stamp.all.map { s -> [String: Any] in
            func place(_ p: Stamp.Place) -> [Double] { [p.x, p.y, p.turn] }
            return [
                "id": s.id, "title": s.title, "task": s.task, "ink": s.ink.rawValue, "page": s.page, "w": s.width, "h": s.height,
                "fit": s.fit, "low": place(s.low), "tall": place(s.tall),
                "marks": s.marks.map(mark)
            ]
        }
    ] as [String: Any], CommandLine.arguments[1])

// Answers for the tests.

let asked = [
    "bird", "eagle", "green star", "red white blue", "red, white and blue", "cresent", "egle", "gren star", "columbia", "Turkey",
    "phillipines", "stan", "key",
    "cro", "wea", "3 stars", "three stars", "6-pointed star", "union jack", "nordic cross", "maroon", "light blue", "purple", "purple star",
    "gun", "gold star",
    "lion with a sword", "red flag with a star", "palm tr", "green s", "animal", "leaves", "volcanoes", "Côte d'Ivoire", "cote", "São Tomé",
    "washington",
    "saint", "guinea", "qwxz", "  ", "star and crescent", "white cross on red", "sun", "map", "dragon", "black", "orange", "b", "St",
    "traingle", "kross", "u", "weapon", "tree", "sky blue"
]
var rng = Seeded(2026)
let recipes =
    (0..<60).map { _ in Mixer.deal(nil, keeping: [], using: &rng) }
    + [
        Recipe(layout: "fr", colours: "ie", emblem: nil, turn: 0), Recipe(layout: "mw", colours: "hu", emblem: nil, turn: 3),
        Recipe(layout: "np", colours: "jm", emblem: "ke", turn: 9)
    ]
// One thing done at a time, on either side of each line, and then a mixture.
let some = { (n: Int) in Set(codes.prefix(n)) }
let feats: [Stamp.Done] =
    [
        .init(), .init(painted: ["fr"]), .init(painted: some(49)), .init(painted: some(50)),
        .init(painted: ["fr", "ke", "jp", "ca", "br"]), .init(painted: ["fr", "ke", "jp", "ca", "br", "nz"]),
        .init(known: 24), .init(known: 25), .init(designs: 1)
    ]
    + Difficulty.allCases.flatMap { d in
        [0, 1, 3, 4, 5, 8, 9].flatMap { m in
            [Stamp.Done(best: [d: Score(seconds: 50, mistakes: m)]), Stamp.Done(round: (d, Score(seconds: 60, mistakes: m)))]
        }
    }
    + [
        .init(best: [.easy: Score(seconds: 59.9, mistakes: 0)]),
        .init(
            painted: some(12), known: 3, designs: 2,
            best: [.easy: Score(seconds: 36, mistakes: 3), .hard: Score(seconds: 200, mistakes: 0)],
            round: (.medium, Score(seconds: 80, mistakes: 9)), spotting: .init(run: 4, pair: ["be", "de"], mistakes: 2))
    ]
var day = DateComponents(); day.year = 2026; day.month = 12; day.hour = 12
let maps = Region.all.map(\.id)
let roads: [Stamp.Done] = [
    .init(routes: ["levant"]), .init(routes: ["levant", "pacific"], cleanRoutes: ["pacific"]), .init(routes: Set(maps.dropLast())),
    .init(routes: Set(maps), cleanRoutes: Set(maps)), .init(gauntlet: true)
]
let games: [Stamp.Done] =
    [
        Score(seconds: 179.9, mistakes: 0), Score(seconds: 180, mistakes: 0), Score(seconds: 89, mistakes: 9),
        Score(seconds: 100, mistakes: 8)
    ].flatMap {
        [.init(pairs: $0), .init(finished: $0), .init(pairs: $0, cleanPairs: true)]
    }
    + [
        (9, ["be", "de"], 0), (10, ["be", "de"], 0), (1, ["ro", "td"], 9), (0, ["ro", "td"], 9), (0, ["be", "de"], 10),
        (1, ["ro", "co"], 3),
        (0, ["ro", "td"], 10)
    ].map { .init(spotting: .init(run: $0.0, pair: $0.1, mistakes: $0.2)) }
write(
    [
        "searches": asked.map { q -> [String: Any] in
            let r = FlagSearch.shared.find(q)
            return [
                "text": q, "named": r.named.map(\.code), "showing": r.showing.map { [$0.country.code, $0.why] as [Any] },
                "insteadOf": r.insteadOf ?? NSNull()
            ]
        },
        "designs": recipes.map { r -> [String: Any] in
            [
                "layout": r.layout, "colours": r.colours, "emblem": r.emblem ?? NSNull(), "turn": Int(r.turn),
                "dye": Mixer.dye(r).map(\.to.hex), "name": Mixer.name(r),
                "real": Mixer.realFlag(r) ?? NSNull(), "meanings": Mixer.meanings(r).map { [$0.source, $0.title] }
            ]
        },
        "sheets": ["ke", "za", "et", "us", "np", "br", "ch", "mz", "gb", "sc"].map { code -> [String: Any] in
            let s = PaintSheet(atlas.drawing(code)), size = s.drawing.art.size
            let hits = (0..<96).map { i in
                s.region(at: CGPoint(x: (Double(i % 12) + 0.5) / 12 * size.width, y: (Double(i / 12) + 0.5) / 8 * size.height)) ?? -1
            }
            return [
                "code": code, "palette": s.palette(seed: 7).map(\.hex), "hits": hits,
                "own": s.regions.indices.map { s.region(at: s.anchor($0)) ?? -1 }
            ]
        },
        "levels": Difficulty.allCases.map {
            [
                "name": $0.name, "count": $0.count, "limit": $0.limit, "note": $0.note, "pool": $0.pool,
                "groups": $0.groups(of: atlas.countries)
            ] as [String: Any]
        },
        "stamps": (feats + roads + games).map { d -> [String: Any] in
            func score(_ s: Score) -> [String: Any] { ["seconds": s.seconds, "mistakes": s.mistakes] }
            return [
                "painted": d.painted.sorted(), "known": d.known, "designs": d.designs, "routes": d.routes.sorted(),
                "cleanRoutes": d.cleanRoutes.sorted(), "gauntlet": d.gauntlet, "cleanPairs": d.cleanPairs,
                "pairs": d.pairs.map(score) ?? NSNull(), "finished": d.finished.map(score) ?? NSNull(),
                "spotting": d.spotting.map { ["run": $0.run, "pair": $0.pair.sorted(), "mistakes": $0.mistakes] as [String: Any] }
                    ?? NSNull(),
                "best": Dictionary(uniqueKeysWithValues: d.best.map { ($0.key.stamp, score($0.value)) }),
                "round": d.round.map { ["level": $0.level.stamp, "score": score($0.score)] as [String: Any] } ?? NSNull(),
                "due": Stamp.due(d), "soFar": Stamp.all.map { Stamp.soFar($0.id, d) ?? NSNull() as Any }
            ]
        },
        "gauntlet": [
            "chances": Gauntlet.chances, "times": Gauntlet.Leg.allCases.map(\.time), "flags": Gauntlet.flags, "maps": Gauntlet.maps,
            "pairs": PairRound.few,
            "locked": [false, true].map { hard in (0...Region.all.count).map { Gauntlet.locked(hard: hard, maps: $0) ?? NSNull() as Any } }
        ] as [String: Any],
        "pairs": [
            "count": LookAlike.all.count, "limit": PairRound.limit, "glimpse": PairRound.glimpse,
            "rest": ["right": PairRound.rest.right, "wrong": PairRound.rest.wrong]
        ] as [String: Any],
        "aToZ": FlaggleRound.aToZ(atlas.countries),
        "figure": [(-0.3, 0.0), (0.34, 0.5), (1.5, 1.2), (2.72, 3.1), (4.05, 4.4), (4.95, 5.0), (5.2, 6.3), (9, 8.8)].map {
            x, t -> [String: Any] in
            ["x": x, "t": t, "raised": Figure.raised(x), "points": Figure.posed(x, t).map { $0.map { [$0.x, $0.y] } }]
        },
        "raising": [0.1, 0.3, 0.72, 1.1, 1.3, 1.6, 1.9].flatMap { t in
            [false, true].map { second -> [String: Any] in
                let s = Figure.scene(
                    t, in: CGRect(x: 20, y: 6, width: 335, height: 288), flag: CGRect(x: 24, y: 50, width: 320, height: 190), second: second
                )
                return [
                    "t": t, "second": second, "since": s.since, "x": s.x, "unit": s.unit, "foot": [s.foot.x, s.foot.y], "tall": s.tall,
                    "flag": [s.flag.minX, s.flag.minY, s.flag.width, s.flag.height],
                    "drawn": s.drawn, "gone": s.gone, "paint": s.paint, "dry": s.dry
                ]
            }
        },
        "raisingEnds": [Figure.dried(second: false), Figure.dried(second: true)], "trails": Figure.trails,
        // Every map at a few sizes, with some of the flags planted: where things go, and what is pointed at from points all over it.
        "charts": Region.all.enumerated().map { i, g -> [String: Any] in
            let map = Atlas.load("maps/\(g.id)", RegionMap.self), W = [320.0, 390, 860][i % 3], H = [300.0, 560, 680][i % 3],
                size = CGSize(width: W, height: H), fit = Chart.Fit(map.w, map.h, in: size)
            let codes = Array(g.codes.prefix(10)), spots = Chart.placed(map, codes, fit), done = Set(codes.prefix(i % 4)),
                lands = map.lands.mapValues { Chart.outlines($0.d) }
            func wide(_ t: String) -> Double { Double(t.count) * 7 * fit.u }
            let cup = Chart.holster(spots, fit.u), names = codes.map { Chart.lines(atlas[$0].spokenName, most: 88 * fit.u, wide: wide) }
            let pins = zip(spots, names).map { s, n in
                Chart.Pin(
                    x: s.x, y: s.y, fw: 20 * fit.u * min(atlas[s.code].aspect, 1.55), fh: 20 * fit.u, w: n.map(wide).max()!,
                    h: Double(n.count) * 15 * fit.u)
            }
            return [
                "id": g.id, "W": W, "H": H, "codes": codes, "done": done.sorted(), "fit": [fit.k, fit.x, fit.y, fit.u],
                "reach": spots.map(\.r), "cup": cup, "names": names,
                "aims": (0..<240).map { n in
                    Chart.aimed(
                        spots, lands, done, fit, at: CGPoint(x: (Double(n % 16) + 0.5) / 16 * W, y: (Double(n / 16) + 0.5) / 15 * H)) ?? ""
                },
                "ways": Chart.arranged(pins, in: size, u: fit.u, cup: cup).map {
                    [$0.name.minX, $0.name.minY, $0.flag.minX, $0.flag.minY, $0.pole.height]
                }
            ]
        },
        "days": (1...28).map { d -> String in
            day.day = d; return atlas.today(Calendar.current.date(from: day)!).code
        },
        "colours": Dictionary(uniqueKeysWithValues: Set(atlas.kit.values.flatMap(\.palette)).map { ($0.hex, $0.name) })
    ] as [String: Any], CommandLine.arguments[2])
