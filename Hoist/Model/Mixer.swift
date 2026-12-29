import CoreGraphics
import Foundation

/// A made-up flag, stored only as what it borrows and from whom.
struct Recipe: Codable, Hashable, Identifiable {
    /// Whose arrangement of stripes, crosses or triangles.
    var layout: String
    /// Whose colours.
    var colours: String
    /// Whose emblem, if any.
    var emblem: String?
    /// Which way round the colours are dealt.
    var turn: UInt64

    var id: Self { self }
}

/// Builds new flags out of the parts of real ones.
enum Mixer {
    enum Slot: CaseIterable { case layout, colours, emblem }

    private static let atlas = Atlas.shared
    /// Layouts grouped so that forty plain tricolours count as one choice, not forty.
    private static let layouts: [[String]] = Dictionary(grouping: atlas.kit.keys.sorted()) { atlas.kit[$0]!.layout }
        .sorted { $0.key < $1.key }.map(\.value)
    static let emblems: [String] = atlas.kit.filter { $0.value.motif > 0 }.map(\.key).sorted()

    static func shuffled<R: RandomNumberGenerator>(_ old: Recipe?, keeping locked: Set<Slot> = [], using rng: inout R) -> Recipe {
        var r = deal(old, keeping: locked, using: &rng)
        // Stripes from France in the colours of Ireland are just Ireland. Deal again.
        for _ in 0..<30 where r == old || realFlag(r) != nil { r = deal(old, keeping: locked, using: &rng) }
        return r
    }

    /// The country whose real flag this design turns out to be, if any.
    static func realFlag(_ r: Recipe) -> String? {
        // With no emblem, any country can turn up from any layout: Malawi's stripes without the sun
        // are also Hungary's. A flag that has only lost its emblem is not a new flag either.
        let rivals = r.emblem.map { [$0] } ?? atlas.countries.map(\.code)
        let mine = Swatch(size: size(r), draw: field(r))
        return rivals.first { code in
            realField(code).looksLike(mine)
        }
    }

    private static let lock = NSLock()
    private static var realFields: [String: Swatch] = [:]

    private static func realField(_ code: String) -> Swatch {
        if let hit = lock.withLock({ realFields[code] }) { return hit }
        let d = atlas.drawing(code), f = Set(d.paths.indices).subtracting(d.art.emblem)
        let s = Swatch(size: d.art.size) { d.draw(in: $0, only: f) }
        lock.withLock { realFields[code] = s }
        return s
    }

    /// Reads every flag once, off the main thread, so that no shuffle has to wait for it.
    static func warmUp() async {
        await Task.detached(priority: .utility) { for c in atlas.countries { _ = realField(c.code) } }.value
    }

    /// One deal of the cards, with no check on what comes out.
    static func deal<R: RandomNumberGenerator>(_ old: Recipe?, keeping locked: Set<Slot>, using rng: inout R) -> Recipe {
        var r = old ?? Recipe(layout: "no", colours: "jm", emblem: nil, turn: 0)
        if !locked.contains(.layout) { r.layout = layouts.randomElement(using: &rng)!.randomElement(using: &rng)! }
        if !locked.contains(.colours) {
            let need = atlas.kit[r.layout]!.field.count
            let enough = atlas.kit.filter { $0.value.palette.count >= min(max(need, 2), 5) }.map(\.key).sorted()
            r.colours = enough.randomElement(using: &rng)!
        }
        if !locked.contains(.emblem) {
            let plain = atlas.kit[r.layout]!.field.count < 2
            r.emblem = !plain && Int.random(in: 0..<6, using: &rng) == 0 ? nil : emblems.randomElement(using: &rng)!
        }
        r.turn = UInt64.random(in: 0...9999, using: &rng)
        return r
    }

    /// Field colours of the layout mapped to the borrowed palette.
    static func dye(_ r: Recipe) -> [(from: RGB, to: RGB)] {
        let field = atlas.kit[r.layout]!.field, palette = atlas.kit[r.colours]!.palette
        var rng = Seeded(r.turn)
        let dealt = palette.shuffled(using: &rng)
        return field.enumerated().map { ($1, dealt[$0 % dealt.count]) }
    }

    static func size(_ r: Recipe) -> CGSize { atlas.drawing(r.layout).art.size }

    /// The layout in its borrowed colours, without an emblem.
    private static func field(_ r: Recipe) -> (CGContext) -> Void {
        let base = atlas.drawing(r.layout), dye = dye(r)
        let field = Set(base.paths.indices).subtracting(base.art.emblem)
        func dyed(_ c: RGB) -> RGB { dye.min { $0.from.distance(to: c) < $1.from.distance(to: c) }!.to }
        return { ctx in base.draw(in: ctx, only: field) { _, c in dyed(c) } }
    }

    /// Prepares the drawing once; the returned closure can be called for any size.
    static func compose(_ r: Recipe) -> (CGContext) -> Void {
        let base = atlas.drawing(r.layout), dye = dye(r), drawField = field(r)

        guard let code = r.emblem, let box = atlas.drawing(code).art.motifBox else { return drawField }
        let source = atlas.drawing(code), motif = Set(source.art.motif)
        let (slot, ground) = place(base.art, box, drawField)
        let k = min(slot.width / box.width, slot.height / box.height)

        // A one-colour emblem takes a colour from the borrowed palette that shows up on its background.
        var tint: RGB?
        if atlas.kit[code]!.motif == 1 {
            let used = Set(dye.map(\.to))
            let options = atlas.kit[r.colours]!.palette.sorted { a, b in
                let x = a.contrast(with: ground) * (used.contains(a) ? 1 : 1.15),
                    y = b.contrast(with: ground) * (used.contains(b) ? 1 : 1.15)
                return x > y
            }
            tint =
                options.first.flatMap { $0.contrast(with: ground) >= 1.7 ? $0 : nil }
                ?? (ground.luminance > 0.35 ? RGB(0, 0, 0) : RGB(1, 1, 1))
        }
        return { ctx in
            drawField(ctx)
            ctx.saveGState()
            ctx.translateBy(x: slot.midX, y: slot.midY)
            ctx.scaleBy(x: k, y: k)
            ctx.translateBy(x: -box.midX, y: -box.midY)
            source.draw(in: ctx, only: motif, recolor: tint.map { t in { _, _ in t } })
            ctx.restoreGState()
        }
    }

    /// Where the emblem goes and the colour behind it: the layout's own emblem position if it
    /// has one, otherwise whichever of the usual places has the calmest background.
    private static func place(_ art: FlagArt, _ box: CGRect, _ draw: (CGContext) -> Void) -> (CGRect, RGB) {
        let W = art.width, H = art.height
        let map = Swatch(size: art.size, draw: draw)
        if let own = art.emblemBox {
            let w = min(max(own.width, H * 0.3), W * 0.6), h = min(max(own.height, H * 0.3), H * 0.72)
            let r = CGRect(x: own.midX - w / 2, y: own.midY - h / 2, width: w, height: h)
                .kept(inside: CGRect(origin: .zero, size: art.size))
            return (r, map.main(in: r).color)
        }
        func centred(_ x: Double, _ y: Double, _ s: Double) -> CGRect {
            CGRect(x: W * x - H * s * 0.6, y: H * y - H * s / 2, width: H * s * 1.2, height: H * s)
        }
        let spots: [(CGRect, Double)] = [
            (centred(0.5, 0.5, 0.52), 0.12), (centred(0.5, 0.5, 0.32), 0.10), (centred(0.2, 0.5, 0.32), 0.06),
            (centred(0.22, 0.24, 0.34), 0.04), (centred(0.72, 0.5, 0.42), 0.02), (centred(0.74, 0.26, 0.3), 0),
            (centred(0.74, 0.74, 0.3), 0)
        ]
        let best = spots.map { s in (s.0, map.main(in: s.0), s.1) }.max { $0.1.share + $0.2 < $1.1.share + $1.2 }!
        return (best.0, best.1.color)
    }

    // MARK: Words

    /// A made-up country name from two of the donors, never the name of a real country.
    static func name(_ r: Recipe) -> String {
        let pairs = [(r.layout, r.emblem ?? r.colours), (r.layout, r.colours), (r.colours, r.layout), (r.emblem ?? r.colours, r.layout)]
        return pairs.lazy.map { blend($0, $1) }.first { !realNames.contains($0) } ?? stem(r.layout) + "land"
    }

    private static let realNames = Set(
        atlas.countries.flatMap { [$0.name, $0.spokenName] + $0.spokenName.split(whereSeparator: { " -".contains($0) }).map(String.init) })

    /// The one telling word of a country's name.
    private static func stem(_ code: String) -> String {
        // These endings join up into words nobody wants on a flag.
        if let safe = ["me": "Montene", "cv": "Verde", "tm": "Turkmen"][code] { return safe }
        let skip: Set<String> = [
            "the", "of", "and", "saint", "north", "south", "new", "united", "republic", "dr", "côte", "d'ivoire", "central", "san", "el",
            "são", "states", "city", "arab"
        ]
        let words = atlas[code].spokenName.split { " -".contains($0) }.map(String.init)
        return words.first { !skip.contains($0.lowercased()) && $0.count > 3 } ?? words.last!
    }

    /// Joins the front of one name to the back of another: Norway and Jamaica make Noraica.
    static func blend(_ front: String, _ back: String) -> String {
        let vowels = Set("aeiouyáéíóúàèìòùâêîôûãõäëïöü")
        func isVowel(_ c: Character) -> Bool { vowels.contains(Character(c.lowercased())) }
        let a = Array(stem(front)), b = Array(stem(back))
        let from = b.indices.first { $0 >= b.count * 2 / 5 && isVowel(b[$0]) } ?? b.count / 2
        let end = String(b[from...]).lowercased()
        if let safe = ["ne": "Niger", "ng": "Niger", "mh": "Marsh", "hr": "Croat", "es": "Spani"][front] { return safe + end }
        var cut = max(2, (a.count + 1) / 2)
        while cut > 2, isVowel(a[cut - 1]) { cut -= 1 }
        if isVowel(a[cut - 1]), cut < a.count, !isVowel(a[cut]) { cut += 1 }
        return String(a[..<cut]) + end
    }

    struct Meaning: Hashable { let source: String, title: String, text: String }

    /// What the borrowed parts stand for on the flags they came from.
    static func meanings(_ r: Recipe) -> [Meaning] {
        let used = dye(r).map(\.to)
        var out = atlas[r.colours].parts.filter { p in
            p.colors?.contains { c in used.contains { $0.distance(to: c) < 0.25 } } ?? false
        }.map { Meaning(source: r.colours, title: $0.title, text: $0.text) }
        if let e = r.emblem, let p = atlas[e].parts.first(where: { $0.colors == nil && !$0.paths.isEmpty }) {
            out.insert(Meaning(source: e, title: p.title, text: p.text), at: 0)
        }
        return out
    }
}

private extension CGRect {
    func kept(inside o: CGRect) -> CGRect {
        CGRect(
            x: min(max(minX, o.minX), max(o.minX, o.maxX - width)), y: min(max(minY, o.minY), max(o.minY, o.maxY - height)), width: width,
            height: height)
    }
}

/// A tiny render of the field, for asking "what colour is it just here?"
private struct Swatch {
    private var px = [UInt8](repeating: 0, count: 96 * 64 * 4)
    private let size: CGSize
    private let w = 96, h = 64

    init(size: CGSize, draw: (CGContext) -> Void) {
        self.size = size
        px.withUnsafeMutableBytes { buf in
            guard
                let c = CGContext(
                    data: buf.baseAddress, width: 96, height: 64, bitsPerComponent: 8, bytesPerRow: 96 * 4,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return }
            c.setShouldAntialias(false)
            c.translateBy(x: 0, y: 64)
            c.scaleBy(x: 96 / size.width, y: -64 / size.height)
            draw(c)
        }
    }

    /// True when a person would call the two the same flag, allowing for slightly different shades.
    func looksLike(_ o: Swatch) -> Bool {
        // Every seventh pixel is plenty, and keeps the shuffle instant.
        let step = 7 * 4, most = w * h / 175
        return px.withUnsafeBufferPointer { a in
            o.px.withUnsafeBufferPointer { b in
                var off = 0, i = 0
                while i < a.count {
                    let dr = Int(a[i]) - Int(b[i]), dg = Int(a[i + 1]) - Int(b[i + 1]), db = Int(a[i + 2]) - Int(b[i + 2])
                    if dr * dr > 4900 || dg * dg > 4900 || db * db > 4900 {
                        off += 1
                        if off > most { return false }
                    }
                    i += step
                }
                return true
            }
        }
    }

    /// The commonest colour inside a rectangle and the share of it that colour covers.
    func main(in r: CGRect) -> (color: RGB, share: Double) {
        let x0 = max(0, Int(r.minX / size.width * 96)), x1 = min(w - 1, Int(r.maxX / size.width * 96))
        let y0 = max(0, Int(r.minY / size.height * 64)), y1 = min(h - 1, Int(r.maxY / size.height * 64))
        guard x0 <= x1, y0 <= y1 else { return (RGB(1, 1, 1), 0) }
        var tally: [UInt32: Int] = [:]
        for y in y0...y1 {
            for x in x0...x1 {
                let i = (y * w + x) * 4
                if px[i + 3] > 127 { tally[UInt32(px[i]) << 16 | UInt32(px[i + 1]) << 8 | UInt32(px[i + 2]), default: 0] += 1 }
            }
        }
        guard let top = tally.max(by: { ($0.value, $0.key) < ($1.value, $1.key) }) else { return (RGB(1, 1, 1), 0) }
        let v = top.key
        return (
            RGB(Double(v >> 16 & 255) / 255, Double(v >> 8 & 255) / 255, Double(v & 255) / 255),
            Double(top.value) / Double((x1 - x0 + 1) * (y1 - y0 + 1))
        )
    }
}
