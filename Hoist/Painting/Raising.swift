import MetalKit
import SwiftUI

/// Two figures in ink raise a pair of flags, as one of them raises the first flag of the opening. False Flag has them bring in each new
/// pair. The web version is `web/js/raising.js`.
struct Raising: UIViewRepresentable {
    enum Stage { case hauling, dry, done }

    /// One of them: whose flag it is, the room there is for it all, and where the flag belongs.
    struct Man: Equatable { let code: String; let cell, flag: CGRect }

    let men: [Man]
    /// Told when the paint has all but dried into just what the flags look like, so that they can come in under it, and when it can go.
    let reached: (Stage) -> Void
    @Environment(\.colorScheme) private var scheme

    func makeUIView(context: Context) -> RaisingStage { RaisingStage(reached) }
    func updateUIView(_ v: RaisingStage, context: Context) { (v.men, v.dark) = (men, scheme == .dark) }
    static func dismantleUIView(_ v: RaisingStage, coordinator: ()) { v.isPaused = true }

    /// The paint for the next pair, mixed while the reader has something to read, as it would hold up the figures.
    @MainActor private static var ahead: [String: Task<FlagPaint?, Never>] = [:]
    @MainActor static func getReady(_ codes: [String]) {
        ahead = Dictionary(uniqueKeysWithValues: codes.map { ($0, mix($0)) })
    }
    @MainActor static func paint(_ code: String) async -> FlagPaint? { await (ahead.removeValue(forKey: code) ?? mix(code)).value }
    /// As fine as the flag itself.
    @MainActor private static func mix(_ code: String) -> Task<FlagPaint?, Never> {
        let flag = Atlas.shared.drawing(code), seed = Cloth.country(code).seed
        return Task.detached(priority: .userInitiated) {
            guard let painter = await World.load()?.painter else { return nil }
            let image = Render.image(size: flag.art.size, width: 1024) { flag.draw(in: $0) }
            return image.cgImage.flatMap { FlagPaint($0, seed: seed, fine: true, painter: painter) }
        }
    }
}

final class RaisingStage: MTKView, MTKViewDelegate {
    var men: [Raising.Man] = []
    var dark = false
    private let reached: (Raising.Stage) -> Void
    private var stage = Raising.Stage.hauling
    private var world: World?
    private var paints: [FlagPaint] = []
    private var t = 0.0
    private var last: CFTimeInterval?

    init(_ reached: @escaping (Raising.Stage) -> Void) {
        self.reached = reached
        super.init(frame: .zero, device: nil)
        clearForPaint()
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        delegate = self
        Task { [weak self] in
            guard let world = await World.load() else { return reached(.done) }
            guard let self else { return }
            for m in men { if let paint = await Raising.paint(m.code) { paints.append(paint) } }
            guard paints.count == men.count else { return reached(.done) }
            self.world = world
            device = world.painter.device
            isPaused = false
        }
    }
    required init(coder: NSCoder) { fatalError() }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        // A page that takes a moment to load slows them down. It must not make them jump.
        let now = CACurrentMediaTime(), dt = min(now - (last ?? now), 1.0 / 20)
        last = now
        if Date.now >= Passage.clears { t += dt }
        let last = Figure.dried(second: true), next: Raising.Stage = t > last + 0.1 ? .done : t > last - 0.15 ? .dry : .hauling
        if next != stage {
            stage = next
            // Not while a picture is being drawn.
            DispatchQueue.main.async { [reached] in reached(next) }
        }
        if next == .done { isPaused = true }
        guard let world, bounds.width > 1, let pass = currentRenderPassDescriptor, let drawable = currentDrawable,
            let b = world.painter.queue.makeCommandBuffer(), let e = b.makeRenderCommandEncoder(descriptor: pass)
        else { return }
        let all = men.enumerated().map { i, m in Figure.scene(t, in: m.cell, flag: m.flag, second: i == 1) }
        for (i, s) in all.enumerated() { ink(s, i, world, e) }
        for (i, s) in all.enumerated() {
            var f = Painter.Frame()
            f.view = [Float(bounds.width), Float(bounds.height)]
            f.origin = [Float(s.flag.minX), Float(s.flag.minY)]
            f.size = [Float(s.flag.width / 0.92), Float(s.flag.height)]
            f.time = Float(0.2 + t * 1.3 + Double(i) * 0.5)
            f.gust = 1.2
            f.head = Painter.far * Float(s.paint)
            f.dry = Float(s.dry)
            f.dark = dark ? 1 : 0
            f.pixel = Float(1 / contentScaleFactor)
            world.painter.draw(paints[i], f, with: e)
        }
        e.endEncoding()
        b.present(drawable)
        b.commit()
    }

    /// The pole, the rope and then whoever is at it, in the inks of the flag.
    private func ink(_ s: Figure.Scene, _ i: Int, _ world: World, _ e: MTLRenderCommandEncoder) {
        let own = GlobePlace.all.first { $0.code == men[i].code }, inks = ((dark ? own?.night : own?.inks) ?? []).map(World.colour)
        guard inks.count == 4 else { return }
        let w = Float(bounds.width), h = Float(bounds.height)
        func brush(_ unit: Double, _ a: SIMD4<Float>) -> World.Brush {
            World.Brush(
                vp: .init([2 / w, 0, 0, 0], [0, -2 / h, 0, 0], [0, 0, 1, 0], [-1, 1, 0, 1]),
                o: [Float(s.foot.x), Float(s.foot.y), 0, 1], x: [Float(unit), 0, 0, 0], y: [0, Float(unit), 0, 0],
                inks: (inks[0], inks[1], inks[2], inks[3]), a: a)
        }
        func line(_ points: [Figure.Point], _ width: Double, _ dry: Double, _ luck: Double) {
            // Lines are drawn with the same brush, however thin they are, so it is their ends that are brought closer.
            let k = World.line / width
            let stroke = World.stroke(
                points.map { $0 * k }, width: World.line, dry: dry, seed: luck + Double(i), grown: s.drawn, gone: s.gone, square: true)
            world.draw([stroke], brush(s.unit / k, [1, 0, 1, 1]), with: e, from: Figure.strokes.count)
        }
        let (a, b, pulling) = Figure.hands(s.x), hand = pulling == 1 ? b : a, pole = Figure.pole, top = -s.tall
        line([[pole, 0.02], [pole, top / 2], [pole, top]], 0.034, 0.12, 71)
        line([[pole - 0.02, top + 0.03], hand, [pole - 0.10, 0]], 0.009, 0, 81)
        // Not at once, as the last pair is still dropping out of sight.
        world.draw(
            world.figure(s.x, s.since + Double(i) * 1.7, gone: s.gone, without: Figure.trails) {
                Figure.smooth(0, 1, (s.since - 0.08 - $0 * 0.4) / 0.16)
            },
            brush(s.unit, [1, Float(Figure.left), Float(Figure.width), 0]), with: e)
    }
}
