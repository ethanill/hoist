import SwiftUI

/// The beast at the way into The Gauntlet. It fills the page, its eyes follow the reader, and its jaws are the button. It is put together
/// from the parts sewn by Tools/make_patches.swift, which are three pixels to a point. Everything here is in points for a phone, and
/// `scale` multiplies it.
enum Beast {
    static let eyes = CGSize(width: 300, height: 104), jaws = CGSize(width: 358, height: 148)
    static let bone = Color(RGB(hex: "#F3ECDD"))

    /// A part, at a number of pixels to a point.
    static func part(_ name: String, _ scale: CGFloat = 3) -> UIImage {
        guard let whole = parts[name]?.cgImage else { return UIImage() }
        return UIImage(cgImage: whole, scale: scale, orientation: .up)
    }
    static let names = [
        "top-a", "top-b", "top-c", "top-d", "low-a", "low-b", "low-c", "low-d", "eye-l", "eye-r", "pupil", "twill", "fur", "frame",
        "wall-top", "wall-low", "cleared"
    ]
    private static let parts = Dictionary(uniqueKeysWithValues: names.map { ($0, UIImage.bundled("gauntlet/\($0)")) })

    /// How it feels from one moment to the next. The eyes and the jaws are drawn from the same one, so that they keep time.
    final class Mood {
        /// Where the reader last touched, from -1 to 1 each way from between the eyes, and when.
        private var aim = CGPoint.zero, seen = Date.distantPast
        /// How far the mouth should be open: 0 at rest, 1 when it is pressed and 2 when it is about to bite.
        var want = 0.0
        private(set) var open = 0.0, look = CGPoint(x: 0, y: 0.2), lid = 1.0, breath = 0.0
        private var time = 0.0, last: Date?, next = 2.2, shut = 0.0

        func see(_ p: CGPoint) { (aim, seen) = (CGPoint(x: min(max(p.x, -1), 1), y: min(max(p.y, -1), 1)), .now) }

        func rest() { (want, open, next, shut, last) = (0, 0, 2.2, 0, nil) }

        /// `calm`: nothing moves by itself, and the mouth goes straight to where it should be.
        func step(_ now: Date, calm: Bool) {
            guard !calm else { (open, look, lid, breath) = (min(want, 1), CGPoint(x: 0, y: 0.2), 1, 0); return }
            let dt = min(max(now.timeIntervalSince(last ?? now), 0), 0.05)
            guard dt > 0 || last == nil else { return }
            last = now
            time += dt
            let across: Double = sin(time * 0.7) * 0.55 + sin(time * 0.23) * 0.3, down: Double = sin(time * 0.5 + 1) * 0.3
            let to = now.timeIntervalSince(seen) < 4 ? aim : CGPoint(x: across, y: down), near = min(1, dt * 7)
            look = CGPoint(x: look.x + (to.x - look.x) * near, y: look.y + (to.y - look.y) * near)
            open += (want - open) * min(1, dt * (want > 1.5 ? 16 : 9))
            if want > 1.5 { shut = 0 } else { next -= dt }
            if next < 0 { (shut, next) = (1, .random(in: 2.5...6.5)) }
            shut = max(0, shut - dt * 5.5)
            lid = 1 - sin(shut * .pi) * 0.97
            breath = sin(time * 1.9) * 2.2
        }
    }
}

/// Its back against the night, with its eyes about `eyes`.
struct BeastBack: View {
    let eyes: CGPoint
    let scale: CGFloat

    var body: some View {
        Canvas { c, size in
            c.scaleBy(x: scale, y: scale)
            let w = size.width / scale, h = size.height / scale, at = CGPoint(x: eyes.x / scale, y: eyes.y / scale),
                all = CGRect(x: 0, y: 0, width: w, height: h)
            let head = Self.shape(w, at)
            c.fill(Path(all), with: .tiledImage(Image(uiImage: Beast.part("twill"))))
            c.drawLayer {
                $0.addFilter(.shadow(color: .black.opacity(0.6), radius: 8, y: 4))
                $0.fill(head, with: .tiledImage(Image(uiImage: Beast.part("fur"))))
            }
            c.stroke(head, with: .color(Color(red: 0.63, green: 0.73, blue: 0.82).opacity(0.16)), lineWidth: 1.2)
            let far = max(560, hypot(w / 2, h / 2) * 1.15),
                dusk = Gradient(colors: [.black.opacity(0), Color(red: 0.01, green: 0.02, blue: 0.035).opacity(0.62)])
            c.fill(Path(all), with: .radialGradient(dusk, center: CGPoint(x: at.x, y: at.y + 234), startRadius: 120, endRadius: far))
        }
        .accessibilityHidden(true)
    }

    private static func shape(_ w: CGFloat, _ eyes: CGPoint) -> Path {
        var rng = Seeded(3)
        // It has broad shoulders where there is room for them.
        let rx: CGFloat = 232 + max(0, w - 390) * 0.32, ry: CGFloat = 452, n = Int(((rx + ry) / 7.1).rounded())
        var path = Path()
        for i in 0..<n * 2 {
            let point = i % 2 == 1
            let tuft: CGFloat = point ? 26 * .random(in: 0.55...1.45, using: &rng) : 0,
                lean: CGFloat = point ? .random(in: -0.01...0.01, using: &rng) : 0
            let t = CGFloat(i) / CGFloat(n) * .pi + lean,
                p = CGPoint(x: eyes.x + cos(t) * (rx + tuft), y: eyes.y + 364 + sin(t) * (ry + tuft))
            if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        path.closeSubpath()
        return path
    }
}

/// Both eyes, looking about and blinking.
struct BeastEyes: View {
    let mood: Beast.Mood
    let scale: CGFloat
    let still: Bool
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        TimelineView(.animation(paused: still || calm)) { t in
            Canvas { c, _ in
                mood.step(t.date, calm: calm)
                c.scaleBy(x: scale, y: scale)
                for f in [-1.0, 1.0] { eye(c, f) }
            }
        }
        .frame(width: Beast.eyes.width * scale, height: Beast.eyes.height * scale)
        .accessibilityHidden(true)
    }

    private func eye(_ context: GraphicsContext, _ f: CGFloat) {
        var c = context
        let white = Beast.part(f < 0 ? "eye-l" : "eye-r"), pupil = Beast.part("pupil"), w = white.size.width, h = white.size.height,
            size: CGFloat = 1.06
        c.translateBy(x: Beast.eyes.width / 2 + f * (w * size / 2 + 5), y: Beast.eyes.height / 2)
        c.scaleBy(x: size, y: size * max(0.04, mood.lid * (1 + mood.open * 0.05)))
        let all = CGRect(x: -w / 2, y: -h / 2, width: w, height: h)
        c.drawLayer { l in
            l.draw(Image(uiImage: white), in: all)
            l.blendMode = .sourceAtop
            let x = mood.look.x * 62 / 3 - f * 8 / 3, y = 8.0 / 3 + mood.look.y * 22 / 3
            l.draw(Image(uiImage: pupil), at: CGPoint(x: x, y: y))
            // The brow is over them.
            let dark = Color(red: 0.02, green: 0.03, blue: 0.05),
                shade = Gradient(stops: [.init(color: dark.opacity(0.62), location: 0.1), .init(color: dark.opacity(0), location: 0.55)])
            l.fill(Path(all), with: .linearGradient(shade, startPoint: CGPoint(x: 0, y: -h / 2), endPoint: CGPoint(x: 0, y: h / 2)))
        }
    }
}

/// The mouth. How far it is open bends the lips, and the teeth go with them.
struct BeastJaws: View {
    let mood: Beast.Mood
    let scale: CGFloat
    let still: Bool
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        TimelineView(.animation(paused: still || calm)) { t in
            Canvas { c, _ in
                mood.step(t.date, calm: calm)
                c.scaleBy(x: scale, y: scale)
                draw(c, open: mood.breath * 0.7 + mood.open * 5)
            }
        }
        .frame(width: Beast.jaws.width * scale, height: Beast.jaws.height * scale)
        .accessibilityHidden(true)
    }

    private typealias Tooth = (x: CGFloat, name: String, size: CGFloat)
    private static let top: [Tooth] = [
        (-0.93, "a", 0.72), (-0.79, "c", 0.86), (-0.625, "b", 0.8), (-0.47, "a", 0.82), (-0.315, "d", 0.8), (-0.157, "a", 0.78),
        (0, "d", 0.76),
        (0.157, "a", 0.78), (0.315, "d", 0.8), (0.47, "a", 0.82), (0.625, "b", 0.8), (0.79, "c", 0.86), (0.93, "a", 0.72)
    ]
    private static let low: [Tooth] = [
        (-0.865, "c", 0.74), (-0.705, "b", 0.76), (-0.545, "a", 0.84), (-0.39, "d", 0.76), (-0.235, "a", 0.8), (-0.078, "d", 0.72),
        (0.078, "a", 0.78), (0.235, "d", 0.74), (0.39, "a", 0.82), (0.545, "d", 0.78), (0.705, "b", 0.76), (0.865, "c", 0.74)
    ]

    private func draw(_ c: GraphicsContext, open: CGFloat) {
        let middle = CGPoint(x: Beast.jaws.width / 2, y: Beast.jaws.height / 2), half: CGFloat = 167, lip: CGFloat = 8
        /// Where a lip is, from -1 to 1 across. `way` is 1 for the upper one and -1 for the lower.
        func edge(_ x: CGFloat, _ way: CGFloat) -> CGFloat { middle.y - way * (58 + open) * max(0, 1 - pow(abs(x), 12)).squareRoot() }
        func line(_ way: CGFloat) -> [CGPoint] {
            (0...60).map {
                let x = CGFloat($0) / 30 - 1; return CGPoint(x: middle.x + x * half, y: edge(x, way))
            }
        }
        let up = line(1), down = line(-1)
        let
            inside = Path {
                $0.addLines(up + down.reversed()); $0.closeSubpath()
            }, dark = Gradient(colors: [Color(RGB(hex: "#010203")), Color(RGB(hex: "#10161F"))])
        c.fill(inside, with: .radialGradient(dark, center: middle, startRadius: 4, endRadius: half))

        for (way, kind, teeth) in [(CGFloat(-1), "low-", Self.low), (1, "top-", Self.top)] {
            for tooth in teeth {
                let picture = Beast.part(kind + tooth.name), w = picture.size.width * tooth.size, h = picture.size.height * tooth.size,
                    root = 9 * tooth.size
                let slope = atan((edge(tooth.x + 0.02, way) - edge(tooth.x - 0.02, way)) / (0.04 * half)) * 0.7
                var t = c
                t.translateBy(x: middle.x + tooth.x * half, y: edge(tooth.x, way) - 3 * way)
                t.rotate(by: .radians(slope))
                t.draw(Image(uiImage: picture), in: CGRect(x: -w / 2, y: way > 0 ? -root : root - h, width: w, height: h))
            }
        }
        for (way, points) in [(CGFloat(1), up), (-1, down)] {
            func trace(_ by: CGFloat) -> Path { Path { $0.addLines(points.map { CGPoint(x: $0.x, y: $0.y + by) }) } }
            c.drawLayer {
                $0.addFilter(.shadow(color: .black.opacity(0.7), radius: 2.5, y: way > 0 ? 3 : -2))
                $0.stroke(
                    trace(way * (1 - lip / 2)), with: .tiledImage(Image(uiImage: Beast.part("fur"))),
                    style: StrokeStyle(lineWidth: lip, lineCap: .round, lineJoin: .round))
            }
            c.stroke(
                trace(way > 0 ? 1 - lip : 1), with: .color(Color(red: 0.59, green: 0.69, blue: 0.78).opacity(0.22)),
                style: StrokeStyle(lineWidth: 1.2, lineCap: .round, lineJoin: .round))
        }
    }
}

/// The way in: its jaws, sewn on with a corded edge.
struct BeastButton: View {
    let title: String
    let mood: Beast.Mood
    let scale: CGFloat
    let still: Bool
    let action: () -> Void

    var body: some View {
        Button(title, action: action).buttonStyle(Jaws(mood: mood, scale: scale, still: still))
            .onHover { over in if mood.want < 1.5 { mood.want = over ? 0.45 : 0 } }
    }

    private struct Jaws: ButtonStyle {
        let mood: Beast.Mood, scale: CGFloat, still: Bool
        @Environment(\.accessibilityReduceMotion) private var calm

        func makeBody(configuration: Configuration) -> some View {
            // The cord has a rib every three points, so these are sizes that it goes into.
            let w = 360 * scale, h = 150 * scale, corner = 30 * scale
            ZStack {
                Image(uiImage: Beast.part("fur", 3 / scale)).resizable(resizingMode: .tile).clipShape(.rect(cornerRadius: 27 * scale))
                    .padding(1)
                    .shadow(color: .black.opacity(0.55), radius: 6 * scale, y: 4 * scale)
                BeastJaws(mood: mood, scale: scale, still: still)
                Image(uiImage: Beast.part("frame", 3 / scale))
                    .resizable(capInsets: EdgeInsets(top: corner, leading: corner, bottom: corner, trailing: corner), resizingMode: .tile)
                configuration.label
                    .font(.bodoni(46 * scale, relativeTo: .title))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .foregroundStyle(Beast.bone)
                    .shadow(color: .black, radius: 2, y: 2)
                    .frame(maxWidth: 236 * scale)
            }
            .frame(width: w, height: h)
            .contentShape(.rect(cornerRadius: 27 * scale))
            .brightness(calm && configuration.isPressed ? 0.12 : 0)
            .onChange(of: configuration.isPressed) { _, pressed in if mood.want < 1.5 { mood.want = pressed ? 1 : 0 } }
        }
    }
}

/// Sees where the page is touched, without taking the touch from anything.
struct TouchWatcher: UIViewRepresentable {
    /// In the coordinates of the window.
    let seen: (CGPoint) -> Void

    func makeUIView(context: Context) -> Watch { Watch() }
    func updateUIView(_ view: Watch, context: Context) { view.touch.seen = seen }

    final class Watch: UIView {
        let touch = Touch()
        init() { super.init(frame: .zero); isUserInteractionEnabled = false }
        required init?(coder: NSCoder) { fatalError() }

        override func willMove(toWindow window: UIWindow?) {
            super.willMove(toWindow: window)
            self.window?.removeGestureRecognizer(touch)
            window?.addGestureRecognizer(touch)
        }
    }

    /// It never recognises anything, so nothing waits for it.
    final class Touch: UIGestureRecognizer {
        var seen: (CGPoint) -> Void = { _ in }
        init() { super.init(target: nil, action: nil); (cancelsTouchesInView, delaysTouchesEnded) = (false, false) }
        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) { seen(location(in: nil)) }
        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) { seen(location(in: nil)) }
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { state = .failed }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { state = .failed }
    }
}
