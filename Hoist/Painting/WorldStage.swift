import MetalKit
import UIKit

/// What every picture of the globe shares: the world, its baked pictures for light and dark pages, and the flags painted so far.
@MainActor
final class Globe {
    static let shared = Globe()

    private(set) var world: World?
    private var art: [Bool: World.Art] = [:]
    private var reading: [Bool: Task<World.Art?, Never>] = [:]
    private var paints: [Int: FlagPaint] = [:]

    /// Reads whatever is needed for a page like this. False only where there is no Metal.
    func ready(dark: Bool) async -> Bool {
        guard let world = await World.load() else { return false }
        self.world = world
        if art[dark] == nil {
            let task = reading[dark] ?? Task.detached(priority: .userInitiated) { world.art(dark: dark) }
            reading[dark] = task
            art[dark] = await task.value
        }
        return art[dark] != nil
    }

    func isReady(dark: Bool) -> Bool { world != nil && art[dark] != nil }

    /// The same, but quietly, a moment after a page has come up, so that the globe is there by the time it is asked for.
    func readAhead() async {
        guard (try? await Task.sleep(for: .seconds(1))) != nil else { return }
        _ = await ready(dark: UITraitCollection.current.userInterfaceStyle == .dark)
    }

    func paint(_ man: Int) -> FlagPaint? {
        if let p = paints[man] { return p }
        guard let world, let image = FlagThumb.image(GlobePlace.all[man].code).cgImage else { return nil }
        if paints.count > 12 { paints = paints.filter { $0.key == world.hero } }
        paints[man] = FlagPaint(image, seed: 40, painter: world.painter)
        return paints[man]
    }

    fileprivate func draw(_ v: World.View, in stage: MTKView) {
        guard let world, let art = art[v.dark] ?? art[!v.dark], let pass = stage.currentRenderPassDescriptor,
            let drawable = stage.currentDrawable,
            let b = world.painter.queue.makeCommandBuffer()
        else { return }
        world.draw(v, art, paint: v.live > 0 ? v.star.flatMap(paint) : nil, in: pass, b)
        b.present(drawable)
        b.commit()
    }
}

/// Where the globe is drawn. It asks what to show before each frame, and shows nothing until there is something to show.
final class WorldStage: MTKView, MTKViewDelegate {
    /// Given the seconds since the last frame. Nil leaves the picture as it was.
    var picture: ((_ dt: Double) -> World.View?)?
    /// With Reduce Motion on, it is drawn only when it is asked for.
    var still = false { didSet { if still != oldValue { rest() } } }
    private var last: CFTimeInterval?

    init() {
        super.init(frame: .zero, device: nil)
        clearForPaint()
        delegate = self
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (v: WorldStage, _) in
            guard v.device != nil else { return }
            Task {
                _ = await Globe.shared.ready(dark: v.dark); v.setNeedsDisplay()
            }
        }
    }
    required init(coder: NSCoder) { fatalError() }

    var dark: Bool { traitCollection.userInterfaceStyle == .dark }

    func start() {
        guard let world = Globe.shared.world else { return }
        device = world.painter.device
        rest()
    }
    func rest() {
        last = nil
        enableSetNeedsDisplay = still
        isPaused = still || device == nil
        if device != nil { setNeedsDisplay() }
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) { if still { setNeedsDisplay() } }

    func draw(in view: MTKView) {
        guard window != nil, bounds.width > 1, bounds.height > 1 else { last = nil; return }
        // A page that takes a moment to load slows the world. It must not make it jump.
        let now = CACurrentMediaTime(), dt = min(now - (last ?? now), 1.0 / 20)
        last = now
        if let v = picture?(dt) { Globe.shared.draw(v, in: self) }
    }
}
