// Writes what the web version needs from the app's own code, so the two always agree:
// the order of the countries, the look-alikes, and a small map of every flag's field for the generator.
// Also writes the app's answers to a set of searches and designs, for the web version's tests.
//
// build: see Tools/build_web.sh
// usage: build_web <extra.json> <answers.json>     (FlagData must sit beside the program)
import CoreGraphics
import Foundation

extension RGB { // lives with the app's SwiftUI theme, which this tool does without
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
            let c = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                              space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            c.setShouldAntialias(false)
            c.translateBy(x: 0, y: CGFloat(h))
            c.scaleBy(x: CGFloat(w) / d.art.width, y: -CGFloat(h) / d.art.height)
            d.draw(in: c, only: only, recolor: recolor)
        }
        return px
    }
    var colours: [RGB] = []
    for i in only.sorted() { for c in [d.art.paths[i].f, d.art.paths[i].s].compactMap({ $0 }) where !colours.contains(c) { colours.append(c) } }
    precondition(colours.count < 26, code)
    // Drawn once with a number for each colour, and once as it is, for the few see-through shapes.
    let ids = render { _, c in RGB(Double(colours.firstIndex(of: c)! * 8) / 255, 0.6, 0.2) }, real = render(nil)
    var map = "", run = 0, last = ""
    for i in 0..<(w * h) {
        let p = i * 4, id = Int((Double(ids[p]) / 8).rounded())
        let k: String
        if ids[p + 3] < 128 { k = "." }
        else if ids[p] % 8 == 0, ids[p + 1] == 153, ids[p + 2] == 51, id < colours.count { k = String(UnicodeScalar(UInt8(97 + id))) }
        else {
            let seen = RGB(Double(real[p]) / 255, Double(real[p + 1]) / 255, Double(real[p + 2]) / 255)
            k = String(UnicodeScalar(UInt8(97 + colours.indices.min { colours[$0].distance(to: seen) < colours[$1].distance(to: seen) }!)))
        }
        if k == last { run += 1 } else { if run > 0 { map += last + (run > 1 ? String(run) : "") }; last = k; run = 1 }
    }
    map += last + (run > 1 ? String(run) : "")
    return ["colours": colours.map(\.hex), "map": map]
}

func write(_ o: Any, _ path: String) {
    try! JSONSerialization.data(withJSONObject: o, options: [.sortedKeys, .withoutEscapingSlashes]).write(to: URL(fileURLWithPath: path))
}

write([
    "order": codes,
    "pairs": LookAlike.all.map { ["a": $0.a, "b": $0.b, "tell": $0.tell] },
    "twins": LookAlike.twins.map { $0.sorted() },
    "fields": Dictionary(uniqueKeysWithValues: codes.map { ($0, field($0)) }),
] as [String: Any], CommandLine.arguments[1])

// Answers for the tests.

let asked = ["bird", "eagle", "green star", "red white blue", "red, white and blue", "cresent", "egle", "gren star", "columbia", "Turkey", "phillipines", "stan", "key",
             "cro", "wea", "3 stars", "three stars", "6-pointed star", "union jack", "nordic cross", "maroon", "light blue", "purple", "purple star", "gun", "gold star",
             "lion with a sword", "red flag with a star", "palm tr", "green s", "animal", "leaves", "volcanoes", "Côte d'Ivoire", "cote", "São Tomé", "washington",
             "saint", "guinea", "qwxz", "  ", "star and crescent", "white cross on red", "sun", "map", "dragon", "black", "orange", "b", "St", "traingle", "kross", "u", "weapon", "tree", "sky blue"]
var rng = Seeded(2026)
let recipes = (0..<60).map { _ in Mixer.deal(nil, keeping: [], using: &rng) }
    + [Recipe(layout: "fr", colours: "ie", emblem: nil, turn: 0), Recipe(layout: "mw", colours: "hu", emblem: nil, turn: 3), Recipe(layout: "np", colours: "jm", emblem: "ke", turn: 9)]
var day = DateComponents(); day.year = 2026; day.month = 12; day.hour = 12
write([
    "searches": asked.map { q -> [String: Any] in
        let r = FlagSearch.shared.find(q)
        return ["text": q, "named": r.named.map(\.code), "showing": r.showing.map { [$0.country.code, $0.why] as [Any] }, "insteadOf": r.insteadOf ?? NSNull()]
    },
    "designs": recipes.map { r -> [String: Any] in
        ["layout": r.layout, "colours": r.colours, "emblem": r.emblem ?? NSNull(), "turn": Int(r.turn), "dye": Mixer.dye(r).map(\.to.hex), "name": Mixer.name(r),
         "real": Mixer.realFlag(r) ?? NSNull(), "meanings": Mixer.meanings(r).map { [$0.source, $0.title] }]
    },
    "sheets": ["ke", "za", "et", "us", "np", "br", "ch", "mz", "gb", "sc"].map { code -> [String: Any] in
        let s = PaintSheet(atlas.drawing(code)), size = s.drawing.art.size
        let hits = (0..<96).map { i in s.region(at: CGPoint(x: (Double(i % 12) + 0.5) / 12 * size.width, y: (Double(i / 12) + 0.5) / 8 * size.height)) ?? -1 }
        return ["code": code, "palette": s.palette(seed: 7).map(\.hex), "hits": hits, "own": s.regions.indices.map { s.region(at: s.anchor($0)) ?? -1 }]
    },
    "levels": Difficulty.allCases.map { ["name": $0.name, "count": $0.count, "limit": $0.limit, "note": $0.note, "groups": $0.groups(of: atlas.countries)] as [String: Any] },
    "aToZ": FlaggleRound.aToZ(atlas.countries),
    "days": (1...28).map { d -> String in day.day = d; return atlas.today(Calendar.current.date(from: day)!).code },
    "colours": Dictionary(uniqueKeysWithValues: Set(atlas.kit.values.flatMap(\.palette)).map { ($0.hex, $0.name) }),
] as [String: Any], CommandLine.arguments[2])
