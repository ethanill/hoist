import CoreGraphics
import Foundation
import ImageIO
import Metal
import simd

/// The painted globe: every flag, raised by a figure in ink. Works out where the camera is and draws what it sees.
/// The web version is `web/js/world.js`. Change one and change the other.
final class World: @unchecked Sendable {
    typealias Vector = SIMD3<Double>

    /// The baked pictures for a light page or a dark one.
    struct Art: @unchecked Sendable { let flags, figures, land, pole: MTLTexture; let borders: [MTLTexture]; let inks: MTLBuffer }

    /// `room` is how large it can be, standing in its own country, without covering the neighbours.
    struct Man { let index: Int; let home, near, far: Vector; let shy: Bool; let beat, room: Double }

    /// What one country's figure is doing: how many pulls it has made, how far up its flag is, and how much of it all is painted.
    struct Act { var x = 9.0, up = 1.0, drawn = 1.0, pole = 1.0, wet = 1.0, strength = 1.0 }

    /// Everything needed to draw one picture.
    struct View {
        var time = 0.0, size = CGSize.zero, scale = 1.0, dark = false
        var eye = Vector(0, 0, 9), at = Vector.zero, up = Vector(0, 1, 0), lift = 0.0
        /// How far the world has got on its way to `dock`, a place on the page, and how wide it is before it sets off.
        var leave = 0.0, dock = CGRect.zero, span = 1.0
        /// The figure painted afresh for every frame, and how much of it is that and not the baked one.
        var star: Int?, live = 0.0, big = 1.0
        /// How far poles lean outwards like pins, how far they stand up straight instead, and how big everything on the ball is.
        var lean = 1.0, upright = 0.0, stature = 1.0
        /// How far everyone has gone from where they have room to the middle of their country, and how far each is drawn down over that
        /// point.
        var home = 0.0, sink = 0.0, focus = 0.0
        var loose = 0.0, sparse = 0.0, wash = 1.0, grow = 1.0, thick = 1.0, rope = 1.0
        var act: (Man) -> Act = { _ in Act() }
        /// How much of a stroke that comes `from` so far into the drawing is there.
        var ink: (_ from: Double) -> Double = { _ in 1 }
        /// The rule under the wordmark: where, and how much is drawn and gone.
        var rule: (from: CGPoint, to: CGPoint, width: Double, grown: Double, gone: Double)?
    }

    /// Something that can be touched.
    struct Hit { let man: Int; let foot, hoist, fly, body: Vector; let facing, fits: Double }

    let painter: Painter
    let men: [Man]
    let hero: Int
    private let ground, sheet, hair: MTLRenderPipelineState
    private let hairs: MTLBuffer, hairCount: Int
    private let lead: (many: MTLTexture, one: MTLTexture)
    private(set) var hits: [Hit] = []
    private var projection = simd_double4x4(1)

    // Each painted flag has a tile of its own, with room for the paint to run out past the fly.
    static let tile = CGSize(width: 256, height: 170), across = 15, down = 14, flag = CGRect(x: 10, y: 32, width: 172, height: 106)
    static let poses = 24, posesAcross = 6, figure = CGSize(width: 333, height: 196)
    static let view = 30.0 * .pi / 180

    // MARK: Getting ready

    @MainActor private static var making: Task<World?, Never>?
    /// Compiling takes a moment, so it is done once, away from the main thread and beside the painter's. Nil only where there is no Metal.
    @MainActor static func load() async -> World? {
        if making == nil {
            making = Task.detached(priority: .userInitiated) {
                async let ink = compiled()
                guard let painter = await Painter.load() else { return nil }
                return World(painter, ink: await ink)
            }
        }
        return await making!.value
    }
    private static func compiled() -> MTLLibrary? {
        try? MTLCreateSystemDefaultDevice()?.makeLibrary(source: WorldInk.source, options: nil)
    }

    init?(_ painter: Painter, ink: MTLLibrary? = nil, places: [GlobePlace] = GlobePlace.all) {
        self.painter = painter
        let near = places.map { Vector($0.near) }, home = places.map { Vector($0.home) }
        guard let hero = places.firstIndex(where: { $0.code == "ki" }),
            let library = try? ink ?? painter.device.makeLibrary(source: WorldInk.source, options: nil)
        else { return nil }
        self.hero = hero
        men = places.indices.map { i in
            Man(
                index: i, home: home[i], near: near[i], far: places[i].far.map { Vector($0) } ?? near[i], shy: places[i].far == nil,
                beat: (Double(i) * 2.399).truncatingRemainder(dividingBy: 2 * .pi),
                room: home.indices.reduce(1) { $1 == i ? $0 : min($0, simd_distance(home[i], home[$1])) } * 5.2)
        }
        // Every hair of every stroke: which stroke, and how far across it.
        var list: [SIMD2<Float>] = []
        for (i, s) in (Figure.strokes.map(\.width) + [Self.line]).enumerated() {
            let n = Self.hairs(s)
            for k in 0..<n { list.append([Float(i), Float(k) / Float(n - 1) * 2 - 1]) }
        }
        guard let ground = Painter.pipeline("ground", library), let sheet = Painter.pipeline("sheet", library),
            let hair = Painter.pipeline("hair", library),
            let hairs = painter.device.makeBuffer(bytes: list, length: list.count * 8, options: .storageModeShared),
            let lead = Self.canvas(painter.device, Int(Self.tile.width) * 4, Int(Self.tile.height) * 4, mips: true)
        else { return nil }
        (self.ground, self.sheet, self.hair, self.hairs, hairCount, self.lead) = (ground, sheet, hair, hairs, list.count, lead)
    }

    /// How wide the brush is for a line that is not part of a figure.
    static let line = 0.11
    private static func hairs(_ width: Double) -> Int { Int(Figure.clamp((width * 420).rounded(), 7, 46)) }

    /// A picture to paint on, and the plain one it becomes.
    static func canvas(_ device: MTLDevice, _ w: Int, _ h: Int, mips: Bool = false, readable: Bool = false) -> (
        many: MTLTexture, one: MTLTexture
    )? {
        let m = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: Painter.format, width: w, height: h, mipmapped: false)
        m.textureType = .type2DMultisample
        m.sampleCount = Painter.samples
        m.usage = .renderTarget
        m.storageMode = .private
        let o = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: Painter.format, width: w, height: h, mipmapped: mips)
        o.usage = [.renderTarget, .shaderRead]
        o.storageMode = readable ? .shared : .private
        guard let many = device.makeTexture(descriptor: m), let one = device.makeTexture(descriptor: o) else { return nil }
        return (many, one)
    }

    static func pass(_ c: (many: MTLTexture, one: MTLTexture)) -> MTLRenderPassDescriptor {
        let p = MTLRenderPassDescriptor(), a = p.colorAttachments[0]!
        (a.texture, a.resolveTexture, a.loadAction, a.storeAction, a.clearColor) = (
            c.many, c.one, .clear, .multisampleResolve, MTLClearColorMake(0, 0, 0, 0)
        )
        return p
    }

    /// The pictures of the coast and the borders. See `Tools/build_map.swift`.
    private static let map = ["land", "border-a", "border-b"]
    /// Reads the baked pictures. Slow enough to be kept off the main thread.
    func art(dark: Bool, places: [GlobePlace] = GlobePlace.all, read: (String) -> URL? = { Atlas.url("globe/" + $0, "webp") }) -> Art? {
        func texture(_ name: String, colour: Bool) -> MTLTexture? {
            guard let url = read(name), let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
            else { return nil }
            let w = image.width, h = image.height, per = colour ? 4 : 1
            guard
                let c = CGContext(
                    data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * per,
                    space: colour ? CGColorSpace(name: CGColorSpace.sRGB)! : CGColorSpaceCreateDeviceGray(),
                    bitmapInfo: (colour ? CGImageAlphaInfo.premultipliedLast : .none).rawValue), let bytes = c.data
            else { return nil }
            c.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            let d = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: colour ? .rgba8Unorm : .r8Unorm, width: w, height: h, mipmapped: !Self.map.contains(name))
            d.usage = [.shaderRead, .renderTarget]
            guard let t = painter.device.makeTexture(descriptor: d) else { return nil }
            t.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: bytes, bytesPerRow: w * per)
            if t.mipmapLevelCount > 1, let b = painter.queue.makeCommandBuffer(), let e = b.makeBlitCommandEncoder() {
                e.generateMipmaps(for: t)
                e.endEncoding()
                b.commit()
            }
            return t
        }
        let inks = places.flatMap { (dark ? $0.night : $0.inks).map(Self.colour) }
        let borders = Self.map.dropFirst().compactMap { texture($0, colour: false) }
        guard borders.count == 2, let flags = texture(dark ? "flags-dark" : "flags", colour: true),
            let figures = texture("figures", colour: false), let land = texture("land", colour: false),
            let pole = texture("pole", colour: false),
            let buffer = painter.device.makeBuffer(bytes: inks, length: inks.count * 16, options: .storageModeShared)
        else { return nil }
        return Art(flags: flags, figures: figures, land: land, pole: pole, borders: borders, inks: buffer)
    }

    static func colour(_ hex: String) -> SIMD4<Float> {
        let v = Int(hex.dropFirst(), radix: 16) ?? 0
        return [Float(v >> 16 & 255) / 255, Float(v >> 8 & 255) / 255, Float(v & 255) / 255, 1]
    }

    // MARK: Drawing

    // These match the structures in `WorldInk`.
    private struct Scene {
        var vp = simd_float4x4(1); var eye, right, over, ahead, lens, dock, paper, ink, pale, deep, sea, a, b: SIMD4<Float>
    }
    private struct Sheet { var o, x, y, cell, k: SIMD4<Float> }
    struct Brush {
        var vp = simd_float4x4(1); var o, x, y: SIMD4<Float>; var inks: (SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>);
        var a: SIMD4<Float>
    }
    struct Stroke { var p: (SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>); var a, b: SIMD4<Float> }

    /// A step from a point: so far one way and so far another. Spelt out, as the compiler is slow to work out long sums of vectors.
    private static func step(_ o: Vector, _ a: Vector, _ x: Double, _ b: Vector, _ y: Double) -> Vector {
        let i: Vector = a * x, j: Vector = b * y; return o + i + j
    }

    private static func f(_ v: Vector, _ w: Double = 0) -> SIMD4<Float> { [Float(v.x), Float(v.y), Float(v.z), Float(w)] }

    static func stroke(
        _ points: [SIMD2<Double>], width: Double, dry: Double, seed: Double, grown: Double, gone: Double = 0, square: Bool = false
    ) -> Stroke {
        func pair(_ i: Int) -> SIMD4<Float> {
            let a = points[min(i * 2, points.count - 1)], b = points[min(i * 2 + 1, points.count - 1)]
            return [Float(a.x), Float(a.y), Float(b.x), Float(b.y)]
        }
        return Stroke(
            p: (pair(0), pair(1), pair(2), pair(3)), a: [Float(points.count), Float(width), Float(dry), Float(grown)],
            b: [Float(seed), Float(width / Double(hairs(width)) * 0.75), square ? 1 : 0, Float(gone)])
    }

    /// Draws strokes in one go. `width` in a stroke is in the units of the drawing.
    func draw(_ strokes: [Stroke], _ brush: Brush, with e: MTLRenderCommandEncoder, from first: Int = 0) {
        var brush = brush
        // The strokes keep their place in the list of hairs.
        var all = [Stroke](
            repeating: Self.stroke([[0, 0], [0, 0]], width: 0, dry: 1, seed: 0, grown: 0), count: Figure.strokes.count + 1)
        for (i, s) in strokes.enumerated() { all[first + i] = s }
        e.setRenderPipelineState(hair)
        e.setVertexBytes(&brush, length: MemoryLayout<Brush>.stride, index: 0)
        e.setFragmentBytes(&brush, length: MemoryLayout<Brush>.stride, index: 0)
        e.setVertexBytes(all, length: MemoryLayout<Stroke>.stride * all.count, index: 1)
        e.setVertexBuffer(hairs, offset: 0, index: 2)
        e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 57 * 2, instanceCount: hairCount)
    }

    func figure(_ x: Double, _ t: Double, gone: Double = 0, without: [Int] = [], _ ink: (Double) -> Double = { _ in 1 }) -> [Stroke] {
        zip(Figure.strokes, Figure.posed(x, t)).enumerated().map { i, s in
            Self.stroke(
                s.1, width: s.0.width, dry: s.0.dry, seed: Double(i + 2), grown: without.contains(i) ? 0 : ink(s.0.from), gone: gone)
        }
    }

    /// Two pulls make a full cycle, one for each hand. The last frames settle to rest.
    static func pose(_ x: Double) -> Int {
        if x >= Figure.pulls { let r = x - Figure.pulls; return 20 + (r > 0.75 ? 3 : r > 0.45 ? 2 : r > 0.2 ? 1 : 0) }
        return Int((max(x, 0).truncatingRemainder(dividingBy: 2) * 10).rounded()) % 20
    }
    static func posed(_ i: Int) -> Double { i < 20 ? 2 + Double(i) / 10 : Figure.pulls + [0.12, 0.32, 0.6, 1.2][i - 20] }

    /// One part of a picture that holds many, counted along its rows.
    private static func cell(_ i: Int, _ across: Int, _ down: Int) -> SIMD4<Float> {
        [Float(i % across) / Float(across), Float(i / across) / Float(down), 1 / Float(across), 1 / Float(down)]
    }

    func draw(_ v: View, _ art: Art, paint: FlagPaint?, in pass: MTLRenderPassDescriptor, _ buffer: MTLCommandBuffer) {
        let W = Double(v.size.width), H = Double(v.size.height), aspect = W / H
        let ahead = simd_normalize(v.at - v.eye), right = simd_normalize(simd_cross(ahead, v.up)), over = simd_cross(right, ahead),
            E = simd_normalize(v.eye), d = simd_length(v.at - v.eye)
        // On its way to the corner the whole picture shrinks about the world.
        let small = Double(v.dock.width / (W * v.span)), scale = v.leave > 0 ? exp(log(small) * v.leave) : 1,
            q = v.leave > 0 ? (scale - 1) / (small - 1) : 0
        let lift = v.lift * (1 - v.leave), cx = (Double(v.dock.midX) / W * 2 - 1) * q, cy = (1 - Double(v.dock.midY) / H * 2) * q
        let k = 1 / tan(Self.view / 2), n = d * 0.06, far = d + 4
        let view = simd_double4x4(rows: [
            SIMD4(right, -simd_dot(right, v.eye)), SIMD4(over, -simd_dot(over, v.eye)), SIMD4(-ahead, simd_dot(ahead, v.eye)),
            [0, 0, 0, 1]
        ])
        let lens = simd_double4x4(rows: [
            [k / aspect, 0, 0, 0], [0, k, -lift, 0], [0, 0, far / (n - far), n * far / (n - far)], [0, 0, -1, 0]
        ])
        projection = simd_double4x4(rows: [[scale, 0, 0, cx], [0, scale, 0, cy], [0, 0, 1, 0], [0, 0, 0, 1]]) * lens * view
        let vp = simd_float4x4(
            columns: (
                SIMD4<Float>(projection.columns.0), SIMD4<Float>(projection.columns.1), SIMD4<Float>(projection.columns.2),
                SIMD4<Float>(projection.columns.3)
            ))

        let c: [SIMD4<Float>] =
            v.dark
            ? ["#0d1218", "#eef2f6", "#7d9ab3", "#46607a", "#4d6a85"].map(Self.colour)
            : ["#fdfdfe", "#0d1117", "#7091b3", "#405e85", "#6b94ba"].map(Self.colour)
        let thick = v.scale * max((W < H ? 6.4 : 9) * v.thick * pow(scale, 0.8), 1.7)
        var scene = Scene(
            vp: vp, eye: Self.f(v.eye), right: Self.f(right), over: Self.f(over), ahead: Self.f(ahead),
            lens: [Float(aspect / k), Float(1 / k), Float(lift), Float(scale)],
            dock: [Float(cx), Float(cy), Float(W * v.scale), Float(H * v.scale)],
            paper: c[0], ink: c[1], pale: c[2], deep: c[3], sea: c[4], a: [Float(v.time), Float(v.loose), Float(v.wash), Float(v.grow)],
            b: [Float(thick), Float(2 / k / (H * v.scale) / scale), Float(v.scale), v.dark ? 1 : 0])

        // The one flag seen close is painted afresh for every frame.
        if v.live > 0, let paint, let e = buffer.makeRenderCommandEncoder(descriptor: Self.pass(lead)) {
            var f = Painter.Frame()
            (f.view, f.origin, f.size) = (
                [Float(Self.tile.width), Float(Self.tile.height)], [Float(Self.flag.minX), Float(Self.flag.minY)],
                [Float(min(Self.flag.height * 1.62, Self.flag.width)), Float(Self.flag.height)]
            )
            (f.time, f.head, f.dark, f.pixel) = (Float(v.time * 0.85), Painter.far, v.dark ? 1 : 0, 0.35)
            painter.draw(paint, f, with: e)
            e.endEncoding()
            if let blit = buffer.makeBlitCommandEncoder() { blit.generateMipmaps(for: lead.one); blit.endEncoding() }
        }

        var rows: [(away: Double, beyond: Bool, star: Bool, sheets: [Sheet])] = []
        var brush: Brush?, strokes: [Stroke] = []
        hits = []
        for m in men {
            let one = m.index == v.star, shown = m.shy && !one ? 1 - v.sparse : 1
            if shown <= 0.01 { continue }
            // The one that was picked goes all the way home, as the others have faded to let it.
            let stand = simd_mix(
                simd_mix(m.near, m.home, Vector(repeating: max(v.home, one ? v.focus : 0))), m.far,
                Vector(repeating: v.sparse * (one ? 1 - v.focus : 1)))
            let p = simd_normalize(stand), gap = v.eye - p, distance = simd_length(gap), to = gap / distance
            let beyond = simd_dot(p, v.eye) < 1, facing = simd_dot(p, E)
            if !(one && v.live > 0), d > 0.5, facing < (d > 1.5 ? -0.10 : 0.2) { continue }
            let a = v.act(m)
            if a.drawn <= 0 { continue }
            let face = simd_dot(p, to), fits = min(m.room, v.stature),
                size = one ? v.stature * v.big : v.stature + (fits - v.stature) * v.home, live = one ? v.live : 0
            let pin = simd_normalize(Self.step(p, to, 0.06 - face * 0.82, over, 0.62 * pow(max(face, 0), 2)))
            var up = simd_mix(p, pin, Vector(repeating: v.lean))
            if v.upright > 0 { up = simd_mix(simd_normalize(up), simd_normalize(over + p * 0.25), Vector(repeating: v.upright)) }
            let U = simd_normalize(up), F = simd_normalize(simd_cross(U, to)), P = 0.19 * size,
                base: Vector = p * 0.9985 - U * (0.098 * size * v.sink), h = 0.098 * size, fly = 0.074 * size, w = 0.0052 * size
            let pale =
                (one ? 1 : Figure.smooth(0.12, 0.30, distance)) * (beyond && d > 1 ? 0.30 + 0.55 * Figure.smooth(-0.12, 0.22, facing) : 1)
                * a.strength * shown
            var sheets: [Sheet] = []
            func put(
                _ kind: Double, _ o: Vector, _ x: Vector, _ y: Vector, wind: Double = 0, cell: SIMD4<Float> = [0, 0, 1, 1], drawn: Double,
                _ strength: Double
            ) {
                sheets.append(
                    Sheet(
                        o: Self.f(o, kind), x: Self.f(x, m.beat), y: Self.f(y, wind), cell: cell,
                        k: [Float(drawn), Float(strength), Float(m.index), 0]))
            }
            put(3, Self.step(base, U, P, F, -w / 2), F * w, U * -P, drawn: a.pole, pale)
            if live > 0 {
                let hands = Figure.hands(a.x), hand = hands.pulling == 0 ? hands.0 : hands.1, thin = 0.0007 * size
                let top = Self.step(base, U, P * 0.97, F, -0.002), grip = Self.step(base, U, -hand.y * h, F, (hand.x - 0.472) * h)
                let low = Self.step(base, U, 0.72 * h, F, -0.014 * h), foot = Self.step(base, U, 0, F, -0.13 * h)
                let rope: [Vector] = hand.y < -0.76 ? [top, grip, low, foot] : [top, grip, foot]
                for (a, z) in zip(rope, rope.dropFirst()) { put(4, a, F * thin, z - a, drawn: v.rope * 0.9, pale * live) }
                let inks = art.inks.contents().bindMemory(to: SIMD4<Float>.self, capacity: men.count * 4) + m.index * 4
                brush = Brush(
                    vp: vp, o: Self.f(Self.step(base, F, -Figure.pole * h, U, 0), 1), x: Self.f(F * h), y: Self.f(U * -h),
                    inks: (inks[0], inks[1], inks[2], inks[3]), a: [Float(pale * live), Float(Figure.left), Float(Figure.width), 0])
                strokes = figure(a.x, v.time, v.ink)
            }
            if live < 1 {
                let cell = Self.cell(Self.pose(a.x), Self.posesAcross, Self.poses / Self.posesAcross)
                put(
                    2, Self.step(base, F, (Figure.left - Figure.pole) * h, U, -Figure.top * h), F * (Figure.width * h),
                    U * (-Figure.height * h), wind: 0.03, cell: cell, drawn: a.drawn, pale * (1 - live))
            }
            // A flag is painted out along the wind as it climbs.
            let low = 0.008 * size + fly * 1.04, top = low + (P * 0.965 - low) * a.up, unit = fly / Double(Self.flag.height),
                room = Self.flag, cell = Self.cell(m.index, Self.across, Self.down)
            let o = Self.step(base, F, w * 0.3 - Double(room.minX) * unit, U, top + Double(room.minY) * unit),
                x: Vector = F * (Double(Self.tile.width) * unit), y: Vector = U * (-Double(Self.tile.height) * unit)
            if live > 0 { put(1, o, x, y, drawn: a.wet, pale * live) }
            if live < 1 { put(0, o, x, y, wind: 0.045, cell: cell, drawn: a.wet, pale * (1 - live)) }
            rows.append((distance - (one ? 0.6 * live : 0), beyond && !one, one && live > 0, sheets))
            if !beyond, shown > 0.4 {
                hits.append(
                    Hit(
                        man: m.index, foot: Self.step(base, F, -0.2 * h, U, 0), hoist: Self.step(base, F, 0, U, top),
                        fly: Self.step(base, F, Double(room.width) * unit, U, top - fly),
                        body: Self.step(base, F, -0.35 * h, U, 0.5 * h), facing: facing, fits: size / v.stature))
            }
        }
        rows.sort { $0.away > $1.away }

        guard let e = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        func paintSheets(_ list: [Sheet]) {
            guard !list.isEmpty,
                let b = painter.device.makeBuffer(bytes: list, length: list.count * MemoryLayout<Sheet>.stride, options: .storageModeShared)
            else { return }
            e.setRenderPipelineState(sheet)
            e.setVertexBytes(&scene, length: MemoryLayout<Scene>.stride, index: 0)
            e.setFragmentBytes(&scene, length: MemoryLayout<Scene>.stride, index: 0)
            e.setVertexBuffer(b, offset: 0, index: 1)
            e.setFragmentBuffer(art.inks, offset: 0, index: 1)
            for (i, t) in [art.flags, lead.one, art.figures, art.pole].enumerated() { e.setFragmentTexture(t, index: i) }
            e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 18 * 3 * 6, instanceCount: list.count)
        }
        // Those over the horizon are half hidden by the paper of the world.
        paintSheets(rows.filter(\.beyond).flatMap(\.sheets))
        e.setRenderPipelineState(ground)
        e.setVertexBytes(&scene, length: MemoryLayout<Scene>.stride, index: 0)
        e.setFragmentBytes(&scene, length: MemoryLayout<Scene>.stride, index: 0)
        e.setFragmentTexture(art.land, index: 0)
        for (i, t) in art.borders.enumerated() { e.setFragmentTexture(t, index: i + 1) }
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        paintSheets(rows.filter { !$0.beyond && !$0.star }.flatMap(\.sheets))
        for r in rows where r.star {  // the pole, the figure, then its flag
            paintSheets(r.sheets.filter { $0.o.w > 1.5 })
            if let brush { draw(strokes, brush, with: e) }
            paintSheets(r.sheets.filter { $0.o.w < 1.5 })
        }
        if let r = v.rule, r.grown > 0, r.gone < 1 {
            let ink = v.dark ? Self.colour("#eef2f6") : Self.colour("#0d1117"), long = r.to.x - r.from.x
            // Drawn in units of its own length, so that the brush is as wide as the last stroke in the list.
            let s = Self.stroke(
                [[0, 0], [0.5, -0.004], [1, 0]], width: 0.11, dry: 0.16, seed: 77, grown: r.grown, gone: r.gone, square: true)
            draw(
                [s],
                Brush(
                    o: [Float(r.from.x / W * 2 - 1), Float(1 - r.from.y / H * 2), 0, 1], x: [Float(long / W * 2), 0, 0, 0],
                    y: [0, Float(-r.width / 0.11 / H * 2), 0, 0], inks: (ink, ink, ink, ink), a: [1, 0, 1, 1]), with: e,
                from: Figure.strokes.count)
        }
        e.endEncoding()
    }

    // MARK: Touch

    /// Where a point of the world falls in the last picture drawn.
    func place(_ p: Vector, in size: CGSize) -> CGPoint {
        let q = projection * SIMD4(p, 1)
        return CGPoint(x: (q.x / q.w + 1) / 2 * size.width, y: (1 - q.y / q.w) / 2 * size.height)
    }

    /// The country whose flag or figure is there. `slack` is about the size of a fingertip.
    func find(_ at: CGPoint, in size: CGSize, slack: Double) -> Int? {
        var best: Int?, least = 1.0
        for h in hits {
            let a = place(h.hoist, in: size), b = place(h.fly, in: size), c = place(h.body, in: size),
                r = max(hypot(a.x - b.x, a.y - b.y) / 2, slack)
            let d = min(hypot((a.x + b.x) / 2 - at.x, (a.y + b.y) / 2 - at.y) / r, hypot(c.x - at.x, c.y - at.y) / max(r * 0.7, slack))
            if d < least { (least, best) = (d, h.man) }
        }
        return best
    }
}
