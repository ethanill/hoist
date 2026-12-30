import CoreGraphics
import Metal
import simd

/// Draws flags as ink and wash, moving in the wind. Holds what every painted flag shares.
final class Painter: @unchecked Sendable {
    /// Compiling the brush takes a moment, so it is done once, away from the main thread.
    /// Nil only where there is no Metal. The app then does without its paintings.
    private static let loading = Task.detached(priority: .userInitiated) { Painter() }
    static func load() async -> Painter? { await loading.value }

    let device: MTLDevice
    let queue: MTLCommandQueue
    private let wash, stroke, drop: MTLRenderPipelineState
    static let samples = 4
    static let format = MTLPixelFormat.bgra8Unorm

    init?() {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(),
            let library = try? device.makeLibrary(source: Brush.source, options: nil)
        else { return nil }
        guard let wash = Self.pipeline("wash", library), let stroke = Self.pipeline("stroke", library),
            let drop = Self.pipeline("drop", library)
        else { return nil }
        (self.device, self.queue, self.wash, self.stroke, self.drop) = (device, queue, wash, stroke, drop)
    }

    /// The part of a shader called `name`, which lays its paint over what is there already.
    static func pipeline(_ name: String, _ library: MTLLibrary) -> MTLRenderPipelineState? {
        let d = MTLRenderPipelineDescriptor()
        d.vertexFunction = library.makeFunction(name: name + "Vertex")
        d.fragmentFunction = library.makeFunction(name: name + "Fragment")
        d.rasterSampleCount = samples
        let c = d.colorAttachments[0]!
        c.pixelFormat = format
        c.isBlendingEnabled = true
        (c.sourceRGBBlendFactor, c.sourceAlphaBlendFactor) = (.one, .one)
        (c.destinationRGBBlendFactor, c.destinationAlphaBlendFactor) = (.oneMinusSourceAlpha, .oneMinusSourceAlpha)
        return try? library.device.makeRenderPipelineState(descriptor: d)
    }

    /// Must match `Frame` in the shader.
    struct Frame {
        var view = SIMD2<Float>(), origin = SIMD2<Float>(), size = SIMD2<Float>()
        var time: Float = 0, head: Float = 0, tail: Float = -1, gust: Float = 1, dark: Float = 0, pixel: Float = 1, margin: Float = 0,
            seed: Float = 0, dry: Float = 0
    }

    /// The brush has passed everything once `head` gets here, and all has blown away once `tail` does.
    static let far: Float = 1.76

    func draw(_ paint: FlagPaint, _ frame: Frame, with e: MTLRenderCommandEncoder) {
        var f = frame
        f.seed = paint.seed
        e.setVertexBytes(&f, length: MemoryLayout<Frame>.stride, index: 0)
        e.setFragmentBytes(&f, length: MemoryLayout<Frame>.stride, index: 0)
        e.setFragmentTexture(paint.art, index: 0)
        e.setRenderPipelineState(wash)
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 56 * 24 * 6)
        e.setRenderPipelineState(stroke)
        e.setVertexBuffer(paint.strokes, offset: 0, index: 1)
        e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 2 * 111, instanceCount: paint.strokeCount)
        e.setRenderPipelineState(drop)
        e.setVertexBuffer(paint.drops, offset: 0, index: 1)
        e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: FlagPaint.dropCount)
    }
}

/// One flag's colours, and the particular strokes it is painted with. The same flag always gets the same strokes.
final class FlagPaint: @unchecked Sendable {
    static let dropCount = 34
    let art: MTLTexture
    let strokes, drops: MTLBuffer
    let strokeCount: Int
    /// Which fly edge the flag has.
    let seed: Float
    /// Width of the cloth for each unit of height.
    let aspect: Double

    /// Very long and nearly square flags are painted a little nearer the usual shape.
    static func aspect(_ real: Double) -> Double { min(max(real, 1.3), 1.85) }

    /// `fine` is for a flag that is to dry into the real one, and has to be as sharp.
    init?(_ image: CGImage, seed: UInt64, fine: Bool = false, painter: Painter) {
        aspect = Self.aspect(Double(image.width) / Double(image.height))
        guard let art = Self.texture(image, fine ? 2 : 1, painter) else { return nil }
        self.art = art

        var rng = Seeded(seed)
        func r() -> Float { Float.random(in: 0..<1, using: &rng) }
        self.seed = r() * 97
        // Every stroke runs past the fly. How far its paint lasts is up to the brush.
        let end: Float = 0.92 + 0.36
        var strokes: [(SIMD4<Float>, SIMD4<Float>)] = []
        let fine = 128
        for i in 0..<fine {
            let v = (Float(i) + r()) / Float(fine), start = r() < 0.8 ? 0 : r() * 0.55
            strokes.append(([v, start, end, 0.62 / Float(fine) * (0.6 + 0.8 * r())], [r() * 999, 0.06, 0, r() * 0.24]))
        }
        // A few loaded strokes carry the drawing, and the hems close it.
        for i in 0..<16 {
            strokes.append(([(Float(i) + r()) / 16, r() * 0.7, end, 0.0085], [r() * 999, 0.18, 0, r() * 0.24]))
        }
        strokes.append(([0, 0, end, 0.0085], [3, 0.2, 1, 0]))
        strokes.append(([0.9999, 0, end, 0.0085], [5, 0.2, 1, 0.05]))
        var drops: [(SIMD4<Float>, SIMD4<Float>)] = []
        for _ in 0..<Self.dropCount {
            drops.append(
                (
                    [r(), 0.1 + 0.6 * r(), (r() - 0.35) * 0.1, (r() - 0.5) * 0.12],
                    [0.014 * pow(r(), 2.4) + 0.004, r(), 0.16 + 0.2 * r(), 0]
                ))
        }
        func buffer(_ a: [(SIMD4<Float>, SIMD4<Float>)]) -> MTLBuffer? {
            a.withUnsafeBytes { painter.device.makeBuffer(bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared) }
        }
        guard let s = buffer(strokes), let d = buffer(drops) else { return nil }
        (self.strokes, self.drops, strokeCount) = (s, d, strokes.count)
    }

    private static func texture(_ image: CGImage, _ scale: Int, _ painter: Painter) -> MTLTexture? {
        let w = 512 * scale, h = 320 * scale
        guard
            let c = CGContext(
                data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue), let bytes = c.data
        else { return nil }
        c.interpolationQuality = .high
        c.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: w, height: h, mipmapped: true)
        d.usage = [.shaderRead, .renderTarget]
        guard let t = painter.device.makeTexture(descriptor: d), let b = painter.queue.makeCommandBuffer(),
            let blit = b.makeBlitCommandEncoder()
        else { return nil }
        t.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: bytes, bytesPerRow: w * 4)
        blit.generateMipmaps(for: t)
        blit.endEncoding()
        b.commit()
        return t
    }
}
