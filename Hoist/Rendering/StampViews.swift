import CoreText
import SwiftUI

extension Stamp {
    /// What is written in a stamp, besides what is always there.
    struct Entry { var time: String?, date: String? }

    /// Draws the stamp in a space of its own size. One that has not been earned is only an outline of where it will go.
    func draw(in cg: CGContext, colour: CGColor, entry: Entry?) {
        cg.beginTransparencyLayer(auxiliaryInfo: nil)
        defer { cg.endTransparencyLayer() }
        cg.setFillColor(colour)
        cg.setStrokeColor(colour)
        cg.setLineCap(.round)
        cg.setLineJoin(.round)
        for m in marks {
            switch m {
            case .line(let d, let w, let out):
                if out || w < Self.fine, entry == nil { continue }
                cg.setLineWidth(entry == nil ? 1 : w)
                cg.setLineDash(phase: 0, lengths: entry == nil ? [2.5, 3] : [])
                cg.addPath(.flag(d))
                cg.setBlendMode(out ? .destinationOut : .normal)
                cg.strokePath()
                cg.setBlendMode(.normal)
            case .solid(let d, let out):
                // In an outline it hides what is behind it.
                cg.addPath(.flag(d))
                cg.setBlendMode(out || entry == nil ? .destinationOut : .normal)
                cg.fillPath()
                cg.setBlendMode(.normal)
                if out || entry != nil { continue }
                cg.addPath(.flag(d))
                cg.setLineWidth(1)
                cg.setLineDash(phase: 0, lengths: [2.5, 3])
                cg.strokePath()
            case .words(let t, let x, let y, let size, let out):
                cg.setBlendMode(out && entry != nil ? .destinationOut : .normal)
                Self.write(Self.fill(t, entry), size, at: CGPoint(x: x, y: y), in: cg)
                cg.setBlendMode(.normal)
            case .bent(let t, let radius, let size, let top, let out):
                cg.setBlendMode(out && entry != nil ? .destinationOut : .normal)
                // Letters one at a time, each turned to stand on the curve.
                let letters = Self.fill(t, entry).map(String.init), wide = letters.map { Self.line($0, size).width + size * 0.1 },
                    all = wide.reduce(0, +)
                var along = 0.0
                for (letter, w) in zip(letters, wide) {
                    let a = (along + w / 2 - all / 2) / radius
                    along += w
                    cg.saveGState()
                    cg.translateBy(x: width / 2, y: width / 2)
                    cg.rotate(by: top ? a : -a)
                    Self.write(letter, size, at: CGPoint(x: 0, y: top ? -radius : radius), in: cg)
                    cg.restoreGState()
                }
                cg.setBlendMode(.normal)
            }
        }
        guard entry != nil else { return }
        if ink == .gold {
            // Foil does not wear like ink. It catches the light.
            cg.setBlendMode(.sourceAtop)
            let shine = CGGradient(
                colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colorComponents: Self.shine.flatMap { [1, 1, 1, $0.1] },
                locations: Self.shine.map(\.0), count: Self.shine.count)!
            cg.drawLinearGradient(
                shine, start: .zero, end: CGPoint(x: width, y: height * 0.8), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            return
        }
        // The small gaps in the ink of a rubber stamp.
        var rng = Seeded(UInt64(Self.all.firstIndex { $0.id == id }! + 1))
        func next() -> Double { Double(rng.next() >> 40) / Double(1 << 24) }
        cg.setBlendMode(.destinationOut)
        for _ in 0..<90 {
            cg.setAlpha(0.25 + next() * 0.6)
            let x = next() * width, y = next() * height, r = 0.25 + pow(next(), 3) * 1.5
            cg.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
        }
    }

    /// Where light falls across the foil, and how strongly.
    private static let shine: [(CGFloat, CGFloat)] = [
        (0, 0.02), (0.22, 0.34), (0.36, 0.04), (0.55, 0), (0.7, 0.4), (0.82, 0.06), (1, 0.16)
    ]

    private static func fill(_ t: String, _ entry: Entry?) -> String {
        t.replacingOccurrences(of: "{time}", with: entry?.time ?? "").replacingOccurrences(of: "{date}", with: entry?.date ?? "")
    }

    private static func line(_ t: String, _ size: Double) -> (line: CTLine, width: Double) {
        let font = CTFontCreateWithName("AvenirNextCondensed-DemiBold" as CFString, size, nil)
        let line = CTLineCreateWithAttributedString(
            NSAttributedString(
                string: t,
                attributes: [
                    NSAttributedString.Key(kCTFontAttributeName as String): font,
                    NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true
                ]))
        return (line, CTLineGetTypographicBounds(line, nil, nil, nil))
    }

    private static func write(_ t: String, _ size: Double, at p: CGPoint, in cg: CGContext) {
        guard !t.isEmpty else { return }
        let (line, width) = line(t, size)
        cg.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        cg.textPosition = CGPoint(x: p.x - width / 2, y: p.y)
        CTLineDraw(line, cg)
    }

    /// "2026-12-26" for the reader, with the month in full or short.
    static func day(_ text: String, _ month: Date.FormatStyle.Symbol.Month = .wide) -> String? {
        let n = text.split(separator: "-").compactMap { Int($0) }
        guard n.count == 3, let date = Calendar.current.date(from: DateComponents(year: n[0], month: n[1], day: n[2])) else { return nil }
        return date.formatted(Date.FormatStyle(locale: Locale(identifier: "en_GB")).day().month(month).year())
    }
}

/// A stamp as it is in the reader's passport.
struct StampPicture: View {
    let stamp: Stamp

    @Environment(Progress.self) private var progress
    @Environment(\.self) private var surroundings

    var body: some View {
        let date = progress.stamps[stamp.id]
        let best = progress.best(stamp)
        let colour = (date == nil ? Theme.haze : Theme.ink(stamp.ink)).resolve(in: surroundings).cgColor
        VectorCanvas(size: CGSize(width: stamp.width, height: stamp.height)) {
            stamp.draw(
                in: $0, colour: colour, entry: date.map { .init(time: best?.total.clock, date: Stamp.day($0, .abbreviated)?.uppercased()) })
        }
        .aspectRatio(stamp.width / stamp.height, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// The emblem on the passport, in the colour of what is printed there.
struct PassportCrest: View {
    @Environment(\.self) private var surroundings

    var body: some View {
        let colour = Theme.gilt.resolve(in: surroundings).cgColor
        VectorCanvas(size: CGSize(width: 120, height: 120)) { cg in
            cg.setStrokeColor(colour)
            cg.setFillColor(colour)
            cg.setLineCap(.round)
            cg.setLineJoin(.round)
            for m in Stamp.crest {
                switch m {
                case .line(let d, let w, _): cg.addPath(.flag(d)); cg.setLineWidth(w); cg.strokePath()
                case .solid(let d, _): cg.addPath(.flag(d)); cg.fillPath()
                default: break
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// The front of the passport. A page is 350 of `unit` across, and `type` sizes what is on it.
struct PassportCover: View {
    let unit: CGFloat
    var type: CGFloat?

    var body: some View {
        let u = type ?? unit
        VStack(spacing: 0) {
            Text("Passport").font(.bodoni(fixed: 58 * u))
            Spacer(minLength: 0)
            PassportCrest().frame(width: 170 * u, height: 170 * u)
            Spacer(minLength: 0)
            Text("Hoist").font(.bodoni(fixed: 34 * u))
        }
        .lineLimit(1)
        .foregroundStyle(Theme.gilt)
        .padding(.vertical, 40 * u)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.cover)
        .accessibilityHidden(true)
    }
}

/// The fine lines printed across a page, there to make it hard to copy.
struct PagePrint: View {
    var body: some View {
        Canvas { ctx, size in
            let W = Stamp.pageWidth, k = size.width / W, H = size.height / k
            ctx.scaleBy(x: k, y: k)
            var lines = Path()
            for y in stride(from: -8, to: H + 8, by: 9) {
                lines.addLines(stride(from: 0, through: W, by: 5).map { CGPoint(x: $0, y: y + sin($0 / 26 + y / 40) * 5) })
            }
            for k in 0..<9 {
                lines.addLines(
                    (0...240).map { i in
                        let a = Double(i) / 120 * .pi, r = min(W, H) * 0.4 * (0.74 + 0.26 * cos(a * 8 + Double(k) / 9 * .pi * 2))
                        return CGPoint(x: W / 2 + r * cos(a), y: H / 2 + r * sin(a))
                    })
            }
            ctx.stroke(lines, with: .color(Theme.haze.opacity(0.2)), lineWidth: 0.6)
        }
        .accessibilityHidden(true)
    }
}
