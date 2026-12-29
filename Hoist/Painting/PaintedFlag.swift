import MetalKit
import SwiftUI

/// What a painted flag is a painting of.
enum Cloth: Hashable {
    case country(String)
    case design(Recipe)
    /// White cloth with nothing on it, for when showing a flag would give away the answer.
    case blank

    @MainActor var image: CGImage? {
        switch self {
        case .country(let code): FlagThumb.image(code).cgImage
        case .design(let r): Render.image(size: Mixer.size(r), width: 512, draw: Mixer.compose(r)).cgImage
        case .blank:
            Render.image(size: CGSize(width: 3, height: 2), width: 48) {
                $0.setFillColor(gray: 1, alpha: 1); $0.fill(CGRect(x: 0, y: 0, width: 3, height: 2))
            }.cgImage
        }
    }

    /// Width of the painted cloth for each unit of height.
    @MainActor var aspect: Double {
        switch self {
        case .country(let code): FlagPaint.aspect(Atlas.shared[code].aspect)
        case .design(let r): FlagPaint.aspect(Mixer.size(r).width / Mixer.size(r).height)
        case .blank: 1.5
        }
    }

    var seed: UInt64 {
        switch self {
        case .country(let code): code.utf8.reduce(7) { $0 &* 31 &+ UInt64($1) }
        case .design(let r): (r.layout + r.colours + (r.emblem ?? "")).utf8.reduce(11) { $0 &* 31 &+ UInt64($1) }
        case .blank: 3
        }
    }

    /// A flag to paint when any will do. Never today's, which the reader may yet colour from memory.
    static func any(besides last: Cloth? = nil) -> Cloth {
        let today = Atlas.shared.today().code
        return Atlas.shared.countries.map { Cloth.country($0.code) }.filter { $0 != .country(today) && $0 != last }.randomElement()!
    }
}

/// A flag painted in ink and wash that flaps in the wind. Change the cloth and the old flag blows
/// away as the new one is painted. Decoration only: the accurate flag is always shown elsewhere.
struct PaintedFlag: UIViewRepresentable {
    let cloth: Cloth?
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.colorScheme) private var scheme

    func makeUIView(context: Context) -> FlagStage {
        let v = FlagStage()
        v.margin = 16
        return v
    }

    func updateUIView(_ v: FlagStage, context: Context) {
        v.still = still
        v.dark = scheme == .dark
        v.show(cloth)
    }

    static func dismantleUIView(_ v: FlagStage, coordinator: ()) { v.isPaused = true }
}

/// Any flag, at the head of a page. A small secret, so nothing points to it: touching the cloth lets it go, and another
/// flag is painted.
struct HeaderFlag: View {
    @Binding var cloth: Cloth

    var body: some View {
        PaintedFlag(cloth: cloth)
            .overlay {
                GeometryReader { room in
                    let r = FlagStage.usual(room.size, cloth.aspect).insetBy(dx: -12, dy: -12)
                    Color.clear
                        .contentShape(.rect)
                        .frame(width: max(r.width, 0), height: max(r.height, 0))
                        .onTapGesture { cloth = .any(besides: cloth) }
                        .position(x: r.midX, y: r.midY)
                }
            }
            .accessibilityHidden(true)
    }
}

extension MTKView {
    /// Sets it up for the brush: clear all over, and at rest until there is something to see.
    func clearForPaint() {
        isOpaque = false
        backgroundColor = .clear
        clearColor = MTLClearColorMake(0, 0, 0, 0)
        colorPixelFormat = Painter.format
        sampleCount = Painter.samples
        preferredFramesPerSecond = ProcessInfo.processInfo.isLowPowerModeEnabled ? 30 : 60
        isPaused = true
    }
}

/// Where painted flags are drawn. Runs only while there is something to see.
final class FlagStage: MTKView, MTKViewDelegate {
    private struct Flying {
        let cloth: Cloth
        let paint: FlagPaint
        var age: Double
        var leaving: Double?
    }

    /// Seconds to paint a flag, and for it to blow away.
    var brushTime = 0.75, blowTime = 0.5
    var margin: CGFloat = 0
    var dark = false
    var still = false { didSet { if still != oldValue { rest() } } }
    /// Where the cloth hangs. The last of the paint drifts about a quarter as far again.
    var hang: (_ view: CGSize, _ aspect: Double) -> CGRect = FlagStage.usual
    static func usual(_ v: CGSize, _ aspect: Double) -> CGRect {
        let h = min(v.height * 0.72, v.width * 0.72 / aspect)
        return CGRect(x: v.width * 0.045, y: v.height * 0.5 - h * 0.46, width: h * aspect, height: h)
    }
    /// Called each frame with how far across the brush and the trailing edge are, in points.
    var onFrame: ((_ brush: CGFloat, _ trail: CGFloat) -> Void)?

    private var painter: Painter?
    private var flying: [Flying] = []
    private var wanted: Cloth?
    private var last: CFTimeInterval?

    init() {
        super.init(frame: .zero, device: nil)
        clearForPaint()
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        delegate = self
        Task { [weak self] in
            guard let p = await Painter.load(), let self else { return }
            painter = p
            device = p.device
            let first = wanted
            wanted = nil
            show(first)
        }
    }

    required init(coder: NSCoder) { fatalError() }

    /// Paints a flag, first letting go of the one that is there. Nil just lets go.
    func show(_ cloth: Cloth?) {
        guard cloth != wanted else { return }
        wanted = cloth
        guard let painter else { return }
        let hadOne = flying.contains { $0.leaving == nil }
        for i in flying.indices where flying[i].leaving == nil { flying[i].leaving = 0 }
        if still { flying = [] }
        if let cloth, let image = cloth.image, let paint = FlagPaint(image, seed: cloth.seed, painter: painter) {
            flying.append(Flying(cloth: cloth, paint: paint, age: hadOne && !still ? -0.16 : 0))
        }
        last = nil
        rest()
    }

    /// With Reduce Motion on, a flag is a still painting that simply appears.
    private func rest() {
        enableSetNeedsDisplay = still
        isPaused = still || flying.isEmpty
        setNeedsDisplay()
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) { if still { setNeedsDisplay() } }

    private var onScreen: Bool {
        guard let window, bounds.width > 1, bounds.height > 1 else { return false }
        return convert(bounds, to: window).intersects(window.bounds)
    }

    /// How far the brush, then the trailing edge, has got for a flag of this age.
    static func progress(age: Double, leaving: Double?, brushTime: Double, blowTime: Double) -> (head: Float, tail: Float) {
        func ease(_ x: Double) -> Double { let x = min(max(x, 0), 1); return x * x * (3 - 2 * x) * 0.6 + x * 0.4 }
        let head = Double(Painter.far) * ease(age / brushTime)
        let tail = leaving.map { -0.4 + (Double(Painter.far) + 0.4) * ease($0 / blowTime) } ?? -1
        return (Float(head), Float(tail))
    }

    func draw(in view: MTKView) {
        guard let painter, onScreen else { last = nil; return }
        // A page that takes a moment to load slows the brush. It must not make it jump.
        let now = CACurrentMediaTime(), dt = min(now - (last ?? now), 1.0 / 30)
        last = now
        for i in flying.indices {
            flying[i].age += dt
            if let l = flying[i].leaving { flying[i].leaving = l + dt }
        }
        flying.removeAll { ($0.leaving ?? 0) >= blowTime }

        guard let pass = currentRenderPassDescriptor, let drawable = currentDrawable, let b = painter.queue.makeCommandBuffer(),
            let e = b.makeRenderCommandEncoder(descriptor: pass)
        else { return }
        for f in flying {
            let r = hang(bounds.size, f.paint.aspect)
            let p =
                still
                ? (head: Painter.far, tail: Float(-1))
                : Self.progress(age: f.age, leaving: f.leaving, brushTime: brushTime, blowTime: blowTime)
            var frame = Painter.Frame()
            frame.view = [Float(bounds.width), Float(bounds.height)]
            frame.origin = [Float(r.minX), Float(r.minY)]
            frame.size = [Float(r.width), Float(r.height)]
            frame.time = still ? 0.75 : Float(max(f.age, 0) + 0.2)
            frame.head = p.head
            frame.tail = p.tail
            frame.gust = still ? 1 : 1 + 0.55 * exp(-Float(max(f.age, 0))) + Float(f.leaving ?? 0)
            frame.dark = dark ? 1 : 0
            frame.pixel = Float(1 / contentScaleFactor)
            frame.margin = Float(margin)
            painter.draw(f.paint, frame, with: e)
            onFrame?(r.minX + CGFloat(p.head) * r.width, r.minX + CGFloat(p.tail) * r.width)
        }
        e.endEncoding()
        b.present(drawable)
        b.commit()
        if flying.isEmpty { isPaused = true }
    }
}
